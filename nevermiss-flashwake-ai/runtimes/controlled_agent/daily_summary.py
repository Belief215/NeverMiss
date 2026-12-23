from __future__ import annotations

import time
from typing import Any, Callable

from harness.runtime import Runtime, RuntimeResult
from schemas import DailySummaryRequestDTO, DailySummaryResponseDTO


class DailySummaryRuntime(Runtime[DailySummaryRequestDTO, DailySummaryResponseDTO]):
    """Controlled agent runtime for daily summary generation."""

    name = "controlled_agent.daily_summary"

    def __init__(self, executor: Callable[[DailySummaryRequestDTO], Any] | None = None) -> None:
        self._executor = executor

    def set_executor(self, executor: Callable[[DailySummaryRequestDTO], Any]) -> None:
        self._executor = executor

    def validate_input(self, request: DailySummaryRequestDTO) -> None:
        # No hard budget needed for daily summary; empty input handled by runtime.
        return None

    def execute(self, request: DailySummaryRequestDTO) -> RuntimeResult:
        self.validate_input(request)
        if self._executor is None:
            from llm_service import process_daily_summary
            self._executor = process_daily_summary
        started = time.perf_counter()
        output = self._executor(request)
        elapsed_ms = round((time.perf_counter() - started) * 1000, 3)
        summary_text = str(getattr(output, "summaryText", ""))
        return RuntimeResult(
            output=output,
            trace={
                "runtime": self.name,
                "input_items": len(request.items),
                "summary_chars": len(summary_text),
                "elapsed_ms": elapsed_ms,
            },
        )
