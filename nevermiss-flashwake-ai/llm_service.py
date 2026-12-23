from __future__ import annotations

import json
import logging
import threading
from datetime import datetime

from fastapi import HTTPException
from openai import OpenAI

from config import AIProviderConfig
from env_loader import load_local_env
from output_validation import AgentLimits, AgentProtocolError, GroupAnalysisWorkflow, parse_json_array
from providers.base import ChatMessage, ProviderConfig
from providers.deepseek import DeepSeekProvider, get_ds_client
from schemas import (
    AiBatchRequestDTO,
    DailySummaryRequestDTO,
    DailySummaryResponseDTO,
    ExtractedTaskItem,
)
from harness.prompt_loader import load_prompt

logger = logging.getLogger(__name__)

load_local_env()
CONFIG = AIProviderConfig.from_env()

DEEPSEEK_API_KEY = CONFIG.api_key
DEEPSEEK_BASE_URL = CONFIG.base_url
CHAT_MODEL = CONFIG.default_model
DEEPSEEK_TIMEOUT_SECONDS = CONFIG.timeout_seconds

AGENT_SEMAPHORE = threading.BoundedSemaphore(CONFIG.max_concurrency)
_PROVIDER: DeepSeekProvider | None = None


def get_provider() -> DeepSeekProvider:
    """Return a process-wide provider instance."""
    global _PROVIDER
    if _PROVIDER is None:
        _PROVIDER = DeepSeekProvider(
            api_key=CONFIG.api_key,
            base_url=CONFIG.base_url,
            default_model=CONFIG.default_model,
            timeout_seconds=CONFIG.timeout_seconds,
        )
    return _PROVIDER


def clean_json_string(json_str: str) -> str:
    """Keep the legacy helper while using strict root-array parsing."""
    return json.dumps(parse_json_array(json_str), ensure_ascii=False)


def normalize_extracted_item(item: dict) -> dict:
    """Normalize legacy nullable fields before schema validation."""
    normalized = dict(item)
    if normalized.get("source_msg_ids") is None:
        normalized["source_msg_ids"] = []
    if normalized.get("owners") is None:
        normalized["owners"] = []
    if normalized.get("file_count") is None:
        normalized["file_count"] = 0
    return normalized


def format_message_line(msg) -> str:
    media_tag = ""
    if msg.imageKey:
        media_tag = f"[图片: {msg.fileName or msg.imageKey}] "
    elif msg.fileKey:
        media_tag = f"[文件: {msg.fileName or msg.fileKey}] "
    safe_content = msg.content if msg.content else ""
    reply_tag = f" *(回复了 ID:{msg.parentId})*" if msg.parentId else ""
    return f"[{msg.time}] {msg.senderName} (ID:{msg.msgId}){reply_tag}: {media_tag}{safe_content}"


def format_due_time(value) -> str:
    if value is None or value == "":
        return "无明确截止时间"
    if isinstance(value, (int, float)):
        timestamp = value / 1000 if value > 10_000_000_000 else value
        return datetime.fromtimestamp(timestamp).strftime("%Y-%m-%d %H:%M:%S")
    return str(value)


