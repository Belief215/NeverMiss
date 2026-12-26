from __future__ import annotations

import threading
from typing import Iterator

try:
    import httpx2 as httpx
except ImportError:  # pragma: no cover - fallback for environments using httpx
    import httpx  # type: ignore[no-redef]
from fastapi import HTTPException
from openai import OpenAI
from openai.lib.streaming.chat import ChatCompletionStreamState

from config import AIProviderConfig
from providers.base import (
    AssistantTurn,
    ChatMessage,
    ChatProvider,
    ProviderConfig,
    StreamDelta,
    ToolCallRequest,
)

_DEFAULT_CONFIG = AIProviderConfig.from_env()
DEEPSEEK_API_KEY = _DEFAULT_CONFIG.api_key
DEEPSEEK_BASE_URL = _DEFAULT_CONFIG.base_url
DEFAULT_CHAT_MODEL = _DEFAULT_CONFIG.default_model
DEFAULT_TIMEOUT_SECONDS = _DEFAULT_CONFIG.timeout_seconds
DEFAULT_MAX_RETRIES = _DEFAULT_CONFIG.provider_max_retries

_DEFAULT_PROVIDER: DeepSeekProvider | None = None
_DEFAULT_PROVIDER_LOCK = threading.Lock()


def get_default_provider() -> DeepSeekProvider:
    """Return a shared process-wide DeepSeekProvider configured from env."""
    global _DEFAULT_PROVIDER
    if _DEFAULT_PROVIDER is None:
        with _DEFAULT_PROVIDER_LOCK:
            if _DEFAULT_PROVIDER is None:
                config = AIProviderConfig.from_env()
                _DEFAULT_PROVIDER = DeepSeekProvider(
                    api_key=config.api_key,
                    base_url=config.base_url,
                    default_model=config.default_model,
                    timeout_seconds=config.timeout_seconds,
                    max_retries=config.provider_max_retries,
                )
    return _DEFAULT_PROVIDER


def close_default_provider() -> None:
    """Release the shared process-wide provider HTTP connection pool on shutdown."""
    global _DEFAULT_PROVIDER
    with _DEFAULT_PROVIDER_LOCK:
        if _DEFAULT_PROVIDER is not None:
            _DEFAULT_PROVIDER.close()
            _DEFAULT_PROVIDER = None


