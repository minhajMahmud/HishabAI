"""Isolated test environment: in-memory SQLite (StaticPool), temp upload dir, fixed test secret.
Production targets PostgreSQL; Postgres-only behaviour (row locks, partial indexes) is not exercised here."""
import os
import uuid

os.environ["JWT_SECRET"] = "test-secret-" + "x" * 40
os.environ["APP_ENV"] = "test"
os.environ["DATABASE_URL"] = "sqlite://"
# No live models in tests: results would depend on what Ollama happens to answer. Tests that need an LLM/vision
# answer patch chat_json / transcribe_image (RUN_MODEL_TESTS=1 runs the real-model test).
os.environ["OLLAMA_ENABLED"] = "false"
os.environ["OCR_VISION_ENABLED"] = "false"

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

import app.models  # noqa: F401  (register tables)
from app.config.settings import get_settings
from app.core.rate_limit import login_limiter, reset_limiter
from app.database.session import Base, get_db


def fake_ocr(lines: list[str], confidence: float, boxes: list | None = None):
    """Stand-in for ai_services.ocr.image.ocr_image with the same result shape."""
    return lambda *_a, **_k: {"lines": lines, "confidence": confidence,
                              "boxes": boxes or [{"box": [10, 20 * i, 300, 18], "confidence": confidence}
                                                 for i in range(len(lines))],
                              "width": 1000, "height": 1400,
                              "preprocessing": {"rotation": 0, "variant": "original", "quality": {"issues": []}}}


@pytest.fixture
def engine():
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)

    @event.listens_for(engine, "connect")
    def _fk(dbapi_connection, _):
        dbapi_connection.execute("PRAGMA foreign_keys=ON")

    Base.metadata.create_all(engine)
    yield engine
    engine.dispose()


@pytest.fixture
def client(engine, tmp_path, monkeypatch):
    monkeypatch.setenv("UPLOAD_DIR", str(tmp_path / "uploads"))
    get_settings.cache_clear()
    login_limiter.reset()
    reset_limiter.reset()
    from app.main import create_app

    app = create_app()
    factory = sessionmaker(engine, expire_on_commit=False)

    def _db():
        with factory() as session:
            yield session

    app.dependency_overrides[get_db] = _db
    with TestClient(app) as test_client:
        yield test_client
    get_settings.cache_clear()


@pytest.fixture
def session_factory(engine):
    return sessionmaker(engine, expire_on_commit=False)


API = "/api/v1"
PASSWORD = "Rahim@123"


def register(client, mobile="01712345678", email=None) -> dict:
    response = client.post(f"{API}/auth/register", json={"full_name": "Rahim", "mobile": mobile, "email": email,
                                                         "password": PASSWORD})
    assert response.status_code == 201, response.text
    return response.json()


def auth(tokens: dict) -> dict:
    return {"Authorization": f"Bearer {tokens['access_token']}"}


SHOP = {"shop_name": "Rahim Store", "owner_name": "Rahim", "mobile": "01712345678", "address": "Noakhali",
        "business_type": "grocery", "opening_cash_paisa": 100000}


@pytest.fixture
def merchant(client) -> dict:
    """A registered merchant with a shop; returns auth headers."""
    headers = auth(register(client))
    assert client.post(f"{API}/shop", json=SHOP, headers=headers).status_code == 201
    return headers


def uid() -> str:
    return str(uuid.uuid4())
