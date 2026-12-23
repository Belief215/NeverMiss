from __future__ import annotations

import os
from typing import Iterator

from fastapi import HTTPException
from openai import OpenAI
from openai.lib.streaming.chat import ChatCompletionStreamState

from env_loader import load_local_env
from providers.base import (
    AssistantTurn,
    ChatMessage,
    ChatProvider,
    ProviderConfig,
    StreamDelta,
    ToolCallRequest,
)

load_local_env()

DEEPSEEK_API_KEY = os.getenv("DEEPSEEK_API_KEY")
DEEPSEEK_BASE_URL = os.getenv("DEEPSEEK_BASE_URL", "https://api.deepseek.com")
DEFAULT_CHAT_MODEL = os.getenv("DEEPSEEK_CHAT_MODEL", "deepseek-v4-flash")
DEFAULT_TIMEOUT_SECONDS = float(os.getenv("DEEPSEEK_TIMEOUT_SECONDS", "60"))


def get_ds_client() -> OpenAI:
    """Keep legacy provider-client helper for compatibility."""
    if not DEEPSEEK_API_KEY:
        raise HTTPException(status_code=503, detail="AI provider is not configured")
    return OpenAI(
        api_key=DEEPSEEK_API_KEY,
        base_url=DEEPSEEK_BASE_URL,
        timeout=DEFAULT_TIMEOUT_SECONDS,
        max_retries=0,
    )


class DeepSeekProvider(ChatProvider):
    """OpenAI-compatible DeepSeek provider implementation."""

    def __init__(
        self,
        api_key: str | None = None,
        base_url: str | None = None,
        default_model: str | None = None,
        timeout_seconds: float | None = None,
    ) -> None:
        self.api_key = api_key or DEEPSEEK_API_KEY
        self.base_url = base_url or DEEPSEEK_BASE_URL
        self.default_model = default_model or DEFAULT_CHAT_MODEL
        self.timeout_seconds = timeout_seconds if timeout_seconds is not None else DEFAULT_TIMEOUT_SECONDS

    def _client(self) -> OpenAI:
        if not self.api_key:
            raise HTTPException(status_code=503, detail="AI provider is not configured")
        return OpenAI(
            api_key=self.api_key,
            base_url=self.base_url,
            timeout=self.timeout_seconds,
            max_retries=0,
        )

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
        """Real streaming turn.

        Reliability note: DeepSeek splits `tool_calls` across deltas
        (`id` / `function.name` / `function.arguments` arrive as separate
        fragments). Reassembling those by hand is a silent-failure trap, so the
        official SDK accumulator (`ChatCompletionStreamState`) owns that job and
        we only forward text/reasoning deltas as they arrive.
        """
        payload = self._build_payload(messages)

        stream = self._client().chat.completions.create(
            model=config.model or self.default_model,
            messages=payload,
            tools=tools or None,
            stream=True,
            temperature=config.temperature,
            max_tokens=config.max_tokens,
        )

        state = ChatCompletionStreamState(input_tools=tools) if tools else ChatCompletionStreamState()
        for chunk in stream:
            state.handle_chunk(chunk)
            if not chunk.choices:
                continue
            delta = chunk.choices[0].delta
            reasoning = DeepSeekProvider._extract_delta_reasoning(delta)
            content = getattr(delta, "content", None) or ""
            if reasoning or content:
                yield StreamDelta(reasoning=reasoning, content=content)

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
    def _extract_delta_reasoning(delta) -> str:
        """Read `reasoning_content` from a streaming delta."""
        reasoning = getattr(delta, "reasoning_content", None)
        if reasoning:
            return str(reasoning)
        extra = getattr(delta, "model_extra", None) or {}
        reasoning = extra.get("reasoning_content")
        return str(reasoning) if reasoning else ""

    @staticmethod
    def _extract_reasoning(message) -> str:
        """Read DeepSeek's chain-of-thought field.

        The OpenAI SDK drops unknown fields onto `model_extra`, so both the
        attribute and the extra dict are checked to stay compatible across
        SDK versions.
        """
        reasoning = getattr(message, "reasoning_content", None)
        if reasoning:
            return str(reasoning)

        extra = getattr(message, "model_extra", None) or {}
        reasoning = extra.get("reasoning_content")
        return str(reasoning) if reasoning else ""