def build_group_prompts(request: AiBatchRequestDTO, system_prompt: str) -> tuple[str, str]:
    chat_history = "\n".join(format_message_line(msg) for msg in request.messages)

    if not request.extractedItems:
        pending_tasks = "当前群聊暂无未结案的历史任务。\n"
    else:
        task_blocks = []
        for task in request.extractedItems:
            owners = ", ".join(task.owners) if task.owners else "待定"
            due_time = format_due_time(task.due_time)
            source_context = "  无可用原始上下文"
            if task.source_messages:
                source_context = "\n".join(
                    f"  {format_message_line(source_msg)}"
                    for source_msg in task.source_messages
                )
            task_blocks.append(
                "\n".join(
                    [
                        f"【Task ID: {task.id}】",
                        f"- 类型: {task.item_type} | 优先级: {task.priority}",
                        f"- 标题: {task.title}",
                        f"- 详情: {task.content}",
                        f"- 负责人: {owners} | 截止时间: {due_time}",
                        f"- 原始上下文:\n{source_context}",
                        "------------------------",
                    ]
                )
            )
        pending_tasks = "\n".join(task_blocks)

    current_time = request.asOf or datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    user_prompt = (
        f"【当前系统时间】：{current_time}\n"
        f"【时区】：{request.timezone or '未指定'}\n"
        f"【当前未结案任务清单 (长时记忆)】：\n{pending_tasks}\n"
        f"【最新群聊消息 (需分析的新数据)】：\n{chat_history}"
    )
    return system_prompt, user_prompt


def infer_group_output(system_prompt: str, user_prompt: str) -> str:
    return get_provider().complete(
        [
            ChatMessage(role="system", content=system_prompt),
            ChatMessage(role="user", content=user_prompt),
        ],
        ProviderConfig(model=CHAT_MODEL, temperature=0.1),
    )


def process_group_messages(request: AiBatchRequestDTO) -> list[ExtractedTaskItem]:
    """Run the bounded group-analysis agent and return validated action proposals."""
    with AGENT_SEMAPHORE:
        system_prompt = load_prompt("prompts/task_extractor.txt")
        system_prompt, user_prompt = build_group_prompts(request, system_prompt)

        workflow = GroupAnalysisWorkflow(
            infer_group_output,
            limits=AgentLimits(
                max_messages=CONFIG.max_messages,
                max_history_tasks=CONFIG.max_history_tasks,
                max_input_chars=CONFIG.max_input_chars,
                max_items=CONFIG.max_output_items,
                max_turns=CONFIG.max_turns,
            ),
        )
        return workflow.execute(request, system_prompt, user_prompt)


def process_daily_summary(request: DailySummaryRequestDTO) -> DailySummaryResponseDTO:
    """Generate the existing Home daily summary outside the group Agent runtime."""
    if not request.items:
        return DailySummaryResponseDTO(summaryText="今日暂无可总结事项。")

    item_blocks = []
    for item in request.items:
        owners = ", ".join(item.owners) if item.owners else "待定"
        due_time = item.dueTime if item.dueTime else "无明确时间"
        content = item.content if item.content else ""
        group_name = item.groupName if item.groupName else "未知群组"
        item_blocks.append(
            "\n".join(
                [
                    f"【Item ID: {item.id}】",
                    f"- 群组: {group_name}",
                    f"- 类型: {item.itemType or 'UNKNOWN'} | 优先级: {item.priority or 'UNKNOWN'} | 状态: {item.status if item.status is not None else 'UNKNOWN'}",
                    f"- 标题: {item.title}",
                    f"- 详情: {content}",
                    f"- 负责人: {owners} | 时间: {due_time}",
                    f"- 标签: {item.tag or '无'} | 文件数: {item.fileCount or 0} | 重要度: {item.importancePercentage if item.importancePercentage is not None else 'UNKNOWN'}",
                    "------------------------",
                ]
            )
        )

    system_prompt = load_prompt("prompts/daily_summary.txt")
    user_prompt = f"【摘要日期】：{request.summaryDate}\n\n【结构化事项列表】：\n{chr(10).join(item_blocks)}"

    try:
        response = get_provider().complete(
            [
                ChatMessage(role="system", content=system_prompt),
                ChatMessage(role="user", content=user_prompt),
            ],
            ProviderConfig(model=CHAT_MODEL, temperature=0.2),
        )
        return DailySummaryResponseDTO(summaryText=response.strip())
    except HTTPException:
        raise
    except Exception as exc:
        logger.warning("daily summary provider failure category=%s", type(exc).__name__)
        raise HTTPException(status_code=502, detail="AI daily summary provider failure") from exc
