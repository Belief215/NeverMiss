from __future__ import annotations

from pathlib import Path


def load_prompt(relative_path: str) -> str:
    """Load a prompt template from the nevermiss-flashwake-ai package root.

    Args:
        relative_path: path relative to the package root, e.g. "prompts/task_extractor.txt".
    """
    root = Path(__file__).resolve().parent.parent
    prompt_path = root / relative_path
    try:
        return prompt_path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except OSError:
        return ""
