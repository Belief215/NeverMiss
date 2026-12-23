from __future__ import annotations

import logging
import threading
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Callable

from fastapi import HTTPException

from config import AIProviderConfig
from providers.base import ChatMessage, ProviderConfig
from providers.deepseek import DeepSeekProvider, get_default_provider
from schemas import (
    AiBatchRequestDTO,
    DailySummaryRequestDTO,
    DailySummaryResponseDTO,
    ExtractedTaskItem,
)
from validators.errors import AgentProtocolError
from validators.json_parser import parse_json_array
from validators.schema_validator import validate_action_plan

logger = logging.getLogger(__name__)

CONFIG = AIProviderConfig.from_env()
AGENT_SEMAPHORE = threading.BoundedSemaphore(CONFIG.max_concurrency)


def get_provider() -> DeepSeekProvider:
    """Return the shared process-wide provider instance."""
    return get_default_provider()


def load_prompt(relative_path: str) -> str:
    """Load a prompt template relative to the nevermiss-flashwake-ai root."""
    prompt_path = Path(__file__).resolve().parent / relative_path
    try:
        return prompt_path.read_text(encoding="utf-8")
    except (FileNotFoundError, OSError):
        return ""


@dataclass(frozen=True)
class AgentLimits:
    max_messages: int = 200
    max_history_tasks: int = 30
    max_input_chars: int = 120_000
    max_items: int = 50
    max_turns: int = 1


class AgentRun:
    """Short-lived state for one request; it is intentionally not persisted."""

    STATES = (
        "INPUT_VALIDATED",
        "CONTEXT_RENDERED",
        "INFER",
        "OUTPUT_PARSED",
        "OUTPUT_VALIDATED",
        "RESPONSE_READY",
    )

    def __init__(self) -> None:
        self.state = "INPUT_VALIDATED"

    def transition(self, state: str) -> None:
        if state not in self.STATES:
            raise AgentProtocolError("invalid agent state")
        self.state = state


class GroupAnalysisWorkflow:
    """Bounded, tool-less extraction workflow around the configured model provider."""

    def __init__(self, infer: Callable[[str, str], str], *, limits: AgentLimits | None = None) -> None:
        self._infer = infer
        self._limits = limits or AgentLimits()
        self.run = AgentRun()
        self.available_tools: tuple[str, ...] = ()

    def execute(self, request: AiBatchRequestDTO, system_prompt: str, user_prompt: str) -> list[ExtractedTaskItem]:
        self._validate_input(request)
        self.run.transition("CONTEXT_RENDERED")

        raw_output: str | None = None
        for _ in range(self._limits.max_turns):
            self.run.transition("INFER")
            raw_output = self._infer(system_prompt, user_prompt)
            break
        if raw_output is None:
            raise AgentProtocolError("agent exhausted its inference budget")

        self.run.transition("OUTPUT_PARSED")
        raw_items = parse_json_array(raw_output)
        self.run.transition("OUTPUT_VALIDATED")
        items = validate_action_plan(raw_items, request, max_items=self._limits.max_items)
        self.run.transition("RESPONSE_READY")
        logger.info(
            "agent run completed state=%s messages=%d history=%d outputs=%d tools=%d",
            self.run.state,
            len(request.messages),
            len(request.extractedItems),
            len(items),
            len(self.available_tools),
        )
        return items

    def _validate_input(self, request: AiBatchRequestDTO) -> None:
        if request.groupId <= 0:
            raise AgentProtocolError("group ID must be positive")
        if len(request.messages) > self._limits.max_messages:
            raise AgentProtocolError("message batch exceeds the configured limit")
        if len(request.extractedItems) > self._limits.max_history_tasks:
            raise AgentProtocolError("history task list exceeds the configured limit")
        rendered_size = sum(
            len(message.content or "") + len(message.fileName or "")
            for message in request.messages
        )
        if rendered_size > self._limits.max_input_chars:
            raise AgentProtocolError("message batch exceeds the configured input limit")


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
        ProviderConfig(model=CONFIG.default_model, temperature=0.1),
    )


def process_group_messages(request: AiBatchRequestDTO) -> list[ExtractedTaskItem]:
    """Run bounded group-message extraction and return validated action proposals."""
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
    """Generate the Home daily summary directly from structured items."""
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
            ProviderConfig(model=CONFIG.default_model, temperature=0.2),
        )
        return DailySummaryResponseDTO(summaryText=response.strip())
    except HTTPException:
        raise
    except Exception as exc:
        logger.warning("daily summary provider failure category=%s", type(exc).__name__)
        raise HTTPException(status_code=502, detail="AI daily summary provider failure") from exc
