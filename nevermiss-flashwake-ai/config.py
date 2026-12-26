"""Central configuration loader for nevermiss-flashwake-ai.

Single source of runtime configuration for providers, batch orchestration,
authentication, and assistant read-only tool clients.
"""
from __future__ import annotations

import os
from dataclasses import dataclass

from env_loader import load_local_env

load_local_env()

DEFAULT_MODEL_NAME = "deepseek-chat"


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


def get_env_bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None or not raw.strip():
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


@dataclass(frozen=True)
class AIProviderConfig:
    api_key: str
    base_url: str
    default_model: str
    extraction_model: str
    summary_model: str
    assistant_model: str
    timeout_seconds: float
    provider_max_retries: int
    extraction_max_tokens: int
    summary_max_tokens: int
    assistant_max_tokens: int
    max_concurrency: int
    assistant_max_concurrency: int
    assistant_max_duration_seconds: float
    assistant_max_history_chars: int
    max_messages: int
    max_history_tasks: int
    max_input_chars: int
    max_output_items: int
    max_turns: int
    daily_summary_max_items: int
    daily_summary_max_input_chars: int
    daily_summary_max_output_chars: int
    enable_docs: bool

    @staticmethod
    def from_env() -> "AIProviderConfig":
        default_model = get_env_str("DEEPSEEK_CHAT_MODEL", DEFAULT_MODEL_NAME).strip() or DEFAULT_MODEL_NAME
        extraction_model = get_env_str("DEEPSEEK_EXTRACTION_MODEL", "").strip() or default_model
        summary_model = get_env_str("DEEPSEEK_SUMMARY_MODEL", "").strip() or default_model
        assistant_model = get_env_str("DEEPSEEK_ASSISTANT_MODEL", "").strip() or default_model

        return AIProviderConfig(
            api_key=get_env_str("DEEPSEEK_API_KEY", "").strip(),
            base_url=get_env_str("DEEPSEEK_BASE_URL", "https://api.deepseek.com").strip() or "https://api.deepseek.com",
            default_model=default_model,
            extraction_model=extraction_model,
            summary_model=summary_model,
            assistant_model=assistant_model,
            timeout_seconds=max(1.0, get_env_float("DEEPSEEK_TIMEOUT_SECONDS", 60.0)),
            provider_max_retries=max(0, get_env_int("DEEPSEEK_MAX_RETRIES", 2)),
            extraction_max_tokens=max(256, get_env_int("AI_EXTRACTION_MAX_TOKENS", 4096)),
            summary_max_tokens=max(128, get_env_int("AI_SUMMARY_MAX_TOKENS", 512)),
            assistant_max_tokens=max(256, get_env_int("AI_ASSISTANT_MAX_TOKENS", 4096)),
            max_concurrency=max(1, get_env_int("AI_AGENT_MAX_CONCURRENCY", 4)),
            assistant_max_concurrency=max(1, get_env_int("AI_ASSISTANT_MAX_CONCURRENCY", 8)),
            assistant_max_duration_seconds=max(10.0, get_env_float("AI_ASSISTANT_MAX_DURATION_SECONDS", 120.0)),
            assistant_max_history_chars=max(4000, get_env_int("AI_ASSISTANT_MAX_HISTORY_CHARS", 30_000)),
            max_messages=max(1, get_env_int("AI_AGENT_MAX_MESSAGES", 200)),
            max_history_tasks=max(1, get_env_int("AI_AGENT_MAX_HISTORY_TASKS", 30)),
            max_input_chars=max(1000, get_env_int("AI_AGENT_MAX_INPUT_CHARS", 120_000)),
            max_output_items=max(1, get_env_int("AI_AGENT_MAX_OUTPUT_ITEMS", 50)),
            max_turns=max(1, get_env_int("AI_AGENT_MAX_TURNS", 2)),
            daily_summary_max_items=max(1, get_env_int("AI_DAILY_SUMMARY_MAX_ITEMS", 50)),
            daily_summary_max_input_chars=max(1000, get_env_int("AI_DAILY_SUMMARY_MAX_INPUT_CHARS", 30_000)),
            daily_summary_max_output_chars=max(80, get_env_int("AI_DAILY_SUMMARY_MAX_OUTPUT_CHARS", 240)),
            enable_docs=get_env_bool("AI_ENABLE_DOCS", False),
        )
