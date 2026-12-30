"""Model registry: pinned versions are verified, present models are never fetched again, AI uploads are limited."""
import pytest

from ai_services import models
from app.core.errors import AppError
from app.core.rate_limit import RateLimiter

TEXT = next(m for m in models.MODELS if m["id"] == "llm-text")


def _tags(monkeypatch, digest):
    calls = []

    def fake(path, body=None, timeout=5):
        calls.append(path)
        return {"models": [{"name": "qwen2.5:1.5b", "digest": digest}]} if path == "/api/tags" else {}
    monkeypatch.setattr(models, "_ollama", fake)
    monkeypatch.delenv("OLLAMA_MODEL", raising=False)
    return calls


def test_pinned_model_is_ready_and_not_pulled_again(monkeypatch):
    calls = _tags(monkeypatch, TEXT["digest"] + "ffff")
    assert models.status(TEXT)["status"] == "ready"
    assert models.pull(TEXT)["status"] == "ready"
    assert "/api/pull" not in calls


def test_replaced_model_is_reported_not_trusted(monkeypatch):
    _tags(monkeypatch, "0123456789ab")
    assert models.status(TEXT)["status"] == "changed"


def test_missing_model_is_pulled_and_smoke_never_loads_a_missing_one(monkeypatch):
    calls = _tags(monkeypatch, "x")
    monkeypatch.setenv("OLLAMA_MODEL", "other:7b")
    assert models.status(TEXT)["status"] == "missing"
    assert models.smoke(TEXT)["ok"] is False and "/api/chat" not in calls
    models.pull(TEXT)
    assert "/api/pull" in calls


def test_ai_limiter_stops_one_shop_not_another():
    limiter = RateLimiter(limit=2, window_seconds=600)
    limiter.check("ai:a")
    limiter.check("ai:a")
    with pytest.raises(AppError):
        limiter.check("ai:a")
    limiter.check("ai:b")
