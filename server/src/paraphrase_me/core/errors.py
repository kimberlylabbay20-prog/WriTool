import logging

from fastapi import Request
from fastapi.responses import JSONResponse

from paraphrase_me.domain.documents.errors import DocumentError
from paraphrase_me.domain.paraphrasing.errors import ParaphrasingError

logger = logging.getLogger(__name__)


class AppError(Exception):
    status_code = 500

    def __init__(self, message: str) -> None:
        super().__init__(message)
        self.message = message


class NotFoundError(AppError):
    status_code = 404


class ConflictError(AppError):
    status_code = 409


class AuthenticationError(AppError):
    status_code = 401


class ExternalServiceError(AppError):
    status_code = 502


class RateLimitError(AppError):
    status_code = 429


async def app_error_handler(request: Request, exc: AppError) -> JSONResponse:
    logger.warning(
        "application_error",
        extra={"path": request.url.path, "error": type(exc).__name__},
    )
    headers = (
        {"WWW-Authenticate": "Bearer"}
        if isinstance(exc, AuthenticationError)
        else None
    )
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "error": {"code": type(exc).__name__, "message": exc.message},
        },
        headers=headers,
    )


async def paraphrasing_error_handler(request: Request, exc: ParaphrasingError) -> JSONResponse:
    logger.warning(
        "paraphrasing_error",
        extra={"path": request.url.path, "code": exc.code},
    )
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": {"code": exc.code, "message": exc.message}},
    )


async def document_error_handler(request: Request, exc: DocumentError) -> JSONResponse:
    logger.warning(
        "document_error",
        extra={"path": request.url.path, "code": exc.code},
    )
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": {"code": exc.code, "message": exc.message}},
    )


async def unhandled_error_handler(request: Request, exc: Exception) -> JSONResponse:
    logger.exception(
        "unhandled_error",
        extra={"path": request.url.path},
        exc_info=exc,
    )
    return JSONResponse(
        status_code=500,
        content={
            "error": {
                "code": "InternalServerError",
                "message": "An unexpected error occurred.",
            },
        },
    )
