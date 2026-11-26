from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseRequest,
    ParaphraseResponse,
    ProviderRequest,
    ProviderResponse,
    Usage,
)
from paraphrase_me.domain.paraphrasing.ports import TextProvider

AIProvider = TextProvider

__all__ = [
    "AIProvider",
    "ParaphraseRequest",
    "ParaphraseResponse",
    "ProviderRequest",
    "ProviderResponse",
    "TextProvider",
    "Usage",
]
