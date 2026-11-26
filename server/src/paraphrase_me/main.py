import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from paraphrase_me import __version__
from paraphrase_me.api.confirmation_page import router as confirmation_router
from paraphrase_me.api.v1.router import router as v1_router
from paraphrase_me.core.config import Settings, get_settings
from paraphrase_me.core.errors import (
    AppError,
    RateLimitError,
    app_error_handler,
    document_error_handler,
    paraphrasing_error_handler,
    unhandled_error_handler,
)
from paraphrase_me.core.logging import configure_logging
from paraphrase_me.domain.documents.errors import DocumentError
from paraphrase_me.domain.paraphrasing.errors import ParaphrasingError
from paraphrase_me.infrastructure.security.rate_limit import RateLimiter

settings = get_settings()
configure_logging(settings)
logger = logging.getLogger(__name__)

_PUBLIC_PATHS = ("/paraphrase", "/documents", "/writing-tools")


class PublicRateLimitMiddleware(BaseHTTPMiddleware):
    def __init__(
        self,
        app: FastAPI,
        limiter: RateLimiter,
        settings: Settings,
    ) -> None:
        super().__init__(app)
        self._limiter = limiter
        self._settings = settings

    async def dispatch(self, request: Request, call_next):
        path = request.url.path
        if path.startswith(self._settings.api_prefix) and any(
            path.startswith(f"{self._settings.api_prefix}{prefix}")
            for prefix in _PUBLIC_PATHS
        ):
            client = request.client.host if request.client is not None else "unknown"
            try:
                self._limiter.hit(
                    (f"public:{client}", path),
                    self._settings.public_api_rate_limit_per_minute,
                    60,
                )
            except RateLimitError as exc:
                return JSONResponse(
                    status_code=exc.status_code,
                    content={
                        "error": {
                            "code": type(exc).__name__,
                            "message": exc.message,
                        }
                    },
                )
        return await call_next(request)


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info(
        "application_started",
        extra={"app": settings.app_name, "environment": settings.environment},
    )
    yield
    logger.info("application_stopped")


def create_app() -> FastAPI:
    app = FastAPI(
        title=settings.app_name,
        version=__version__,
        lifespan=lifespan,
    )
    app.add_middleware(
        PublicRateLimitMiddleware,
        limiter=RateLimiter(),
        settings=settings,
    )
    app.add_exception_handler(AppError, app_error_handler)
    app.add_exception_handler(ParaphrasingError, paraphrasing_error_handler)
    app.add_exception_handler(DocumentError, document_error_handler)
    app.add_exception_handler(Exception, unhandled_error_handler)
    app.include_router(confirmation_router)
    app.include_router(v1_router, prefix=settings.api_prefix)
    return app


app = create_app()
