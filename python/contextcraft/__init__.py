"""Native repository analysis and protected, token-budgeted context generation."""

from importlib.metadata import version

from .config import Config, Encoding, Level, OutputFormat, SecretMode, SecretPolicy
from .engine import Analysis, Engine
from .errors import ClosedHandleError, ContextCraftError, SecretsDetectedError
from .models import AnalysisMetadata, Artifact, Edge, File, Finding, Input, Resolution
from .tokenizer import TokenCounter

__version__ = version("contextcraft-ai")

__all__ = [
    "Analysis",
    "AnalysisMetadata",
    "Artifact",
    "ClosedHandleError",
    "Config",
    "ContextCraftError",
    "Edge",
    "Encoding",
    "Engine",
    "File",
    "Finding",
    "Input",
    "Level",
    "OutputFormat",
    "Resolution",
    "SecretMode",
    "SecretPolicy",
    "SecretsDetectedError",
    "TokenCounter",
    "__version__",
]
