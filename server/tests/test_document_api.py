from io import BytesIO

from docx import Document
from fastapi.testclient import TestClient

from paraphrase_me.api.dependencies import get_document_service
from paraphrase_me.application.document_service import DocumentService
from paraphrase_me.main import create_app


def make_docx() -> bytes:
    document = Document()
    document.add_paragraph("Overview", style="Heading 1")
    document.add_paragraph("Students utilize 20 sources in 2024.")
    buffer = BytesIO()
    document.save(buffer)
    return buffer.getvalue()


class NoSleep:
    async def __call__(self, seconds: float) -> None:
        return None


async def rewrite(text: str, context: str, mode, strength) -> str:
    return f"{text} Revised."


def make_client() -> TestClient:
    app = create_app()
    app.dependency_overrides[get_document_service] = lambda: DocumentService(
        rewrite,
        max_bytes=1024 * 1024,
    )
    return TestClient(app)


def test_import_endpoint_returns_structured_blocks() -> None:
    client = make_client()

    response = client.post(
        "/api/v1/documents/import",
        files={
            "file": (
                "notes.docx",
                make_docx(),
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            )
        },
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["filename"] == "notes.docx"
    assert payload["format"] == "docx"
    assert payload["blocks"][0]["kind"] == "heading"
    assert payload["blocks"][1]["text"].startswith("Students")


def test_process_endpoint_accepts_mode_and_strength() -> None:
    client = make_client()

    response = client.post(
        "/api/v1/documents/process",
        files={"file": ("notes.docx", make_docx(), "application/octet-stream")},
        data={"mode": "academic", "strength": "light"},
    )

    assert response.status_code == 200
    payload = response.json()
    assert payload["blocks"][1]["text"].endswith("Revised.")
    assert payload["failed_chunks"] == []


def test_export_endpoint_returns_document_bytes() -> None:
    client = make_client()

    response = client.post(
        "/api/v1/documents/export",
        json={
            "filename": "report",
            "format": "txt",
            "blocks": [
                {"text": "Summary", "kind": "heading", "style": "Heading 1"},
                {"text": "A — ✓ result."},
            ],
        },
    )

    assert response.status_code == 200
    assert response.headers["content-disposition"] == (
        'attachment; filename="report_rewritten.txt"'
    )
    assert response.text.startswith("# Summary")


def test_formats_endpoint_marks_pdf_as_planned() -> None:
    client = make_client()

    response = client.get("/api/v1/documents/formats")

    assert response.status_code == 200
    statuses = {item["name"]: item["status"] for item in response.json()}
    assert statuses["txt"] == "supported"
    assert statuses["docx"] == "supported"
    assert statuses["pdf"] == "planned"


def test_invalid_upload_returns_clear_error() -> None:
    client = make_client()

    response = client.post(
        "/api/v1/documents/import",
        files={"file": ("paper.pdf", b"%PDF-1.7 fake", "application/pdf")},
    )

    assert response.status_code == 415
    assert response.json()["error"]["code"] == "UNSUPPORTED_FORMAT"
    assert "planned" in response.json()["error"]["message"].lower()
