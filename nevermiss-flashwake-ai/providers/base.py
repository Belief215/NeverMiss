from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any, Iterator, List


@dataclass
class ChatMessage:
    role: str
    content: str
    tool_calls: List[Any] | None = None
    tool_call_id: str | None = None
    # DeepSeek's thinking mode rejects a follow-up request unless the
    # `reasoning_content` of the assistant turn that requested the tool calls is
    # echoed back verbatim (HTTP 400 otherwise). Plain chat models leave it None.
    reasoning_content: str | None = None


@dataclass
class ProviderConfig:
    model: str
    temperature: float = 0.1
    max_tokens: int | None = None
    timeout_seconds: float = 60.0
    max_retries: int = 0


@dataclass
class ToolCallRequest:
    """One tool call requested by the model."""

    id: str
    name: str
    arguments: str = "{}"


@dataclass
class AssistantTurn:
    """Normalised, provider-agnostic result of one assistant turn."""

    content: str = ""
    tool_calls: List[ToolCallRequest] = field(default_factory=list)
    # Chain-of-thought text when the provider exposes one
    # (DeepSeek returns it as `reasoning_content`). Empty for plain chat models.
    reasoning: str = ""

    @property
    def wants_tools(self) -> bool:
        return len(self.tool_calls) > 0


@dataclass
class StreamDelta:
    """One incremental piece of a streaming turn.

    `reasoning` and `content` are append-only text deltas that callers forward
    immediately. `tool_calls` is only populated on the terminal delta of a turn,
    because a tool call is only usable once every fragment has been assembled.
    """

    reasoning: str = ""
    content: str = ""
    tool_calls: List[ToolCallRequest] | None = None

    @property
    def is_terminal(self) -> bool:
        return self.tool_calls is not None


class ChatProvider(ABC):
    """Provider abstraction shared by the controlled agent and the assistant."""

    @abstractmethod
    def complete(
        self,
        messages: List[ChatMessage],
        config: ProviderConfig,
    ) -> str:
        """Plain text or JSON completion without tool calling."""

    @abstractmethod
    def complete_with_tools(
        self,
        messages: List[ChatMessage],
        tools: List[dict[str, Any]],
        config: ProviderConfig,
    ) -> AssistantTurn:
        """Tool-calling completion, normalised into AssistantTurn."""

    def stream_turn(
        self,
        messages: List[ChatMessage],
        tools: List[dict[str, Any]],
        config: ProviderConfig,
    ) -> Iterator[StreamDelta]:
        """Streaming variant of `complete_with_tools`.

        Default implementation degrades to the non-streaming path and emits the
        whole turn as a single terminal delta. Providers that support real
        streaming override this. Keeping a working default means existing
        providers and test doubles need no changes, and the runtime can always
        fall back to a correct (if not incremental) result.
        """
        turn = self.complete_with_tools(messages, tools, config)
        yield StreamDelta(
            reasoning=turn.reasoning,
            content=turn.content,
            tool_calls=list(turn.tool_calls),
        )
