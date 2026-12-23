class HarnessError(Exception):
    """Base error for AI service harness failures."""


class HarnessProtocolError(HarnessError):
    """Raised when model output violates the harness protocol."""
