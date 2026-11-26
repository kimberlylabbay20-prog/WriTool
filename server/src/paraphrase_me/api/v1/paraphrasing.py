from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from paraphrase_me.api.auth import get_optional_user
from paraphrase_me.api.dependencies import get_paraphrasing_service
from paraphrase_me.application.history_service import HistoryService
from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.domain.paraphrasing.models import (
    ParaphraseMode,
    ParaphraseRequest,
    ParaphraseResponse,
    RewriteStrength,
)
from paraphrase_me.infrastructure.db.session import Session, get_db

router = APIRouter(tags=["paraphrasing"])


class ParaphrasePayload(BaseModel):
    text: str = Field(min_length=1, max_length=8000)
    mode: ParaphraseMode = ParaphraseMode.STANDARD
    strength: RewriteStrength = RewriteStrength.MODERATE


class UsageModel(BaseModel):
    prompt_tokens: int
    completion_tokens: int
    total_tokens: int
    requests: int


class RewriteResponse(BaseModel):
    text: str
    mode: ParaphraseMode
    strength: RewriteStrength
    provider: str
    model: str | None
    usage: UsageModel
    warnings: list[str]


class CapabilitiesResponse(BaseModel):
    modes: list[str]
    strengths: list[str]
    provider: str
    model: str
    max_input_chars: int


@router.get("/paraphrase/capabilities", response_model=CapabilitiesResponse)
def capabilities(settings: Settings = Depends(get_settings)) -> CapabilitiesResponse:
    return CapabilitiesResponse(
        modes=[mode.value for mode in ParaphraseMode],
        strengths=[strength.value for strength in RewriteStrength],
        provider=settings.provider_name,
        model=settings.provider_model,
        max_input_chars=settings.max_input_chars,
    )


@router.post("/paraphrase", response_model=RewriteResponse)
async def paraphrase(
    payload: ParaphrasePayload,
    service: ParaphrasingService = Depends(get_paraphrasing_service),
    user: UserAccount | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> RewriteResponse:
    result = await service.paraphrase(
        ParaphraseRequest(text=payload.text, mode=payload.mode, strength=payload.strength)
    )
    if user is not None:
        HistoryService(db, settings).record(
            user,
            original_text=payload.text,
            result_text=result.text,
            mode=payload.mode.value,
            strength=payload.strength.value,
            source="paraphrase",
        )
    return _to_response(result)


@router.get("/usage")
def usage(
    service: ParaphrasingService = Depends(get_paraphrasing_service),
) -> dict[str, object]:
    return service.usage.snapshot()


def _to_response(result: ParaphraseResponse) -> RewriteResponse:
    return RewriteResponse(
        text=result.text,
        mode=result.mode,
        strength=result.strength,
        provider=result.provider,
        model=result.model,
        usage=UsageModel(
            prompt_tokens=result.usage.prompt_tokens,
            completion_tokens=result.usage.completion_tokens,
            total_tokens=result.usage.total_tokens,
            requests=result.usage.requests,
        ),
        warnings=list(result.warnings),
    )
