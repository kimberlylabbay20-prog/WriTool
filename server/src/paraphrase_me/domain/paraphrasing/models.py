from collections.abc import Mapping
from dataclasses import dataclass, field, replace
from enum import Enum


class ParaphraseMode(str, Enum):
    STANDARD = "standard"
    ACADEMIC = "academic"
    SIMPLE = "simple"
    FORMAL = "formal"
    FLUENT = "fluent"
    SHORTER = "shorter"
    EXPANDED = "expanded"
    CREATIVE = "creative"


class RewriteStrength(str, Enum):
    LIGHT = "light"
    MODERATE = "moderate"
    EXTENSIVE = "extensive"


@dataclass(frozen=True)
class Usage:
    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0
    requests: int = 1


@dataclass(frozen=True)
class ProviderRequest:
    system_prompt: str
    user_prompt: str
    source_text: str
    mode: ParaphraseMode
    strength: RewriteStrength
    max_output_tokens: int
    temperature: float
    retry_hint: str | None = None
    task: str = "paraphrase"
    metadata: Mapping[str, str] = field(default_factory=dict)

    def with_hint(self, hint: str) -> "ProviderRequest":
        return replace(self, retry_hint=hint)


@dataclass(frozen=True)
class ProviderResponse:
    text: str
    usage: Usage
    model: str | None = None
    request_id: str | None = None


@dataclass(frozen=True)
class ParaphraseRequest:
    text: str
    mode: ParaphraseMode = ParaphraseMode.STANDARD
    strength: RewriteStrength = RewriteStrength.MODERATE
    metadata: Mapping[str, str] = field(default_factory=dict)


@dataclass(frozen=True)
class ParaphraseResponse:
    text: str
    mode: ParaphraseMode
    strength: RewriteStrength
    provider: str
    model: str | None
    usage: Usage
    warnings: tuple[str, ...] = ()
