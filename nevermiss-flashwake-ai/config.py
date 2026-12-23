"""Central configuration loader for nevermiss-flashwake-ai.

This module is the future single source of runtime configuration.
Existing modules may continue reading env vars directly, but new code
should prefer these helpers for consistency and testability.
"""
from __future__ import annotations

import os
from dataclasses import dataclass


def get_env_int(name: str, default: int) -> int:
    try:
        return int(os.getenv(name, str(default)))
    except ValueError:
        return default


def get_env_float(name: str, default: float) -> float:
    try:
        return float(os.getenv(name, str(default)))
    except ValueError:
        return default


def get_env_str(name: str, default: str = "") -> str:
    return os.getenv(name, default)


@dataclass(frozen=True)
class AIProviderConfig:
    api_key: str
    base_url: str
    default_model: str
    timeout_seconds: float
    max_concurrency: int
    max_messages: int
    max_history_tasks: int
    max_input_chars: int
    max_output_items: int
    max_turns: int

    @staticmethod
    def from_env() -> "AIProviderConfig":
        return AIProviderConfig(
            api_key=get_env_str("DEEPSEEK_API_KEY", ""),
            base_url=get_env_str("DEEPSEEK_BASE_URL", "https://api.deepseek.com"),
            default_model=get_env_str("DEEPSEEK_CHAT_MODEL", "deepseek-v4-flash"),
            timeout_seconds=get_env_float("DEEPSEEK_TIMEOUT_SECONDS", 60.0),
            max_concurrency=get_env_int("AI_AGENT_MAX_CONCURRENCY", 4),
            max_messages=get_env_int("AI_AGENT_MAX_MESSAGES", 200),
            max_history_tasks=get_env_int("AI_AGENT_MAX_HISTORY_TASKS", 30),
            max_input_chars=get_env_int("AI_AGENT_MAX_INPUT_CHARS", 120_000),
            max_output_items=get_env_int("AI_AGENT_MAX_OUTPUT_ITEMS", 50),
            max_turns=get_env_int("AI_AGENT_MAX_TURNS", 1),
        )
