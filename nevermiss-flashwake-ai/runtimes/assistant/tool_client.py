"""HTTP client for Assistant read-only tools.

Contract:
- GET only. There is deliberately no post/put/delete helper.
- The caller's scope (accountId / groupIds) is sent as query params so the Java
  backend can enforce tenant and group visibility.
- Results are trimmed to `limit` items to protect the prompt budget.
"""
from __future__ import annotations

import json
import os
from typing import Any, List
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from env_loader import load_local_env
from runtimes.assistant.tools import ToolError

# Load .env here rather than relying on an importer having done it: the constants
# below are read at import time, so without this the module silently falls back to
# the default backend URL and an empty service token (-> every tool call 401).
load_local_env()

BACKEND_API_URL = os.getenv("BACKEND_API_URL", "http://127.0.0.1:8080")
SERVICE_TOKEN = os.getenv("SERVICE_INTERNAL_TOKEN", "")
DEFAULT_TIMEOUT_SECONDS = float(os.getenv("ASSISTANT_TOOL_TIMEOUT_SECONDS", "10"))


def _get(path: str, params: dict[str, Any]) -> Any:
    query = urlencode({k: v for k, v in params.items() if v not in (None, "", [])})
    url = f"{BACKEND_API_URL}{path}"
    if query:
        url = f"{url}?{query}"

    headers = {"Accept": "application/json"}
    if SERVICE_TOKEN:
        # Matches Java's ServiceTokenFilter (X-Service-Token).
        headers["X-Service-Token"] = SERVICE_TOKEN

    request = Request(url, headers=headers, method="GET")  # GET-only by construction
    try:
        with urlopen(request, timeout=DEFAULT_TIMEOUT_SECONDS) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except Exception as exc:  # noqa: BLE001 - normalise transport failure
        raise ToolError(f"tool request failed: {path}") from exc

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
