import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from paraphrase_me.api.dependencies import get_email_sender, get_rate_limiter
from paraphrase_me.infrastructure.db import models as db_models
from paraphrase_me.infrastructure.db.session import get_db
from paraphrase_me.infrastructure.email.sender import EmailSender, OutboundEmail
from paraphrase_me.infrastructure.security.rate_limit import RateLimiter
from paraphrase_me.main import create_app


class CapturingEmailSender(EmailSender):
    def __init__(self) -> None:
        self.messages: list[OutboundEmail] = []

    def send(self, message: OutboundEmail) -> None:
        self.messages.append(message)


@pytest.fixture
def email_sender():
    return CapturingEmailSender()


@pytest.fixture
def db_session():
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )

    @event.listens_for(engine, "connect")
    def _enable_foreign_keys(dbapi_connection, connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    db_models.Base.metadata.create_all(engine)
    session = sessionmaker(bind=engine, expire_on_commit=False)()
    try:
        yield session
    finally:
        session.close()
        db_models.Base.metadata.drop_all(engine)
        engine.dispose()


@pytest.fixture
def rate_limiter():
    return RateLimiter()


@pytest.fixture
def app(db_session, email_sender, rate_limiter):
    application = create_app()
    application.dependency_overrides[get_db] = lambda: db_session
    application.dependency_overrides[get_email_sender] = lambda: email_sender
    application.dependency_overrides[get_rate_limiter] = lambda: rate_limiter
    return application


@pytest.fixture
def client(app):
    with TestClient(app) as test_client:
        yield test_client
