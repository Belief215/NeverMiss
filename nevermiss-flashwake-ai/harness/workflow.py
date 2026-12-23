from __future__ import annotations

import logging
from dataclasses import dataclass
from typing import Any, Callable

from schemas import AiBatchRequestDTO, ExtractedTaskItem
from validators.errors import AgentProtocolError
from validators.json_parser import parse_json_array
from validators.schema_validator import validate_action_plan

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class AgentLimits:
    max_messages: int = 200
    max_history_tasks: int = 30
    max_input_chars: int = 120_000
    max_items: int = 50
    max_turns: int = 1


class AgentRun:
    """Short-lived state for one request; it is intentionally not persisted."""

    STATES = (
        "INPUT_VALIDATED",
        "CONTEXT_RENDERED",
        "INFER",
        "OUTPUT_PARSED",
        "OUTPUT_VALIDATED",
        "RESPONSE_READY",
    )

    def __init__(self) -> None:
        self.state = "INPUT_VALIDATED"

    def transition(self, state: str) -> None:
        if state not in self.STATES:
            raise AgentProtocolError("invalid agent state")
        self.state = state


class GroupAnalysisWorkflow:
    """A bounded, tool-less agent workflow around the configured model provider."""

    def __init__(self, infer: Callable[[str, str], str], *, limits: AgentLimits | None = None) -> None:
        self._infer = infer
        self._limits = limits or AgentLimits()
        self.run = AgentRun()
        # The first runtime deliberately exposes no side-effecting model tools.
        self.available_tools: tuple[str, ...] = ()

    def execute(self, request: AiBatchRequestDTO, system_prompt: str, user_prompt: str) -> list[ExtractedTaskItem]:
        self._validate_input(request)
        self.run.transition("CONTEXT_RENDERED")

        raw_output: str | None = None
        for _ in range(self._limits.max_turns):
            self.run.transition("INFER")
            raw_output = self._infer(system_prompt, user_prompt)
            break
        if raw_output is None:
            raise AgentProtocolError("agent exhausted its inference budget")

        self.run.transition("OUTPUT_PARSED")
        raw_items = parse_json_array(raw_output)
        self.run.transition("OUTPUT_VALIDATED")
        items = validate_action_plan(raw_items, request, max_items=self._limits.max_items)
        self.run.transition("RESPONSE_READY")
        logger.info(
            "agent run completed state=%s messages=%d history=%d outputs=%d tools=%d",
            self.run.state,
            len(request.messages),
            len(request.extractedItems),
            len(items),
            len(self.available_tools),
        )
        return items

    def _validate_input(self, request: AiBatchRequestDTO) -> None:
        if request.groupId <= 0:
            raise AgentProtocolError("group ID must be positive")
        if len(request.messages) > self._limits.max_messages:
            raise AgentProtocolError("message batch exceeds the configured limit")
        if len(request.extractedItems) > self._limits.max_history_tasks:
            raise AgentProtocolError("history task list exceeds the configured limit")
        rendered_size = sum(
            len(message.content or "") + len(message.fileName or "")
            for message in request.messages
        )
        if rendered_size > self._limits.max_input_chars:
            raise AgentProtocolError("message batch exceeds the configured input limit")
