from paraphrase_me.domain.paraphrasing.errors import InputValidationError, ParaphrasingError


class ToolInputError(InputValidationError):
    code = "INVALID_TOOL_INPUT"


class ToolOutputError(ParaphrasingError):
    code = "TOOL_OUTPUT_REJECTED"
    status_code = 502
