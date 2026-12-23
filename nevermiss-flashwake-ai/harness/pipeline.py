from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable, TypeVar

from harness.runtime import Runtime, RuntimeResult

TInput = TypeVar("TInput")
TOutput = TypeVar("TOutput")


@dataclass
class PipelineStep:
    name: str
    fn: Callable[[Any], Any]


class Pipeline:
    """A small composable execution pipeline used by harness runtimes.

    Each runtime can register steps; the pipeline keeps execution ordered and
    captures a lightweight trace for observability.
    """

    def __init__(self, name: str) -> None:
        self.name = name
        self._steps: list[PipelineStep] = []
        self._trace: dict[str, Any] = {"pipeline": name}

    def add(self, name: str, fn: Callable[[Any], Any]) -> "Pipeline":
        self._steps.append(PipelineStep(name=name, fn=fn))
        return self

    def run(self, initial: Any) -> RuntimeResult:
        current = initial
        for step in self._steps:
            current = step.fn(current)
            self._trace[step.name] = True
        return RuntimeResult(output=current, trace=dict(self._trace))
