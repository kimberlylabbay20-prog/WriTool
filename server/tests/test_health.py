from fastapi.testclient import TestClient

from paraphrase_me import __version__
from paraphrase_me.core.config import get_settings
from paraphrase_me.main import create_app


def test_health_endpoint_reports_application_identity() -> None:
    client = TestClient(create_app())

    response = client.get("/api/v1/health")

    assert response.status_code == 200
    payload = response.json()
    assert payload["status"] == "ok"
    assert payload["app"] == get_settings().app_name
    assert payload["version"] == __version__
