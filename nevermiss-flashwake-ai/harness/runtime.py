from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any, Generic, TypeVar

TInput = TypeVar("TInput")
TOutput = TypeVar("TOutput")


@dataclass
class RuntimeResult:
    """A controlled workflow execution result with observability trace."""

    output: Any
    trace: dict[str, Any] = field(default_factory=dict)
    model: str | None = None


class Runtime(ABC, Generic[TInput, TOutput]):
    """Minimal controllable AI workflow contract used by the harness.

    Implementations must stay side-effect free unless explicitly allowed
    by the owning runtime boundary. Java remains the only side-effect executor.
    """

    name: str = "runtime"

    @abstractmethod
    def validate_input(self, request: TInput) -> None:
        """Validate budgets and protocol constraints before inference."""

    @abstractmethod
    def execute(self, request: TInput) -> RuntimeResult:
        """Run the full workflow and return a structured result."""
