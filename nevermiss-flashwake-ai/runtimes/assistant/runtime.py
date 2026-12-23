"""Assistant Runtime: bounded multi-turn tool-calling orchestration.

Design contract (docs/specs/Assistant_Runtime.md):
- Tools are read-only and whitelisted; scope comes from the request, not the model.
- Bounded by max_turns AND max_tool_calls; exceeding either fails closed.
- Emits an ordered event stream (thinking / tool_call / text) for the frontend.
"""
from __future__ import annotations

import time
from dataclasses import dataclass, field
from datetime import datetime
from typing import Callable, Iterator, List, Sequence

from providers.base import (
    AssistantTurn,
    ChatMessage,
    ChatProvider,
    ProviderConfig,
    ToolCallRequest,
)
from runtimes.assistant.tools import ToolError, execute_tool, known_tool_names, tool_schemas
from schemas.assistant import (
    AssistantChatRequestDTO,
    CitationDTO,
    TextEvent,
    ThinkingEvent,
    ToolCallEvent,
    DocumentProposalEvent,
)


class AssistantBudgetError(RuntimeError):
    """Raised when the conversation exceeds a configured budget."""


@dataclass(frozen=True)
class AssistantLimits:
    max_turns: int = 5
    max_tool_calls: int = 6
    max_history_messages: int = 20
    max_question_chars: int = 4_000
    tool_result_limit: int = 20


@dataclass
class AssistantRunResult:
    events: List[object] = field(default_factory=list)
    citations: List[CitationDTO] = field(default_factory=list)
    model: str | None = None
    turns: int = 0


@dataclass
class StreamChunk:
    """One step of a streaming run.

    `kind` is one of `thinking_delta` / `text_delta` / `tool_call` / `done`.
    Only the terminal `done` chunk carries `result`, so consumers always know
    when the run has finished and what the final accumulated state is.
    """

    kind: str
    data: dict = field(default_factory=dict)
    result: AssistantRunResult | None = None


SYSTEM_PROMPT = (
    "你是 NeverMiss 智能助理，由 NeverMiss 团队基于大语言模型构建，"
    "运行在 NeverMiss 的 AI 服务中。"
    "你的职责是帮助用户查询、理解和整理他们的群聊信息产物（任务、日程、文件、洞察）。"
    "你可以调用只读工具查询用户的任务、文件和洞察，"
    "然后基于查询结果用中文简洁回答。"
    "约束：只能使用提供的工具；不要编造工具返回中不存在的数据；"
    "回答中提到具体事项时，说明它来自哪个群组或文件。"
    # 文档生成：必须如实描述职责边界，否则模型会自行发明"回复确认"之类的流程，
    # 而界面并没有该机制（真实故障：用户打字"确认"后什么都没发生）。
    "关于文件生成：用户可以把某份文件附加给你作为参考，你可以读取它，"
    "并在此基础上生成一份新文件——保留原文件的结构与格式，替换或补充其中的内容。"
    "这适用于任何文件，不限于所谓「模板」：一份旧报告、一张台账、一份合同都可以作为参考。"
    "当用户要求这样做时，调用 read_document_structure 读取参考文件，"
    "再用 propose_document 产出生成方案。"
    "你只能产出方案，没有生成文件的能力——文件由服务端在用户确认后生成。"
    "方案提出后，界面上会出现确认按钮，由用户点击完成；"
    "不要要求用户回复文字如「确认」来推进，也不要声称你已经生成或即将生成文件。"
    "用户确认前，不要重复提交相同方案。"
)


