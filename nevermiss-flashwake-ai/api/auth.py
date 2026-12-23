"""Fail-closed shared-secret authentication for nevermiss-flashwake-ai HTTP endpoints.

Protects all business routes (and auto-generated docs/schema routes) with the
same X-Service-Token / SERVICE_INTERNAL_TOKEN convention already used on the
Java /internal/** boundary. Only GET /healthz remains public.
"""
from __future__ import annotations

import hmac
import json
import logging

from config import get_env_str
from env_loader import load_local_env

logger = logging.getLogger(__name__)

SERVICE_TOKEN_HEADER = "X-Service-Token"
SERVICE_TOKEN_HEADER_BYTES = b"x-service-token"
SERVICE_TOKEN_ENV = "SERVICE_INTERNAL_TOKEN"
PUBLIC_GET_PATHS = frozenset({"/healthz"})

# Load local .env once so uvicorn startup picks up SERVICE_INTERNAL_TOKEN
# without overwriting real process environment variables.
load_local_env()


def get_configured_service_token() -> str:
    """Read the shared service token dynamically from environment."""
    return get_env_str(SERVICE_TOKEN_ENV, "").strip()


def verify_service_token(presented: str | None, expected: str | None = None) -> bool:
    """Constant-time verification of X-Service-Token; fail-closed when unset."""
    expected_token = get_configured_service_token() if expected is None else expected.strip()
    if not expected_token or not presented:
        return False
    presented_token = presented.strip()
    if not presented_token:
        return False
    return hmac.compare_digest(
        presented_token.encode("utf-8"),
        expected_token.encode("utf-8"),
    )


def _extract_header(scope: dict, header_name_lower: bytes) -> str | None:
    for name, value in scope.get("headers") or ():
        if name.lower() == header_name_lower:
            try:
                return value.decode("latin-1")
            except Exception:  # noqa: BLE001
                return None
    return None


async def _send_unauthorized(send) -> None:
    body = json.dumps({"code": 401, "msg": "Unauthorized"}).encode("utf-8")
    await send(
        {
            "type": "http.response.start",
            "status": 401,
            "headers": [
                (b"content-type", b"application/json"),
                (b"content-length", str(len(body)).encode("ascii")),
            ],
        }
    )
    await send({"type": "http.response.body", "body": body, "more_body": False})


class ServiceTokenMiddleware:
    """Pure ASGI middleware enforcing X-Service-Token on all non-healthz HTTP routes.

    Implemented as pure ASGI (rather than Starlette BaseHTTPMiddleware) so SSE
    streaming on /api/assistant/chat/stream is never buffered.
    """

    def __init__(self, app) -> None:
        self.app = app

    async def __call__(self, scope, receive, send) -> None:
        if scope.get("type") != "http":
            await self.app(scope, receive, send)
            return

        method = (scope.get("method") or "").upper()
        path = scope.get("path") or ""
        if method == "GET" and path in PUBLIC_GET_PATHS:
            await self.app(scope, receive, send)
            return

        expected = get_configured_service_token()
        if not expected:
            logger.warning("ai auth rejected path=%s reason=token_unconfigured", path)
            await _send_unauthorized(send)
            return

        presented = _extract_header(scope, SERVICE_TOKEN_HEADER_BYTES)
        if not verify_service_token(presented, expected=expected):
            logger.warning("ai auth rejected path=%s reason=invalid_or_missing_token", path)
            await _send_unauthorized(send)
            return

        await self.app(scope, receive, send)