class DeepSeekProvider(ChatProvider):
    """OpenAI-compatible DeepSeek provider with reusable HTTP connection pooling."""

    def __init__(
        self,
        api_key: str | None = None,
        base_url: str | None = None,
        default_model: str | None = None,
        timeout_seconds: float | None = None,
        max_retries: int | None = None,
    ) -> None:
        self.api_key = api_key or DEEPSEEK_API_KEY
        self.base_url = base_url or DEEPSEEK_BASE_URL
        self.default_model = default_model or DEFAULT_CHAT_MODEL
        self.timeout_seconds = timeout_seconds if timeout_seconds is not None else DEFAULT_TIMEOUT_SECONDS
        self.max_retries = max_retries if max_retries is not None else DEFAULT_MAX_RETRIES
        self._client_lock = threading.Lock()
        self._http_client: httpx.Client | None = None
        self._cached_client: OpenAI | None = None
        self._cached_stream_client: OpenAI | None = None

    def _get_http_client(self) -> httpx.Client:
        if self._http_client is None:
            self._http_client = httpx.Client(
                timeout=httpx.Timeout(self.timeout_seconds, connect=10.0),
                limits=httpx.Limits(max_connections=32, max_keepalive_connections=16),
            )
        return self._http_client

    def _client(self) -> OpenAI:
        """Return a reusable OpenAI client for non-streaming calls (with transient retries)."""
        if not self.api_key:
            raise HTTPException(status_code=503, detail="AI provider is not configured")
        if self._cached_client is None:
            with self._client_lock:
                if self._cached_client is None:
                    self._cached_client = OpenAI(
                        api_key=self.api_key,
                        base_url=self.base_url,
                        timeout=self.timeout_seconds,
                        max_retries=self.max_retries,
                        http_client=self._get_http_client(),
                    )
        return self._cached_client

    def _stream_client(self) -> OpenAI:
        """Return a reusable OpenAI client with max_retries=0 for streaming calls.

        Streaming must not retry mid-stream to avoid duplicating partial tokens.
        Shares the same underlying httpx.Client connection pool as `_client()`.
        When `_client()` is monkeypatched in tests, delegates to `_client()`.
        """
        client = self._client()
        if client is not self._cached_client:
            return client
        if self._cached_stream_client is None:
            with self._client_lock:
                if self._cached_stream_client is None:
                    self._cached_stream_client = OpenAI(
                        api_key=self.api_key,
                        base_url=self.base_url,
                        timeout=self.timeout_seconds,
                        max_retries=0,
                        http_client=self._get_http_client(),
                    )
        return self._cached_stream_client

    def close(self) -> None:
        """Close the shared underlying httpx connection pool."""
        with self._client_lock:
            self._cached_client = None
            self._cached_stream_client = None
            if self._http_client is not None:
                self._http_client.close()
                self._http_client = None

    def complete(
        self,
        messages: list[ChatMessage],
        config: ProviderConfig,
    ) -> str:
        response = self._client().chat.completions.create(
            model=config.model or self.default_model,
            messages=[
                {"role": message.role, "content": message.content}
                for message in messages
            ],
            stream=False,
            temperature=config.temperature,
            max_tokens=config.max_tokens,
        )
        if not response.choices or not response.choices[0].message.content:
            raise RuntimeError("model returned no content")
        return response.choices[0].message.content

    def complete_with_tools(
        self,
        messages: list[ChatMessage],
        tools: list[dict],
        config: ProviderConfig,
    ) -> AssistantTurn:
        payload = self._build_payload(messages)

        response = self._client().chat.completions.create(
            model=config.model or self.default_model,
            messages=payload,
            tools=tools or None,
            stream=False,
            temperature=config.temperature,
            max_tokens=config.max_tokens,
        )
        if not response.choices:
            raise RuntimeError("model returned no choices")

        message = response.choices[0].message
        return AssistantTurn(
            content=message.content or "",
            tool_calls=DeepSeekProvider._extract_tool_calls(message),
            reasoning=DeepSeekProvider._extract_reasoning(message),
        )

    def stream_turn(
        self,
        messages: list[ChatMessage],
        tools: list[dict],
        config: ProviderConfig,
    ) -> Iterator[StreamDelta]:
        """Real streaming turn with deterministic stream cleanup on exit/cancel.

        Reliability note: DeepSeek splits `tool_calls` across deltas
        (`id` / `function.name` / `function.arguments` arrive as separate
        fragments). Reassembling those by hand is a silent-failure trap, so the
        official SDK accumulator (`ChatCompletionStreamState`) owns that job and
        we only forward text/reasoning deltas as they arrive.
        """
        payload = self._build_payload(messages)

        stream = self._stream_client().chat.completions.create(
            model=config.model or self.default_model,
            messages=payload,
            tools=tools or None,
            stream=True,
            temperature=config.temperature,
            max_tokens=config.max_tokens,
        )

        state = ChatCompletionStreamState(input_tools=tools) if tools else ChatCompletionStreamState()
        try:
            for chunk in stream:
                state.handle_chunk(chunk)
                if not chunk.choices:
                    continue
                delta = chunk.choices[0].delta
                reasoning = DeepSeekProvider._extract_reasoning(delta)
                content = getattr(delta, "content", None) or ""
                if reasoning or content:
                    yield StreamDelta(reasoning=reasoning, content=content)
        finally:
            close = getattr(stream, "close", None)
            if callable(close):
                close()

        completion = state.get_final_completion()
        message = completion.choices[0].message if completion.choices else None
        yield StreamDelta(
            tool_calls=DeepSeekProvider._extract_tool_calls(message) if message is not None else [],
        )

    @staticmethod
    def _build_payload(messages: list[ChatMessage]) -> list[dict]:
        payload = []
        for message in messages:
            item: dict = {"role": message.role, "content": message.content}
            if message.tool_calls:
                item["tool_calls"] = message.tool_calls
            if message.tool_call_id:
                item["tool_call_id"] = message.tool_call_id
            # Required by DeepSeek thinking mode: the assistant turn that issued
            # the tool calls must repeat its reasoning, or the follow-up request
            # is rejected with HTTP 400.
            if message.reasoning_content:
                item["reasoning_content"] = message.reasoning_content
            payload.append(item)
        return payload

    @staticmethod
    def _extract_tool_calls(message) -> list[ToolCallRequest]:
        tool_calls = []
        for call in (getattr(message, "tool_calls", None) or []):
            tool_calls.append(
                ToolCallRequest(
                    id=getattr(call, "id", "") or "",
                    name=getattr(call.function, "name", "") or "",
                    arguments=getattr(call.function, "arguments", "{}") or "{}",
                )
            )
        return tool_calls

    @staticmethod
    def _extract_reasoning(message_or_delta) -> str:
        """Read DeepSeek's chain-of-thought field from a message or stream delta.

        The OpenAI SDK drops unknown fields onto `model_extra`, so both the
        attribute and the extra dict are checked to stay compatible across
        SDK versions.
        """
        reasoning = getattr(message_or_delta, "reasoning_content", None)
        if reasoning:
            return str(reasoning)

        extra = getattr(message_or_delta, "model_extra", None) or {}
        reasoning = extra.get("reasoning_content")
        return str(reasoning) if reasoning else ""