def build_runtime_context(now: datetime | None = None) -> str:
    """模型可见的运行时快照：当前时间与时区。

    参照 DeepSeek Harness 的 time-context 做法——时间不是靠模型"猜"或从
    训练数据里回忆，而是**每次请求真实采样后注入**。此前提示词里没有任何
    时间信息，模型无法回答"今天有什么日程""这周的任务"，只能给出泛泛的
    回答，表现就是"答非所问"。

    抬头沿用 DSH 的 "supersedes earlier snapshots" 措辞，让模型知道快照会刷新。
    """
    moment = now or datetime.now().astimezone()
    # 例：2026-09-26 星期六 15:04 (UTC+08:00)
    stamp = moment.strftime("%Y-%m-%d %A %H:%M")
    offset = moment.strftime("%z")
    offset_text = f"{offset[:3]}:{offset[3:]}" if len(offset) == 5 else offset
    return (
        "当前运行时上下文（本快照会随每次请求刷新，覆盖此前的快照）：\n"
        f"- 当前时间：{stamp} (UTC{offset_text})\n"
        "- 涉及“今天 / 本周 / 最近”这类相对时间时，一律以上述时间为基准，"
        "不要使用训练数据中的日期。\n"
        "- 数据范围由服务端按你的账号与可见群组限定，你无法访问范围外的内容。"
    )


