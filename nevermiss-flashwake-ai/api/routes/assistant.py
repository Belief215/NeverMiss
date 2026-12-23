"""Assistant runtime route.

Exposes POST /api/assistant/chat (buffered) and POST /api/assistant/chat/stream
(SSE). Scope (accountId / groupIds) is resolved by the Java backend from JWT;
this service only passes it through to read-only tools.
"""
from __future__ import annotations

import asyncio
import json
import logging

from fastapi import APIRouter
from fastapi.responses import StreamingResponse

from runtimes.assistant.runtime import AssistantBudgetError, AssistantRuntime
from schemas.assistant import AssistantChatRequestDTO

logger = logging.getLogger(__name__)
router = APIRouter()

_runtime: AssistantRuntime | None = None


def get_runtime() -> AssistantRuntime:
    """Lazily build the runtime so importing the app stays dependency-free."""
    global _runtime
    if _runtime is None:
        from config import AIProviderConfig
        from providers.deepseek import DeepSeekProvider

        config = AIProviderConfig.from_env()
        provider = DeepSeekProvider(
            api_key=config.api_key,
            base_url=config.base_url,
            default_model=config.default_model,
            timeout_seconds=config.timeout_seconds,
        )
        _runtime = AssistantRuntime(provider, model=config.default_model)
    return _runtime


def set_runtime(runtime: AssistantRuntime | None) -> None:
    """Test hook for injecting a fake runtime."""
    global _runtime
    _runtime = runtime


@router.post("/api/assistant/chat")
async def assistant_chat(request: AssistantChatRequestDTO):
    from harness.response import Result

    try:
        runtime = get_runtime()
        result = await asyncio.to_thread(runtime.execute, request)
    except AssistantBudgetError as exc:
        # Log the reason internally, but never leak budget details to the client.
        logger.warning("assistant rejected category=budget error=%s", type(exc).__name__)
        return Result.error("AI assistant could not process this request")
    except Exception as exc:  # noqa: BLE001 - never leak internals
        logger.warning("assistant failed category=%s", type(exc).__name__)
        return Result.error("AI assistant execution failed")

    return Result.success({
        "events": [event.model_dump() for event in result.events],
        "citations": [citation.model_dump() for citation in result.citations],
        "model": result.model,
        "turns": result.turns,
    })


def _sse(event: str, data: dict) -> str:
    """Encode one Server-Sent Event frame."""
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


@router.post("/api/assistant/chat/stream")
async def assistant_chat_stream(request: AssistantChatRequestDTO):
    """Streaming twin of /api/assistant/chat, consumed by the Java backend.

    Emits the same event contract the Java layer forwards to the browser:
    thinking_delta / text_delta / tool_call / done / error. Exactly one terminal
    event (done or error) is always produced.

    The generator below is synchronous on purpose: Starlette iterates sync
    generators in a threadpool, so the blocking provider call never stalls the
    event loop and no manual thread bridging is needed.
    """

    def event_source():
        try:
            runtime = get_runtime()
            for chunk in runtime.execute_stream(request):
                if chunk.kind == "done":
                    result = chunk.result
                    yield _sse("done", {
                        "citations": [c.model_dump() for c in result.citations],
                        "reasoning": _accumulated_reasoning(result),
                        "text": _accumulated_text(result),
                        "thinkingDurationMs": _thinking_duration(result),
                    })
                    return
                yield _sse(chunk.kind, chunk.data)
        except AssistantBudgetError as exc:
            # Log the reason internally, but never leak budget details to the client.
            logger.warning("assistant stream rejected category=budget error=%s", type(exc).__name__)
            yield _sse("error", {"message": "AI assistant could not process this request"})
        except Exception as exc:  # noqa: BLE001 - never leak internals
            logger.warning("assistant stream failed category=%s", type(exc).__name__)
            yield _sse("error", {"message": "AI assistant execution failed"})

    return StreamingResponse(
        event_source(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


def _accumulated_reasoning(result) -> str:
    for event in result.events:
        if getattr(event, "type", None) == "thinking":
            return event.text or ""
    return ""


def _accumulated_text(result) -> str:
    parts = [event.content or "" for event in result.events if getattr(event, "type", None) == "text"]
    return "".join(parts)


def _thinking_duration(result) -> int:
    for event in result.events:
        if getattr(event, "type", None) == "thinking":
            return event.durationMs or 0
    return 0
