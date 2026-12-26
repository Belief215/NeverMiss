from __future__ import annotations

import re
from datetime import datetime
from typing import Any, Iterable

from pydantic import ValidationError

from schemas import AiBatchRequestDTO, ExtractedTaskItem
from validators.errors import AgentProtocolError

_NULL_LIKE_VALUES = frozenset({"", "null", "none", "无", "待定", "n/a"})
_RE_DT_FULL = re.compile(r"^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}$")
_RE_DT_MINUTE = re.compile(r"^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}$")
_RE_DATE_ONLY = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _normalize_due_time(value: Any) -> Any:
    """Safely normalise common ISO/date-only model quirks without accepting bogus formats."""
    if value is None:
        return None
    if not isinstance(value, str):
        return value

    text = value.strip()
    if text.lower() in _NULL_LIKE_VALUES or text in _NULL_LIKE_VALUES:
        return None

    candidate: str | None = None
    if _RE_DT_FULL.match(text):
        candidate = text.replace("T", " ")
    elif _RE_DT_MINUTE.match(text):
        candidate = f"{text.replace('T', ' ')}:00"
    elif _RE_DATE_ONLY.match(text):
        candidate = f"{text} 18:00:00"
    else:
        # Leave unrecognised formats (e.g. slash dates) untouched so Pydantic rejects them.
        return text

    try:
        datetime.strptime(candidate, "%Y-%m-%d %H:%M:%S")
    except ValueError as exc:
        raise AgentProtocolError(f"due_time is not a valid calendar date: {candidate}") from exc
    return candidate


def _normalize_raw_item(raw_item: dict[str, Any]) -> dict[str, Any]:
    item = dict(raw_item)

    for key in ("due_time", "dueTime"):
        if key in item:
            item[key] = _normalize_due_time(item[key])

    for key in ("source_msg_ids", "sourceMsgIds"):
        if key in item and isinstance(item[key], list):
            normalised_ids: list[Any] = []
            for entry in item[key]:
                if isinstance(entry, bool):
                    normalised_ids.append(entry)
                elif isinstance(entry, int):
                    normalised_ids.append(str(entry))
                elif isinstance(entry, str):
                    stripped = entry.strip()
                    if stripped:
                        normalised_ids.append(stripped)
                else:
                    normalised_ids.append(entry)
            # Deduplicate while preserving order when all entries are strings.
            if all(isinstance(x, str) for x in normalised_ids):
                normalised_ids = list(dict.fromkeys(normalised_ids))
            item[key] = normalised_ids

    if "action" in item and isinstance(item["action"], str):
        stripped_action = item["action"].strip()
        if stripped_action in {"0", "1", "2"}:
            item["action"] = int(stripped_action)

    for key in ("target_id", "targetId"):
        if key in item and isinstance(item[key], str):
            stripped_target = item[key].strip()
            if stripped_target.lower() in _NULL_LIKE_VALUES or stripped_target in _NULL_LIKE_VALUES:
                item[key] = None
            elif stripped_target.isdigit():
                item[key] = int(stripped_target)

    for key in ("item_type", "itemType"):
        if key in item and isinstance(item[key], str):
            item[key] = item[key].strip().upper()

    if "priority" in item and isinstance(item["priority"], str):
        item["priority"] = item["priority"].strip().upper()

    if "owners" in item:
        if item["owners"] is None:
            item["owners"] = []
        elif isinstance(item["owners"], list):
            item["owners"] = [
                owner.strip()
                for owner in item["owners"]
                if isinstance(owner, str) and owner.strip()
            ] if all(isinstance(owner, str) for owner in item["owners"]) else item["owners"]

    for key in ("file_count", "fileCount"):
        if key in item and item[key] is None:
            item[key] = 0

    return item


def _brief_validation_error(exc: ValidationError) -> str:
    parts: list[str] = []
    for err in exc.errors()[:3]:
        loc = ".".join(str(x) for x in err.get("loc", ()))
        msg = str(err.get("msg", ""))
        parts.append(f"{loc}: {msg}" if loc else msg)
    return "; ".join(parts) or "schema mismatch"


def validate_action_plan(
    raw_items: Iterable[dict[str, Any]],
    request: AiBatchRequestDTO,
    *,
    max_items: int = 50,
) -> list[ExtractedTaskItem]:
    """Validate item fields and cross-reference IDs against this request only."""
    raw_items = list(raw_items)
    if len(raw_items) > max_items:
        raise AgentProtocolError(f"model returned too many items ({len(raw_items)} > {max_items})")

    current_message_ids = {
        str(message.msgId).strip()
        for message in request.messages
        if message.msgId is not None and str(message.msgId).strip()
    }
    history_ids = {task.id for task in request.extractedItems}
    validated: list[ExtractedTaskItem] = []
    target_actions: dict[int, int] = {}

    for idx, raw_item in enumerate(raw_items):
        normalized = _normalize_raw_item(raw_item)
        try:
            item = ExtractedTaskItem.model_validate(normalized)
        except ValidationError as exc:
            raise AgentProtocolError(
                f"model result violates the output schema (item[{idx}]: {_brief_validation_error(exc)})"
            ) from exc

        source_ids = list(dict.fromkeys(str(source_id).strip() for source_id in item.source_msg_ids if str(source_id).strip()))
        if not source_ids:
            raise AgentProtocolError(f"item[{idx}] source_msg_ids cannot be empty")
        if not current_message_ids.issuperset(source_ids):
            unknown = [sid for sid in source_ids if sid not in current_message_ids][:3]
            raise AgentProtocolError(f"model referenced a message outside this batch: {unknown}")

        if item.action in (1, 2):
            if item.target_id not in history_ids:
                raise AgentProtocolError(f"model referenced an invalid history target: {item.target_id}")
            previous_action = target_actions.get(item.target_id)
            if previous_action is not None and previous_action != item.action:
                raise AgentProtocolError(f"one history target cannot receive conflicting actions: {item.target_id}")
            target_actions[item.target_id] = item.action
        elif item.target_id is not None:
            raise AgentProtocolError("new items cannot contain a history target")

        validated.append(item.model_copy(update={"source_msg_ids": source_ids}))

    return validated