class AssistantRuntime:
    """Multi-turn assistant orchestration with a hard, fail-closed budget."""

    name = "assistant.chat"

    def __init__(
        self,
        provider: ChatProvider,
        *,
        limits: AssistantLimits | None = None,
        model: str = "deepseek-chat",
        tool_executor: Callable[[str, dict, AssistantChatRequestDTO], List[dict]] | None = None,
    ) -> None:
        self._provider = provider
        self._limits = limits or AssistantLimits()
        self._model = model
        self._execute_tool = tool_executor or execute_tool

    # ---------- validation ----------

    def validate_input(self, request: AssistantChatRequestDTO) -> None:
        if not request.accountId:
            raise AssistantBudgetError("accountId is required")
        if len(request.messages) > self._limits.max_history_messages:
            raise AssistantBudgetError("conversation history exceeds the configured limit")

        last_user = next((m for m in reversed(request.messages) if m.role == "user"), None)
        if last_user is None or not last_user.content.strip():
            raise AssistantBudgetError("a user question is required")
        if len(last_user.content) > self._limits.max_question_chars:
            raise AssistantBudgetError("question exceeds the configured character limit")

    # ---------- execution ----------

    def execute(self, request: AssistantChatRequestDTO) -> AssistantRunResult:
        self.validate_input(request)

        result = AssistantRunResult(model=self._model)
        conversation: List[ChatMessage] = [
            ChatMessage(role="system", content=SYSTEM_PROMPT),
            # 时间快照作为独立 system 消息注入：模型能拿到真实"现在"，
            # 而不是从训练数据里猜日期。
            ChatMessage(role="system", content=build_runtime_context()),
        ]
        for message in request.messages:
            role = "assistant" if message.role == "assistant" else "user"
            conversation.append(ChatMessage(role=role, content=message.content))

        tool_calls_used = 0
        started = time.perf_counter()
        # Accumulate real chain-of-thought across turns; never fabricate it.
        reasoning_parts: List[str] = []

        for _ in range(self._limits.max_turns):
            result.turns += 1
            turn: AssistantTurn = self._provider.complete_with_tools(
                conversation,
                tool_schemas(),
                ProviderConfig(model=self._model, temperature=0.2),
            )

            if turn.reasoning:
                reasoning_parts.append(turn.reasoning.strip())

            if not turn.wants_tools:
                elapsed_ms = int((time.perf_counter() - started) * 1000)
                reasoning_text = "\n\n".join(part for part in reasoning_parts if part)
                if reasoning_text:
                    # Only emit a thinking event when the model actually reasoned.
                    result.events.insert(0, ThinkingEvent(
                        text=reasoning_text,
                        durationMs=elapsed_ms,
                    ))
                result.events.append(TextEvent(content=turn.content))
                return result

            for call in turn.tool_calls:
                tool_calls_used += 1
                if tool_calls_used > self._limits.max_tool_calls:
                    raise AssistantBudgetError("tool call budget exceeded")
                self._run_single_tool(call, request, conversation, result, turn.reasoning)

        raise AssistantBudgetError("assistant did not converge within the turn budget")

    def execute_stream(self, request: AssistantChatRequestDTO) -> Iterator[StreamChunk]:
        """Streaming twin of `execute()`.

        Reuses `_run_single_tool` so tool execution and citation collection have a
        single source of truth. The emitted `AssistantRunResult` is built the same
        way as in `execute()`, so both paths must agree event-for-event; that
        equivalence is asserted by the test suite.
        """
        self.validate_input(request)

        result = AssistantRunResult(model=self._model)
        conversation: List[ChatMessage] = [
            ChatMessage(role="system", content=SYSTEM_PROMPT),
            # 时间快照作为独立 system 消息注入：模型能拿到真实"现在"，
            # 而不是从训练数据里猜日期。
            ChatMessage(role="system", content=build_runtime_context()),
        ]
        for message in request.messages:
            role = "assistant" if message.role == "assistant" else "user"
            conversation.append(ChatMessage(role=role, content=message.content))

        tool_calls_used = 0
        started = time.perf_counter()
        # Accumulate real chain-of-thought across turns; never fabricate it.
        reasoning_parts: List[str] = []

        for _ in range(self._limits.max_turns):
            result.turns += 1
            turn_reasoning: List[str] = []
            turn_content: List[str] = []
            tool_calls: List[ToolCallRequest] = []

            for delta in self._provider.stream_turn(
                conversation,
                tool_schemas(),
                ProviderConfig(model=self._model, temperature=0.2),
            ):
                if delta.reasoning:
                    turn_reasoning.append(delta.reasoning)
                    yield StreamChunk("thinking_delta", {"text": delta.reasoning})
                if delta.content:
                    turn_content.append(delta.content)
                    yield StreamChunk("text_delta", {"content": delta.content})
                if delta.tool_calls is not None:
                    tool_calls = list(delta.tool_calls)

            if turn_reasoning:
                reasoning_parts.append("".join(turn_reasoning).strip())

            if not tool_calls:
                elapsed_ms = int((time.perf_counter() - started) * 1000)
                reasoning_text = "\n\n".join(part for part in reasoning_parts if part)
                if reasoning_text:
                    result.events.insert(0, ThinkingEvent(
                        text=reasoning_text,
                        durationMs=elapsed_ms,
                    ))
                result.events.append(TextEvent(content="".join(turn_content)))
                yield StreamChunk("done", {}, result)
                return

            for call in tool_calls:
                tool_calls_used += 1
                if tool_calls_used > self._limits.max_tool_calls:
                    raise AssistantBudgetError("tool call budget exceeded")
                before = len(result.events)
                # Raw (pre-join, pre-strip) text: DeepSeek requires the reasoning
                # echoed back verbatim.
                self._run_single_tool(call, request, conversation, result, "".join(turn_reasoning))
                for event in result.events[before:]:
                    # 一次工具调用可能产出两类事件：工具状态，或文档提案。
                    # 必须按真实类型分派——把提案当工具序列化会因缺少
                    # tool/label 属性抛 AttributeError（真实故障）。
                    if isinstance(event, DocumentProposalEvent):
                        yield StreamChunk("document_proposal", event.model_dump())
                        continue
                    yield StreamChunk("tool_call", {
                        "tool": event.tool,
                        "label": event.label,
                        "status": event.status,
                        "summary": event.summary,
                    })

        raise AssistantBudgetError("assistant did not converge within the turn budget")

    def _run_single_tool(
        self,
        call: ToolCallRequest,
        request: AssistantChatRequestDTO,
        conversation: List[ChatMessage],
        result: AssistantRunResult,
        reasoning: str = "",
    ) -> None:
        if call.name not in known_tool_names():
            raise ToolError(f"unknown tool: {call.name}")

        label = self._label_for(call.name)
        try:
            arguments = self._parse_arguments(call)
            records = self._execute_tool(call.name, arguments, request)
            records = records[: self._limits.tool_result_limit]
            result.events.append(ToolCallEvent(
                tool=call.name,
                label=label,
                status="success",
                summary=f"找到 {len(records)} 条结果",
            ))
            self._collect_citations(call.name, records, result)
            self._collect_document_proposal(call.name, records, result)
        except Exception as failure:  # noqa: BLE001 - tool failure must degrade, not abort
            # A failed tool degrades the turn: the model gets a failure note and
            # can still answer, instead of the whole conversation erroring out.
            # 记录真实原因：含糊的"查询失败"既误导用户（并非查询类工具），
            # 也让模型无法据此自我纠正。
            failure_detail = str(failure) if failure else "未知错误"
            result.events.append(ToolCallEvent(
                tool=call.name,
                label=label,
                status="failed",
                summary=failure_detail,
            ))
            records = [{"error": failure_detail}]
            self._append_tool_exchange(conversation, call, records, reasoning)
            return

        # Feed the tool result back so the model can continue reasoning.
        self._append_tool_exchange(conversation, call, records, reasoning)

    @staticmethod
    def _append_tool_exchange(
        conversation: List[ChatMessage],
        call: ToolCallRequest,
        records: Sequence[dict],
        reasoning: str,
    ) -> None:
        """Record one assistant tool-call turn plus its result.

        The assistant message must carry the turn's `reasoning_content` back:
        DeepSeek's thinking mode rejects the follow-up request with HTTP 400 if
        the reasoning that produced the tool calls is dropped. Both the success
        and the degraded path go through here so neither can silently omit it.
        """
        conversation.append(ChatMessage(
            role="assistant",
            content="",
            tool_calls=[{
                "id": call.id,
                "type": "function",
                "function": {"name": call.name, "arguments": call.arguments},
            }],
            reasoning_content=reasoning or None,
        ))
        conversation.append(ChatMessage(
            role="tool",
            content=AssistantRuntime._stringify(records),
            tool_call_id=call.id,
        ))

    # ---------- helpers ----------

    @staticmethod
    def _parse_arguments(call: ToolCallRequest) -> dict:
        import json

        try:
            parsed = json.loads(call.arguments or "{}")
        except json.JSONDecodeError as exc:
            raise ToolError("tool arguments are not valid JSON") from exc
        if not isinstance(parsed, dict):
            raise ToolError("tool arguments must be an object")
        return parsed

    @staticmethod
    def _stringify(records: Sequence[dict]) -> str:
        import json

        return json.dumps(list(records), ensure_ascii=False)

    @staticmethod
    def _label_for(name: str) -> str:
        labels = {
            "query_tasks": "查询任务",
            "query_files": "查询文件",
            "query_insights": "查询洞察",
            "get_task_context": "获取任务上下文",
        }
        return labels.get(name, name)

    @staticmethod
    def _collect_document_proposal(
        name: str,
        records: Sequence[dict],
        result: AssistantRunResult,
    ) -> None:
        """Surface a document proposal as its own event.

        The tool already validated the payload (schemas.assistant), so this only
        lifts it into the event stream. No file is generated here — the user
        confirms first, then Java executes.
        """
        if name != "propose_document" or not records:
            return
        try:
            result.events.append(DocumentProposalEvent.model_validate(records[0]))
        except Exception:  # noqa: BLE001 - a malformed proposal must not abort the turn
            return

    @staticmethod
    def _collect_citations(name: str, records: Sequence[dict], result: AssistantRunResult) -> None:
        citation_type = {
            "query_tasks": "task",
            "query_files": "file",
            "query_insights": "insight",
        }.get(name)
        if citation_type is None:
            return
        for record in records[:5]:
            record_id = record.get("id") or record.get("fileId") or record.get("messageId")
            title = record.get("title") or record.get("fileName") or record.get("name")
            if record_id is None or not title:
                continue
            result.citations.append(CitationDTO(
                type=citation_type,
                id=str(record_id),
                title=str(title),
                # 透传来源，供前端区分"群聊收到"与"助理生成"
                source=str(record.get("source") or "GROUP"),
            ))
