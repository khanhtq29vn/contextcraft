"""Native runtime errors. Invalid arguments, I/O and allocation use Python builtins."""


class ContextCraftError(RuntimeError):
    """The native pipeline could not finish."""


class SecretsDetectedError(ContextCraftError):
    """Secret protection blocked generation."""


class ClosedHandleError(ContextCraftError):
    """An engine, analysis or tokenizer has already been closed."""
