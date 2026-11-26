from paraphrase_me.domain.paraphrasing.errors import InputValidationError
from paraphrase_me.domain.paraphrasing.models import ParaphraseRequest

MAX_WORDS = 1200


def validate_input(request: ParaphraseRequest, max_chars: int = 8000) -> None:
    text = request.text.strip()

    if not text:
        raise InputValidationError("Enter some text before requesting a rewrite.")
    if len(text) > max_chars:
        raise InputValidationError(f"Text must be {max_chars} characters or fewer.")
    if len(text.split()) > MAX_WORDS:
        raise InputValidationError(f"Text must be {MAX_WORDS} words or fewer.")
    if any(ord(char) < 32 and char not in "\n\r\t" for char in text):
        raise InputValidationError("Text contains unsupported control characters.")
