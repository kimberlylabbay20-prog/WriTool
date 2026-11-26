import pytest
from fastapi.testclient import TestClient

from paraphrase_me.api.dependencies import get_paraphrasing_service
from paraphrase_me.application.history_service import HistoryService
from paraphrase_me.application.paraphrasing_service import ParaphrasingService
from paraphrase_me.application.usage import UsageTracker
from paraphrase_me.core.config import get_settings
from paraphrase_me.domain.accounts.models import UserAccount
from paraphrase_me.domain.paraphrasing.models import (
    ProviderRequest,
    ProviderResponse,
    Usage,
)
from paraphrase_me.infrastructure.db.models import HistoryEntry, User, UserSession
from sqlalchemy import select


class EchoProvider:
    name = "test_provider"

    async def generate(self, request: ProviderRequest) -> ProviderResponse:
        text = request.source_text.replace("analyzed", "examined")
        if " in 2024" in text:
            text = text.replace(" in 2024", "")
            text = f"In 2024, {text[:1].lower()}{text[1:]}"
        return ProviderResponse(
            text=text,
            usage=Usage(3, 4, 7),
            model="test-model",
        )


class NoSleep:
    async def __call__(self, seconds: float) -> None:
        return None


@pytest.fixture
def paraphrase_client(app):
    service = ParaphrasingService(EchoProvider(), usage=UsageTracker(), sleep=NoSleep())
    app.dependency_overrides[get_paraphrasing_service] = lambda: service
    with TestClient(app) as test_client:
        yield test_client


def register(client, email: str) -> str:
    response = client.post(
        "/api/v1/auth/register",
        json={"email": email, "password": "StrongPass123"},
    )
    assert response.status_code == 201, response.text
    return response.json()["access_token"]


