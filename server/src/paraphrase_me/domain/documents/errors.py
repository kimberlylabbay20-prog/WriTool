class DocumentError(Exception):
    code = "DOCUMENT_ERROR"
    status_code = 400

    def __init__(self, message: str) -> None:
        super().__init__(message)
        self.message = message


class UnsupportedFormatError(DocumentError):
    code = "UNSUPPORTED_FORMAT"
    status_code = 415


class InvalidDocumentError(DocumentError):
    code = "INVALID_DOCUMENT"
    status_code = 422


class EmptyDocumentError(DocumentError):
    code = "EMPTY_DOCUMENT"
    status_code = 422


class FileTooLargeError(DocumentError):
    code = "FILE_TOO_LARGE"
    status_code = 413


class ExportError(DocumentError):
    code = "EXPORT_FAILED"
    status_code = 500
