class ParaphrasingError(Exception):
    code = "PARAPHRASE_FAILED"
    status_code = 502

    def __init__(self, message: str) -> None:
        super().__init__(message)
        self.message = message


class InputValidationError(ParaphrasingError):
    code = "INVALID_INPUT"
    status_code = 422


class OutputValidationError(ParaphrasingError):
    code = "OUTPUT_REJECTED"
    status_code = 502


class ProviderTimeoutError(ParaphrasingError):
    code = "PROVIDER_TIMEOUT"
    status_code = 504


class ProviderRateLimitError(ParaphrasingError):
    code = "RATE_LIMITED"
    status_code = 429


class ProviderUnavailableError(ParaphrasingError):
    code = "PROVIDER_UNAVAILABLE"
    status_code = 503


class ProviderResponseError(ParaphrasingError):
    code = "PROVIDER_RESPONSE_INVALID"
    status_code = 502


class ProviderAuthError(ParaphrasingError):
    code = "PROVIDER_CREDENTIALS"
    status_code = 502


class ProviderConfigurationError(ParaphrasingError):
    code = "PROVIDER_CONFIGURATION"
    status_code = 503
