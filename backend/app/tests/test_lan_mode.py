"""LAN mode: the backend serves the Flutter web build on the same origin as the API."""
from fastapi.testclient import TestClient

from app.config.settings import get_settings


def test_web_build_is_served_next_to_the_api(tmp_path, monkeypatch):
    (tmp_path / "index.html").write_text("<html>HishabAI</html>")
    monkeypatch.setenv("WEB_DIR", str(tmp_path))
    get_settings.cache_clear()
    try:
        from app.main import create_app
        with TestClient(create_app()) as client:
            assert "HishabAI" in client.get("/").text
            assert client.get("/health").json() == {"status": "ok"}
            assert client.get("/api/v1/shop").status_code == 401  # API still wins and still needs auth
            assert client.get("/docs").status_code == 404  # no API explorer for LAN devices
    finally:
        get_settings.cache_clear()