def auth_header(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def rewrite(client, token: str, text: str, mode: str = "standard") -> None:
    response = client.post(
        "/api/v1/paraphrase",
        json={"text": text, "mode": mode},
        headers=auth_header(token),
    )
    assert response.status_code == 200, response.text


def test_history_saves_search_filters_and_deletes(paraphrase_client):
    token = register(paraphrase_client, "history@example.com")
    rewrite(
        paraphrase_client,
        token,
        "Researchers analyzed 20 samples in 2024.",
        "standard",
    )
    rewrite(
        paraphrase_client,
        token,
        "Researchers analyzed 40 samples in 2024.",
        "academic",
    )

    listed = paraphrase_client.get(
        "/api/v1/history", headers=auth_header(token)
    )
    assert listed.status_code == 200
    payload = listed.json()
    assert payload["total"] == 2
    assert len(payload["items"]) == 2
    assert all("examined" in item["result_text"] for item in payload["items"])
    assert all(item["source"] == "paraphrase" for item in payload["items"])

    query = paraphrase_client.get(
        "/api/v1/history",
        params={"query": "40 samples"},
        headers=auth_header(token),
    )
    assert query.json()["total"] == 1

    wildcard = paraphrase_client.get(
        "/api/v1/history",
        params={"query": "%"},
        headers=auth_header(token),
    )
    assert wildcard.json()["total"] == 0

    mode = paraphrase_client.get(
        "/api/v1/history",
        params={"mode": "academic"},
        headers=auth_header(token),
    )
    assert mode.json()["total"] == 1
    assert mode.json()["items"][0]["mode"] == "academic"

    entry_id = query.json()["items"][0]["id"]
    save = paraphrase_client.patch(
        f"/api/v1/history/{entry_id}",
        json={"is_saved": True},
        headers=auth_header(token),
    )
    assert save.status_code == 200
    assert save.json()["is_saved"] is True

    saved = paraphrase_client.get(
        "/api/v1/history",
        params={"saved": "true"},
        headers=auth_header(token),
    )
    assert saved.json()["total"] == 1
    assert saved.json()["items"][0]["id"] == entry_id

    deleted = paraphrase_client.delete(
        f"/api/v1/history/{entry_id}", headers=auth_header(token)
    )
    assert deleted.status_code == 204
    missing = paraphrase_client.delete(
        f"/api/v1/history/{entry_id}", headers=auth_header(token)
    )
    assert missing.status_code == 404

    cleared = paraphrase_client.delete("/api/v1/history", headers=auth_header(token))
    assert cleared.status_code == 204
    assert (
        paraphrase_client.get(
            "/api/v1/history", headers=auth_header(token)
        ).json()["total"]
        == 0
    )


def test_history_rejects_invalid_filters(paraphrase_client):
    token = register(paraphrase_client, "filters@example.com")
    for params in [
        {"limit": 101},
        {"offset": -1},
        {"mode": "unknown"},
        {"source": "secret"},
        {"query": "x" * 201},
    ]:
        response = paraphrase_client.get(
            "/api/v1/history", params=params, headers=auth_header(token)
        )
        assert response.status_code == 422, params


def test_save_history_preference_controls_recording(paraphrase_client):
    token = register(paraphrase_client, "prefs@example.com")
    updated = paraphrase_client.put(
        "/api/v1/me/preferences",
        json={"save_history": False},
        headers=auth_header(token),
    )
    assert updated.status_code == 200
    assert updated.json()["save_history"] is False

    rewrite(paraphrase_client, token, "Researchers analyzed 20 samples in 2024.")
    assert (
        paraphrase_client.get(
            "/api/v1/history", headers=auth_header(token)
        ).json()["total"]
        == 0
    )

    paraphrase_client.put(
        "/api/v1/me/preferences",
        json={"save_history": True, "keep_documents": False},
        headers=auth_header(token),
    )
    rewrite(paraphrase_client, token, "Researchers analyzed 60 samples in 2024.")
    assert (
        paraphrase_client.get(
            "/api/v1/history", headers=auth_header(token)
        ).json()["total"]
        == 1
    )


def test_keep_documents_preference_controls_document_history(paraphrase_client, db_session):
    token = register(paraphrase_client, "docs@example.com")
    user_row = db_session.scalar(select(User).where(User.email == "docs@example.com"))
    assert user_row is not None
    user = UserAccount(user_row.id, user_row.email, user_row.created_at)
    service = HistoryService(db_session, get_settings())

    service.record(
        user,
        original_text="original",
        result_text="rewritten",
        mode="standard",
        source="document",
    )
    assert (
        paraphrase_client.get(
            "/api/v1/history", headers=auth_header(token)
        ).json()["total"]
        == 1
    )

    paraphrase_client.put(
        "/api/v1/me/preferences",
        json={"keep_documents": False},
        headers=auth_header(token),
    )
    service.record(
        user,
        original_text="another document",
        result_text="another rewrite",
        mode="standard",
        source="document",
    )
    assert (
        paraphrase_client.get(
            "/api/v1/history", headers=auth_header(token)
        ).json()["total"]
        == 1
    )


def test_users_cannot_access_or_modify_another_users_history(paraphrase_client, db_session):
    alice_token = register(paraphrase_client, "alice.iso@example.com")
    bob_token = register(paraphrase_client, "bob.iso@example.com")
    rewrite(paraphrase_client, alice_token, "Researchers analyzed 20 samples in 2024.")

    alice_history = paraphrase_client.get(
        "/api/v1/history", headers=auth_header(alice_token)
    ).json()
    assert alice_history["total"] == 1
    entry_id = alice_history["items"][0]["id"]

    bob_history = paraphrase_client.get(
        "/api/v1/history", headers=auth_header(bob_token)
    )
    assert bob_history.json()["total"] == 0

    assert (
        paraphrase_client.patch(
            f"/api/v1/history/{entry_id}",
            json={"is_saved": True},
            headers=auth_header(bob_token),
        ).status_code
        == 404
    )
    assert (
        paraphrase_client.delete(
            f"/api/v1/history/{entry_id}", headers=auth_header(bob_token)
        ).status_code
        == 404
    )
    assert (
        paraphrase_client.delete(
            "/api/v1/history", headers=auth_header(bob_token)
        ).status_code
        == 204
    )

    remaining = paraphrase_client.get(
        "/api/v1/history", headers=auth_header(alice_token)
    ).json()
    assert remaining["total"] == 1
    assert remaining["items"][0]["id"] == entry_id


def test_account_deletion_removes_all_associated_data(paraphrase_client, db_session):
    token = register(paraphrase_client, "delete@example.com")
    rewrite(paraphrase_client, token, "Researchers analyzed 20 samples in 2024.")

    assert (
        paraphrase_client.delete("/api/v1/me", headers=auth_header(token)).status_code
        == 204
    )
    assert (
        paraphrase_client.get("/api/v1/me", headers=auth_header(token)).status_code
        == 401
    )
    assert db_session.scalar(select(User).where(User.email == "delete@example.com")) is None
    assert db_session.scalar(select(UserSession)) is None
    assert db_session.scalar(select(HistoryEntry)) is None
