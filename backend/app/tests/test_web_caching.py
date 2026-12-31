from fastapi.testclient import TestClient

from app.config.settings import get_settings


def test_web_files_are_compressed_and_revalidated_but_api_is_never_stored(tmp_path, monkeypatch):
    (tmp_path / "index.html").write_text("<html></html>")
    (tmp_path / "main.dart.js").write_text("var a = 1;\n" * 5000)
    monkeypatch.setenv("WEB_DIR", str(tmp_path))
    get_settings.cache_clear()
    from app.main import create_app
    try:
        client = TestClient(create_app())
        js = client.get("/main.dart.js", headers={"Accept-Encoding": "gzip"})
        assert js.headers["content-encoding"] == "gzip"
        assert js.headers["cache-control"] == "no-cache"
        # A refresh asks with the ETag: nothing is downloaded again.
        again = client.get("/main.dart.js", headers={"If-None-Match": js.headers["etag"]})
        assert again.status_code == 304
        assert client.get("/api/v1/shop").headers["cache-control"] == "no-store"
    finally:
        get_settings.cache_clear()
