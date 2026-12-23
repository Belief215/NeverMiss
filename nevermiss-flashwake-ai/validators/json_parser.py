from __future__ import annotations

import json
from typing import Any

from validators.errors import AgentProtocolError

_CODE_FENCE_START = "```"


def parse_json_array(raw_output: str) -> list[dict[str, Any]]:
    """Parse exactly one JSON array and reject prose or trailing content."""
    if not isinstance(raw_output, str) or not raw_output.strip():
        raise AgentProtocolError("model returned empty output")

    payload = raw_output.strip()
    if payload.startswith(_CODE_FENCE_START):
        lines = payload.splitlines()
        if len(lines) < 3 or not lines[-1].strip() == _CODE_FENCE_START:
            raise AgentProtocolError("incomplete markdown code fence")
        fence_language = lines[0].strip()[3:].strip().lower()
        if fence_language not in {"", "json"}:
            raise AgentProtocolError("unsupported markdown code fence")
        payload = "\n".join(lines[1:-1]).strip()

    if not payload.startswith("["):
        raise AgentProtocolError("model output must start with a JSON array")

    decoder = json.JSONDecoder()
    try:
        value, end = decoder.raw_decode(payload)
    except json.JSONDecodeError as exc:
        raise AgentProtocolError("model output is not valid JSON") from exc

    if payload[end:].strip():
        raise AgentProtocolError("model output contains trailing content")
    if not isinstance(value, list):
        raise AgentProtocolError("model output root must be an array")
    if not all(isinstance(item, dict) for item in value):
        raise AgentProtocolError("every model result must be an object")
    return value
