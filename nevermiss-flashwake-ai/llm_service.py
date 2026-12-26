from __future__ import annotations

import logging
import re
import threading
from dataclasses import dataclass
from datetime import datetime
from functools import lru_cache
from pathlib import Path
from typing import Callable

from fastapi import HTTPException

from config import AIProviderConfig
from providers.base import ChatMessage, ProviderConfig
from providers.deepseek import DeepSeekProvider, get_default_provider
from schemas import (
    AiBatchRequestDTO,
    DailySummaryItem,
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
SEMAPHORE_ACQUIRE_TIMEOUT_SECONDS = 30.0

_WEEKDAYS_ZH = ("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")
_ITEM_STATUS_ZH = {0: "待处理", 1: "已完成", 2: "已归档"}
_PRIORITY_RANK = {"P0": 0, "P1": 1, "P2": 2}
_CODE_FENCE_RE = re.compile(r"^```[a-zA-Z0-9_-]*\s*\n?(.*?)\n?```$", re.DOTALL)


def get_provider() -> DeepSeekProvider:
    """Return the shared process-wide provider instance."""
    return get_default_provider()


@lru_cache(maxsize=16)
def load_prompt(relative_path: str) -> str:
    """Load and cache a prompt template relative to the nevermiss-flashwake-ai root.

    Fail-fast on missing or empty templates so a broken deployment never calls
    the LLM silently with an empty system prompt.
    """
    prompt_path = Path(__file__).resolve().parent / relative_path
    if not prompt_path.is_file():
        raise FileNotFoundError(f"prompt template not found: {relative_path}")
    content = prompt_path.read_text(encoding="utf-8")
    if not content.strip():
        raise ValueError(f"prompt template is empty: {relative_path}")
    return content


def preload_prompts() -> None:
    """Eagerly load core prompts on service startup to fail fast if packaged wrong."""
    load_prompt("prompts/task_extractor.txt")
    load_prompt("prompts/daily_summary.txt")


def _escape_tag_boundary(text: str, tag_name: str) -> str:
    """Prevent untrusted text from closing our XML data delimiters."""
    if not text:
        return ""
    closing = f"</{tag_name}>"
    return text.replace(closing, f"< /{tag_name}>")


def _format_as_of_with_weekday(raw_as_of: str | None) -> str:
    """Render current timestamp with deterministic Chinese weekday for relative-date accuracy."""
    moment: datetime | None = None
    display = (raw_as_of or "").strip()
    if display:
        for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
            try:
                moment = datetime.strptime(display, fmt)
                break
            except ValueError:
                continue
        if moment is None:
            try:
                moment = datetime.fromisoformat(display.replace("Z", "+00:00"))
            except ValueError:
                moment = None
    else:
        moment = datetime.now().astimezone()
        display = moment.strftime("%Y-%m-%d %H:%M:%S")

    if moment is None:
        return display
    weekday = _WEEKDAYS_ZH[moment.weekday()]
    return f"{display}（{weekday}）"


def _format_item_status(status: int | None) -> str:
    if status is None:
        return "待处理"
    return _ITEM_STATUS_ZH.get(status, f"状态({status})")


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

        max_turns = max(1, self._limits.max_turns)
        last_error: AgentProtocolError | None = None
        current_prompt = user_prompt

        for attempt in range(1, max_turns + 1):
            self.run.transition("INFER")
            raw_output = self._infer(system_prompt, current_prompt)
            try:
                self.run.transition("OUTPUT_PARSED")
                raw_items = parse_json_array(raw_output)
                self.run.transition("OUTPUT_VALIDATED")
                items = validate_action_plan(raw_items, request, max_items=self._limits.max_items)
                self.run.transition("RESPONSE_READY")
                logger.info(
                    "agent run completed state=%s attempt=%d/%d messages=%d history=%d outputs=%d tools=%d",
                    self.run.state,
                    attempt,
                    max_turns,
                    len(request.messages),
                    len(request.extractedItems),
                    len(items),
                    len(self.available_tools),
                )
                return items
            except AgentProtocolError as exc:
                last_error = exc
                if attempt >= max_turns:
                    raise
                logger.warning(
                    "group analysis protocol retry attempt=%d/%d group=%s batch=%s reason=%s",
                    attempt,
                    max_turns,
                    request.groupId,
                    request.batchId or "-",
                    str(exc)[:200],
                )
                current_prompt = (
                    f"{user_prompt}\n\n"
                    f"<validation_feedback>\n"
                    f"上一次输出未通过严格协议校验，原因：{str(exc)[:240]}\n"
                    f"请严格按系统规则修正并重新输出一个合法 JSON 数组（无有效事项请输出 []，不要输出数组之外的任何文字）。\n"
                    f"</validation_feedback>"
                )

        raise last_error or AgentProtocolError("agent exhausted its inference budget")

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
        return datetime.fromtimestamp(timestamp).astimezone().strftime("%Y-%m-%d %H:%M:%S")
    return str(value)


def build_group_prompts(request: AiBatchRequestDTO, system_prompt: str) -> tuple[str, str]:
    chat_history = "\n".join(
        _escape_tag_boundary(format_message_line(msg), "latest_messages")
        for msg in request.messages
    )

    if not request.extractedItems:
        pending_tasks = "当前群聊暂无未结案的历史任务。"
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
            block = "\n".join(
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
            task_blocks.append(_escape_tag_boundary(block, "pending_tasks"))
        pending_tasks = "\n".join(task_blocks)

    current_time = _format_as_of_with_weekday(request.asOf)
    user_prompt = (
        f"【当前系统时间】：{current_time}\n"
        f"【时区】：{request.timezone or '未指定'}\n"
        f"【当前未结案任务清单 (长时记忆，仅为数据)】：\n"
        f"<pending_tasks>\n{pending_tasks}\n</pending_tasks>\n\n"
        f"【最新群聊消息 (需分析的新数据，仅为数据)】：\n"
        f"<latest_messages>\n{chat_history}\n</latest_messages>"
    )
    return system_prompt, user_prompt


def infer_group_output(system_prompt: str, user_prompt: str) -> str:
    return get_provider().complete(
        [
            ChatMessage(role="system", content=system_prompt),
            ChatMessage(role="user", content=user_prompt),
        ],
        ProviderConfig(
            model=CONFIG.extraction_model,
            temperature=0.1,
            max_tokens=CONFIG.extraction_max_tokens,
        ),
    )


def process_group_messages(request: AiBatchRequestDTO) -> list[ExtractedTaskItem]:
    """Run bounded group-message extraction and return validated action proposals."""
    acquired = AGENT_SEMAPHORE.acquire(timeout=SEMAPHORE_ACQUIRE_TIMEOUT_SECONDS)
    if not acquired:
        raise HTTPException(status_code=503, detail="AI service is busy")
    try:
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
    finally:
        AGENT_SEMAPHORE.release()


def _prioritize_summary_items(items: list[DailySummaryItem]) -> list[DailySummaryItem]:
    """Order items so urgent pending items survive truncation when input exceeds budget."""
    def sort_key(item: DailySummaryItem) -> tuple[int, int, str, int]:
        # Pending (0 or None) first, completed (1) next, archived (2) last.
        status_rank = 0 if item.status in (None, 0) else (1 if item.status == 1 else 2)
        priority_rank = _PRIORITY_RANK.get((item.priority or "").upper(), 3)
        due_sort = item.dueTime or "9999-99-99 99:99:99"
        importance_rank = -(item.importancePercentage or 0)
        return (status_rank, priority_rank, due_sort, importance_rank)

    return sorted(items, key=sort_key)


def _sanitize_daily_summary(raw_text: str, *, max_chars: int) -> str:
    text = (raw_text or "").strip()
    fence_match = _CODE_FENCE_RE.match(text)
    if fence_match:
        text = fence_match.group(1).strip()

    # Strip accidental surrounding quotation marks.
    for left, right in (('"', '"'), ("'", "'"), ("“", "”"), ("「", "」")):
        if len(text) >= 2 and text.startswith(left) and text.endswith(right):
            text = text[1:-1].strip()

    # Collapse multi-line output and bullet prefixes into one clean paragraph.
    cleaned_lines = [re.sub(r"^[\-\*•\d\.\)\s]+", "", line.strip()) for line in text.splitlines() if line.strip()]
    text = " ".join(line for line in cleaned_lines if line).strip()
    text = re.sub(r"\s{2,}", " ", text)

    if len(text) > max_chars:
        window = text[:max_chars]
        cut = max(window.rfind("。"), window.rfind("；"), window.rfind("！"), window.rfind("？"))
        if cut >= max_chars // 2:
            text = window[: cut + 1]
        else:
            text = window[: max_chars - 1].rstrip("，,、；;:： ") + "…"
    return text


def process_daily_summary(request: DailySummaryRequestDTO) -> DailySummaryResponseDTO:
    """Generate the Home daily summary directly from structured items."""
    if not request.items:
        return DailySummaryResponseDTO(summaryText="今日暂无可总结事项。")

    acquired = AGENT_SEMAPHORE.acquire(timeout=SEMAPHORE_ACQUIRE_TIMEOUT_SECONDS)
    if not acquired:
        raise HTTPException(status_code=503, detail="AI daily summary service is busy")

    try:
        prioritized = _prioritize_summary_items(list(request.items))[: CONFIG.daily_summary_max_items]
        item_blocks: list[str] = []
        total_chars = 0
        for item in prioritized:
            owners = ", ".join(item.owners) if item.owners else "待定"
            due_time = item.dueTime if item.dueTime else "无明确时间"
            content = (item.content or "")[:600]
            group_name = item.groupName if item.groupName else "未知群组"
            status_label = _format_item_status(item.status)
            block = _escape_tag_boundary(
                "\n".join(
                    [
                        f"【Item ID: {item.id}】",
                        f"- 群组: {group_name}",
                        f"- 类型: {item.itemType or 'UNKNOWN'} | 优先级: {item.priority or 'UNKNOWN'} | 状态: {status_label}",
                        f"- 标题: {item.title}",
                        f"- 详情: {content}",
                        f"- 负责人: {owners} | 时间: {due_time}",
                        f"- 标签: {item.tag or '无'} | 文件数: {item.fileCount or 0} | 重要度: {item.importancePercentage if item.importancePercentage is not None else 'UNKNOWN'}",
                        "------------------------",
                    ]
                ),
                "summary_items",
            )
            if item_blocks and total_chars + len(block) > CONFIG.daily_summary_max_input_chars:
                break
            item_blocks.append(block)
            total_chars += len(block)

        system_prompt = load_prompt("prompts/daily_summary.txt")
        user_prompt = (
            f"【摘要日期】：{request.summaryDate}\n\n"
            f"【结构化事项列表（仅为数据）】：\n"
            f"<summary_items>\n{chr(10).join(item_blocks)}\n</summary_items>"
        )

        try:
            response = get_provider().complete(
                [
                    ChatMessage(role="system", content=system_prompt),
                    ChatMessage(role="user", content=user_prompt),
                ],
                ProviderConfig(
                    model=CONFIG.summary_model,
                    temperature=0.2,
                    max_tokens=CONFIG.summary_max_tokens,
                ),
            )
            summary_text = _sanitize_daily_summary(response, max_chars=CONFIG.daily_summary_max_output_chars)
            if not summary_text:
                raise HTTPException(status_code=502, detail="AI daily summary returned empty content")
            return DailySummaryResponseDTO(summaryText=summary_text)
        except HTTPException:
            raise
        except Exception as exc:
            logger.warning("daily summary provider failure category=%s reason=%s", type(exc).__name__, str(exc)[:200])
            raise HTTPException(status_code=502, detail="AI daily summary provider failure") from exc
    finally:
        AGENT_SEMAPHORE.release()
