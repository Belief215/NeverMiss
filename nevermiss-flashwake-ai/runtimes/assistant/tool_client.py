"""HTTP client for Assistant read-only tools.

Contract:
- GET only. There is deliberately no post/put/delete helper.
- The caller's scope (accountId / groupIds) is sent as query params so the Java
  backend can enforce tenant and group visibility.
- Results are trimmed to `limit` items to protect the prompt budget.
- Uses a reusable httpx.Client with trust_env=False so host proxy env vars
  (HTTP_PROXY / ALL_PROXY) never hijack internal backend calls.
"""
from __future__ import annotations

import threading
from typing import Any, List

try:
    import httpx2 as httpx
except ImportError:  # pragma: no cover - fallback for environments using httpx
    import httpx  # type: ignore[no-redef]

from config import get_env_float, get_env_str
from runtimes.assistant.tools import ToolError

BACKEND_API_URL = get_env_str("BACKEND_API_URL", "http://127.0.0.1:8080")
SERVICE_TOKEN = get_env_str("SERVICE_INTERNAL_TOKEN", "")
DEFAULT_TIMEOUT_SECONDS = get_env_float("ASSISTANT_TOOL_TIMEOUT_SECONDS", 10.0)

_HTTP_CLIENT: httpx.Client | None = None
_HTTP_CLIENT_LOCK = threading.Lock()


def _get_http_client() -> httpx.Client:
    """Return a shared, proxy-isolated httpx.Client for internal backend calls."""
    global _HTTP_CLIENT
    if _HTTP_CLIENT is None:
        with _HTTP_CLIENT_LOCK:
            if _HTTP_CLIENT is None:
                _HTTP_CLIENT = httpx.Client(
                    trust_env=False,
                    limits=httpx.Limits(max_connections=20, max_keepalive_connections=10),
                )
    return _HTTP_CLIENT


def close_http_client() -> None:
    """Release the shared internal HTTP connection pool on shutdown."""
    global _HTTP_CLIENT
    with _HTTP_CLIENT_LOCK:
        if _HTTP_CLIENT is not None:
            _HTTP_CLIENT.close()
            _HTTP_CLIENT = None


def _get(path: str, params: dict[str, Any]) -> Any:
    filtered_params = {k: v for k, v in params.items() if v not in (None, "", [])}
    base_url = (BACKEND_API_URL or get_env_str("BACKEND_API_URL", "http://127.0.0.1:8080")).rstrip("/")
    url = f"{base_url}{path}"

    headers = {"Accept": "application/json"}
    token = (SERVICE_TOKEN or get_env_str("SERVICE_INTERNAL_TOKEN", "")).strip()
    if token:
        # Matches Java's ServiceTokenFilter (X-Service-Token).
        headers["X-Service-Token"] = token

    try:
        response = _get_http_client().get(
            url,
            params=filtered_params,
            headers=headers,
            timeout=DEFAULT_TIMEOUT_SECONDS,
        )
        response.raise_for_status()
        payload = response.json()
    except httpx.HTTPStatusError as exc:
        raise ToolError(f"tool request failed: {path} (HTTP {exc.response.status_code})") from exc
    except Exception as exc:  # noqa: BLE001 - normalise transport failure
        raise ToolError(f"tool request failed: {path} ({type(exc).__name__})") from exc

    if not isinstance(payload, dict) or payload.get("code") != 200:
        raise ToolError(f"tool request returned non-success: {path}")

    return payload.get("data")


def _scope_params(account_id: int, group_ids: List[int]) -> dict[str, Any]:
    return {
        "accountId": account_id,
        "groupIds": ",".join(str(g) for g in group_ids),
    }


def fetch_tasks(account_id: int, group_ids: List[int], limit: int = 20) -> List[dict]:
    data = _get("/internal/assistant/tasks", {**_scope_params(account_id, group_ids), "limit": limit})
    return _records(data)[:limit]


def fetch_files(account_id: int, group_ids: List[int], limit: int = 20) -> List[dict]:
    data = _get("/internal/assistant/files", {**_scope_params(account_id, group_ids), "limit": limit})
    if isinstance(data, list):
        return data[:limit]
    return _records(data)[:limit]


def fetch_insights(account_id: int, group_ids: List[int], limit: int = 20) -> List[dict]:
    data = _get("/internal/assistant/insights", {**_scope_params(account_id, group_ids), "limit": limit})
    return _records(data)[:limit]


def fetch_task_context(account_id: int, group_ids: List[int], task_id: int, limit: int = 20) -> List[dict]:
    data = _get(f"/internal/assistant/tasks/{task_id}/context", {**_scope_params(account_id, group_ids), "limit": limit})
    if isinstance(data, list):
        return data[:limit]
    return _records(data)[:limit]


def fetch_document_structure(account_id: int, group_ids: List[int], file_id: str) -> dict:
    """Fetch the structure of the user-selected template file.

    file_id comes from the request scope (the user picked it in the UI), never
    from the model — see docs/specs/Assistant_Document_Generation.md 5.2.
    Returns a single object, not a list.
    """
    data = _get(
        "/internal/assistant/document/structure",
        {**_scope_params(account_id, group_ids), "fileId": file_id},
    )
    if not isinstance(data, dict):
        raise ToolError("document structure returned unexpected payload")
    return data


def _records(data: Any) -> List[dict]:
    """Normalise either a page object or a bare list into a list of dicts."""
    if isinstance(data, list):
        return [item for item in data if isinstance(item, dict)]
    if isinstance(data, dict):
        records = data.get("records")
        if isinstance(records, list):
            return [item for item in records if isinstance(item, dict)]
    return []
