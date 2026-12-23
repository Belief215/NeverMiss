"""Backward-compatibility shim.

New code should import from `validators.*` and `harness.workflow` instead.
This module only re-exports symbols to avoid breaking existing imports/tests.
"""
from __future__ import annotations

from dataclasses import dataclass

from harness.workflow import AgentLimits, AgentRun, GroupAnalysisWorkflow
from validators.errors import AgentProtocolError
from validators.json_parser import parse_json_array
from validators.schema_validator import validate_action_plan

__all__ = [
    "AgentLimits",
    "AgentProtocolError",
    "AgentRun",
    "GroupAnalysisWorkflow",
    "parse_json_array",
    "validate_action_plan",
]
