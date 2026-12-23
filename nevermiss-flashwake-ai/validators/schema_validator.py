from __future__ import annotations

from typing import Any, Iterable

from pydantic import ValidationError

from schemas import AiBatchRequestDTO, ExtractedTaskItem
from validators.errors import AgentProtocolError


def validate_action_plan(
    raw_items: Iterable[dict[str, Any]],
    request: AiBatchRequestDTO,
    *,
    max_items: int = 50,
) -> list[ExtractedTaskItem]:
    """Validate item fields and cross-reference IDs against this request only."""
    raw_items = list(raw_items)
    if len(raw_items) > max_items:
        raise AgentProtocolError("model returned too many items")

    current_message_ids = {
        str(message.msgId).strip()
        for message in request.messages
        if message.msgId is not None and str(message.msgId).strip()
    }
    history_ids = {task.id for task in request.extractedItems}
    validated: list[ExtractedTaskItem] = []
    target_actions: dict[int, int] = {}

    for raw_item in raw_items:
        try:
            item = ExtractedTaskItem.model_validate(raw_item)
        except ValidationError as exc:
            raise AgentProtocolError("model result violates the output schema") from exc

        source_ids = [str(source_id).strip() for source_id in item.source_msg_ids]
        if len(source_ids) != len(set(source_ids)):
            raise AgentProtocolError("source message IDs must be unique")
        if not current_message_ids.issuperset(source_ids):
            raise AgentProtocolError("model referenced a message outside this batch")

        if item.action in (1, 2):
            if item.target_id not in history_ids:
                raise AgentProtocolError("model referenced an invalid history target")
            previous_action = target_actions.get(item.target_id)
            if previous_action is not None and previous_action != item.action:
                raise AgentProtocolError("one history target cannot receive conflicting actions")
            target_actions[item.target_id] = item.action
        elif item.target_id is not None:
            raise AgentProtocolError("new items cannot contain a history target")

        validated.append(item.model_copy(update={"source_msg_ids": source_ids}))

    return validated
