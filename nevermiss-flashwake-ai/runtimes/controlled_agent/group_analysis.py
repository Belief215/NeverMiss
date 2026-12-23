from __future__ import annotations

import time
from typing import Any, Callable

from harness.runtime import Runtime, RuntimeResult
from schemas import AiBatchRequestDTO, ExtractedTaskItem


class GroupAnalysisRuntime(Runtime[AiBatchRequestDTO, list[ExtractedTaskItem]]):
    """Controlled agent runtime for group message action-plan extraction.

    This is the first Harness adapter around the existing bounded workflow.
    It intentionally exposes no tools and keeps the Tool-less proposal contract.
    """

    name = "controlled_agent.group_analysis"

    def __init__(self, executor: Callable[[AiBatchRequestDTO], Any] | None = None) -> None:
        self._executor = executor

    def set_executor(self, executor: Callable[[AiBatchRequestDTO], Any]) -> None:
        self._executor = executor

    def validate_input(self, request: AiBatchRequestDTO) -> None:
        if request.groupId <= 0:
            raise ValueError("group ID must be positive")

    def execute(self, request: AiBatchRequestDTO) -> RuntimeResult:
        self.validate_input(request)
        if self._executor is None:
            from llm_service import process_group_messages
            self._executor = process_group_messages
        started = time.perf_counter()
        output = self._executor(request)
        elapsed_ms = round((time.perf_counter() - started) * 1000, 3)
        return RuntimeResult(
            output=output,
            trace={
                "runtime": self.name,
                "input_messages": len(request.messages),
                "history_tasks": len(request.extractedItems),
                "output_items": len(output) if isinstance(output, list) else None,
                "elapsed_ms": elapsed_ms,
            },
        )
