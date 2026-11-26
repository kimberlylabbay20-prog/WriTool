from fastapi import APIRouter

from .account import router as account_router
from .auth import router as auth_router
from .documents import router as documents_router
from .health import router as health_router
from .history import router as history_router
from .paraphrasing import router as paraphrasing_router
from .writing_tools import router as writing_tools_router

router = APIRouter()
router.include_router(health_router)
router.include_router(auth_router)
router.include_router(account_router)
router.include_router(history_router)
router.include_router(paraphrasing_router)
router.include_router(documents_router)
router.include_router(writing_tools_router)
