from typing import Protocol

from .models import ProviderRequest, ProviderResponse


class TextProvider(Protocol):
    @property
    def name(self) -> str: ...

    async def generate(self, request: ProviderRequest) -> ProviderResponse: ...
