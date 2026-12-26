"""Assistant runtime route.

Exposes POST /api/assistant/chat (buffered) and POST /api/assistant/chat/stream
(SSE). Scope (accountId / groupIds) is resolved by the Java backend from JWT;
this service only passes it through to read-only tools.
"""
from __future__ import annotations

import asyncio
import json
import logging
import threading

from fastapi import APIRouter
from fastapi.responses import StreamingResponse

from api.response import Result
from config import AIProviderConfig
from providers.deepseek import get_default_provider
from runtimes.assistant.runtime import (
    AssistantBudgetError,
    AssistantLimits,
    AssistantRuntime,
)
from schemas.assistant import AssistantChatRequestDTO

logger = logging.getLogger(__name__)
router = APIRouter()

CONFIG = AIProviderConfig.from_env()
ASSISTANT_SEMAPHORE = threading.BoundedSemaphore(CONFIG.assistant_max_concurrency)
ASSISTANT_ACQUIRE_TIMEOUT_SECONDS = 5.0

_runtime: AssistantRuntime | None = None
_runtime_lock = threading.Lock()


def get_runtime() -> AssistantRuntime:
    """Lazily build the runtime sharing the default provider instance."""
    global _runtime
    if _runtime is None:
        with _runtime_lock:
            if _runtime is None:
                provider = get_default_provider()
                limits = AssistantLimits(
                    max_total_history_chars=CONFIG.assistant_max_history_chars,
                    max_duration_seconds=CONFIG.assistant_max_duration_seconds,
                    max_tokens=CONFIG.assistant_max_tokens,
                )
                _runtime = AssistantRuntime(
                    provider,
                    limits=limits,
                    model=CONFIG.assistant_model or provider.default_model,
                )
    return _runtime


def set_runtime(runtime: AssistantRuntime | None) -> None:
    """Test hook for injecting a fake runtime."""
    global _runtime
    with _runtime_lock:
        _runtime = runtime


def _execute_buffered_with_limit(request: AssistantChatRequestDTO):
    if not ASSISTANT_SEMAPHORE.acquire(timeout=ASSISTANT_ACQUIRE_TIMEOUT_SECONDS):
        raise TimeoutError("assistant concurrency saturated")
    try:
        return get_runtime().execute(request)
    finally:
        ASSISTANT_SEMAPHORE.release()


@router.post("/api/assistant/chat")
async def assistant_chat(request: AssistantChatRequestDTO):
    try:
        result = await asyncio.to_thread(_execute_buffered_with_limit, request)
    except TimeoutError:
        logger.warning("assistant rejected category=concurrency_saturated")
        return Result.error("AI assistant is busy, please try again shortly")
    except AssistantBudgetError as exc:
        # Log the reason internally, but never leak budget details to the client.
        logger.warning("assistant rejected category=budget error=%s reason=%s", type(exc).__name__, str(exc)[:200])
        return Result.error("AI assistant could not process this request")
    except Exception as exc:  # noqa: BLE001 - never leak internals
        logger.warning("assistant failed category=%s reason=%s", type(exc).__name__, str(exc)[:200])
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
    thinking_delta / text_delta / tool_call / document_proposal / done / error.
    Exactly one terminal event (done or error) is always produced.

    The generator below is synchronous on purpose: Starlette iterates sync
    generators in a threadpool, so the blocking provider call never stalls the
    event loop and no manual thread bridging is needed.
    """

    def event_source():
        if not ASSISTANT_SEMAPHORE.acquire(timeout=ASSISTANT_ACQUIRE_TIMEOUT_SECONDS):
            logger.warning("assistant stream rejected category=concurrency_saturated")
            yield _sse("error", {"message": "AI assistant is busy, please try again shortly"})
            return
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
            logger.warning("assistant stream rejected category=budget error=%s reason=%s", type(exc).__name__, str(exc)[:200])
            yield _sse("error", {"message": "AI assistant could not process this request"})
        except Exception as exc:  # noqa: BLE001 - never leak internals
            logger.warning("assistant stream failed category=%s reason=%s", type(exc).__name__, str(exc)[:200])
            yield _sse("error", {"message": "AI assistant execution failed"})
        finally:
            ASSISTANT_SEMAPHORE.release()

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
