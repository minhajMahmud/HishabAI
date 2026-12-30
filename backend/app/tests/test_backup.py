"""Google Drive backup end to end against an in-memory fake of Google's OAuth and Drive v3 endpoints.

Everything runs through the real code paths (API, encryption, upload, verification, restore); only the network is
replaced (httpx.MockTransport). No real Google account is used.
"""
import hashlib
import itertools
import json
import re
from datetime import timedelta
from urllib.parse import parse_qs, urlparse

import httpx
import pytest
from sqlalchemy import select

from app.config.settings import get_settings
from app.core.time import utcnow
from app.integrations import google_drive
from app.models import BackupConnection, BackupRun, Customer
from app.services import backup
from app.tests.conftest import API, SHOP, auth, register
from app.tests.test_bookkeeping import make_customer, make_product

PASSWORD = "shop-backup-pass"


class FakeGoogle:
    """Just enough of accounts.google.com, oauth2.googleapis.com and the Drive v3 API."""

    def __init__(self, email="owner@example.com"):
        self.email = email
        self.files: dict[str, dict] = {}
        self.sessions: dict[str, dict] = {}
        self.ids = itertools.count(1)
        self.revoked = False
        self.fail_puts = 0  # upload chunks that fail with a dropped connection
        self.refreshes = 0

    def __call__(self, request: httpx.Request) -> httpx.Response:
        url, method = request.url, request.method
        if url.host == "oauth2.googleapis.com" and url.path == "/token":
            form = {k: v[0] for k, v in parse_qs(request.content.decode()).items()}
            assert form["client_secret"] == "test-client-secret"
            if form["grant_type"] == "refresh_token":
                self.refreshes += 1
                if self.revoked:
                    return httpx.Response(400, json={"error": "invalid_grant"})
                return httpx.Response(200, json={"access_token": f"access-{self.refreshes}", "expires_in": 3600,
                                                 "scope": google_drive.SCOPES})
            assert form["code_verifier"]
            return httpx.Response(200, json={"access_token": "access-0", "refresh_token": "refresh-0",
                                             "expires_in": 3600, "scope": google_drive.SCOPES})
        if url.path == "/revoke":
            return httpx.Response(200)
        if url.path == "/v1/userinfo":
            return httpx.Response(200, json={"email": self.email})
        if self.revoked or not request.headers.get("Authorization", "").startswith("Bearer access-"):
            if url.host != "upload.fake":
                return httpx.Response(401, json={"error": {"errors": [{"reason": "authError"}]}})
        if url.path == "/drive/v3/about":
            return httpx.Response(200, json={"storageQuota": {"limit": "1000", "usage": "10"}})
        if url.path == "/upload/drive/v3/files" and method == "POST":
            sid = str(next(self.ids))
            self.sessions[sid] = {"meta": json.loads(request.content), "size": int(
                request.headers["X-Upload-Content-Length"])}
            return httpx.Response(200, headers={"Location": f"https://upload.fake/session/{sid}"})
        if url.host == "upload.fake":
            if self.fail_puts:
                self.fail_puts -= 1
                raise httpx.ConnectError("connection dropped")
            sess = self.sessions[url.path.rsplit("/", 1)[1]]
            if request.headers["Content-Range"].startswith("bytes */") and not request.content:
                return httpx.Response(308)  # nothing arrived yet
            return httpx.Response(200, json=self._store(sess["meta"], request.content))
        if url.path == "/drive/v3/files" and method == "POST":
            return httpx.Response(200, json=self._store(json.loads(request.content), b""))
        if url.path == "/drive/v3/files" and method == "GET":
            return httpx.Response(200, json={"files": [self._meta(f) for f in self._query(url.params["q"])]})
        file_id = url.path.rsplit("/", 1)[1]
        f = self.files.get(file_id)
        if f is None:
            return httpx.Response(404, json={"error": {"errors": [{"reason": "notFound"}]}})
        if url.params.get("alt") == "media":
            return httpx.Response(200, content=f["data"])
        return httpx.Response(200, json=self._meta(f))

    def _store(self, meta: dict, data: bytes) -> dict:
        fid = f"f{next(self.ids)}"
        self.files[fid] = {"id": fid, "name": meta["name"], "mimeType": meta.get("mimeType", ""),
                           "parents": meta.get("parents", []), "appProperties": meta.get("appProperties", {}),
                           "data": data, "order": len(self.files)}
        return self._meta(self.files[fid])

    @staticmethod
    def _meta(f: dict) -> dict:
        return {"id": f["id"], "name": f["name"], "size": str(len(f["data"])),
                "md5Checksum": hashlib.md5(f["data"]).hexdigest(), "appProperties": f["appProperties"],  # noqa: S324
                "createdTime": f"2026-01-01T00:00:{f['order']:02d}Z"}

    def _query(self, q: str) -> list[dict]:
        out = list(self.files.values())
        if m := re.search(r"name = '((?:[^'\\]|\\.)*)'", q):
            out = [f for f in out if f["name"] == m.group(1).replace("\\'", "'")]
        if m := re.search(r"'([^']+)' in parents", q):
            out = [f for f in out if m.group(1) in f["parents"]]
        if "mimeType = " in q:
            out = [f for f in out if f["mimeType"] == google_drive.FOLDER]
        if "mimeType != " in q:
            out = [f for f in out if f["mimeType"] != google_drive.FOLDER]
        for key, value in re.findall(r"key='(\w+)' and value='([^']*)'", q):
            out = [f for f in out if f["appProperties"].get(key) == value]
        return sorted(out, key=lambda f: f["order"], reverse=True)

    def backups(self) -> list[dict]:
        return [f for f in self.files.values() if f["appProperties"].get("hishabai") == "1"]


@pytest.fixture
def google(client, monkeypatch):
    monkeypatch.setenv("GOOGLE_CLIENT_ID", "test-client-id")
    monkeypatch.setenv("GOOGLE_CLIENT_SECRET", "test-client-secret")
    monkeypatch.setenv("GOOGLE_REDIRECT_URI", "http://localhost:8000/api/v1/backup/google/callback")
    get_settings.cache_clear()
    fake = FakeGoogle()
    monkeypatch.setattr(google_drive, "transport", httpx.MockTransport(fake))
    return fake


def connect(client, h, password=PASSWORD):
    url = client.post(f"{API}/backup/google/connect", headers=h).json()["auth_url"]
    query = parse_qs(urlparse(url).query)
    assert query["scope"] == [google_drive.SCOPES] and query["code_challenge_method"] == ["S256"]
    assert "test-client-secret" not in url
    r = client.get(f"{API}/backup/google/callback", params={"state": query["state"][0], "code": "auth-code"})
    assert r.status_code == 200, r.text
    if password:
        assert client.put(f"{API}/backup/password", json={"password": password}, headers=h).status_code == 200


def backup_now(client, h) -> dict:
    r = client.post(f"{API}/backup/create", headers=h)
    assert r.status_code == 202, r.text
    return r.json()


def second_shop(client, mobile="01812345678") -> dict:
    h = auth(register(client, mobile=mobile))
    assert client.post(f"{API}/shop", json=SHOP | {"mobile": mobile}, headers=h).status_code == 201
    return h


def test_connect_backup_incremental_and_skip(client, merchant, google, session_factory):
    connect(client, merchant)
    status = client.get(f"{API}/backup/status", headers=merchant).json()
    assert status["status"] == "connected" and status["google_email"] == "owner@example.com"
    assert status["password_set"] and "refresh" not in json.dumps(status)
    with session_factory() as db:  # tokens are sealed at rest
        conn = db.scalar(select(BackupConnection))
        assert conn.refresh_token and "refresh-0" not in conn.refresh_token

    karim = make_customer(client, merchant, due=5000)
    make_product(client, merchant)
    run = backup_now(client, merchant)
    assert (run["status"], run["kind"], run["stage"]) == ("succeeded", "full", "done"), run
    assert run["record_counts"]["customers"] == 1 and run["record_counts"]["products"] == 1
    blob = google.backups()[0]["data"]
    assert b"Karim" not in blob and karim["id"].encode() not in blob  # encrypted, not just compressed

    assert backup_now(client, merchant)["status"] == "skipped"  # nothing changed: no new file
    assert len(google.backups()) == 1

    make_customer(client, merchant, name="Salam")
    run = backup_now(client, merchant)
    assert (run["status"], run["kind"], run["record_counts"].get("customers")) == ("succeeded", "incremental", 1)
    assert "products" not in run["record_counts"]
    with session_factory() as db:  # a record gone since the last backup travels as a tombstone
        db.delete(db.scalar(select(Customer).where(Customer.name == "Salam")))
        db.commit()
    run = backup_now(client, merchant)
    assert run["kind"] == "incremental" and run["record_counts"] == {"deleted_customers": 1}
    package = backup._merge([{"upserts": {"customers": [{"id": "a"}, {"id": "b"}]}, "deletes": {},
                              "invariants": {}, "schema_version": ""},
                             {"upserts": {}, "deletes": {"customers": ["b"]}, "invariants": {}, "schema_version": ""}])
    assert list(package[0]["customers"]) == ["a"]
    history = client.get(f"{API}/backup/history", headers=merchant).json()
    assert [r["status"] for r in history] == ["succeeded", "succeeded", "skipped", "succeeded"]
    assert client.get(f"{API}/backup/storage", headers=merchant).json()["limit"] == "1000"


@pytest.fixture
def new_server(engine, client):
    """A second server with its own empty database (a lost or replaced shop computer)."""
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from sqlalchemy.pool import StaticPool

    from app.database.session import Base, get_db
    from app.main import create_app

    other = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    Base.metadata.create_all(other)
    app = create_app()
    factory = sessionmaker(other, expire_on_commit=False)

    def _db():
        with factory() as session:
            yield session

    app.dependency_overrides[get_db] = _db
    from fastapi.testclient import TestClient
    with TestClient(app) as c:
        yield c
    other.dispose()


def test_restore_on_a_new_server_reproduces_balances_and_stock(client, merchant, google, new_server):
    connect(client, merchant)
    karim = make_customer(client, merchant, due=5000)
    rice = make_product(client, merchant, stock=10)
    backup_now(client, merchant)
    make_customer(client, merchant, name="Salam", due=700)
    latest = backup_now(client, merchant)
    assert latest["kind"] == "incremental"

    # Same server, another shop: every id already belongs to the first shop, so nothing may be restored there.
    neighbour = second_shop(client)
    connect(client, neighbour, password=None)
    remote = client.get(f"{API}/backup/remote", headers=neighbour).json()
    taken = client.post(f"{API}/backup/restore", json={"file_id": remote[0]["file_id"], "password": PASSWORD,
                                                       "confirm": True}, headers=neighbour)
    assert taken.status_code == 409 and taken.json()["error"]["id"] == "ERR-BAK-013"

    client = new_server  # the replacement computer: an empty database, same Google account
    other = second_shop(client)
    connect(client, other, password=None)
    remote = client.get(f"{API}/backup/remote", headers=other).json()
    assert len(remote) == 2 and not remote[0]["same_shop"]
    file_id = remote[0]["file_id"]  # newest: the incremental, restored with its full base

    wrong = client.post(f"{API}/backup/restore/preview", json={"file_id": file_id, "password": "nope-nope"},
                        headers=other)
    assert wrong.status_code == 403 and wrong.json()["error"]["id"] == "ERR-BAK-005"
    preview = client.post(f"{API}/backup/restore/preview", json={"file_id": file_id, "password": PASSWORD},
                          headers=other).json()
    assert preview["conflict_count"] == 0, preview["conflicts"]
    assert preview["parts"] == 2 and preview["fresh_shop"]
    assert preview["summary"]["customers"]["new"] == 2
    assert client.get(f"{API}/customers", headers=other).json() == []  # a preview writes nothing

    body = {"file_id": file_id, "password": PASSWORD}
    assert client.post(f"{API}/backup/restore", json=body, headers=other).status_code == 422  # needs confirm
    r = client.post(f"{API}/backup/restore", json=body | {"confirm": True}, headers=other)
    assert r.status_code == 200, r.text
    customers = {c["name"]: c for c in client.get(f"{API}/customers", headers=other).json()}
    assert customers["Karim"]["id"] == karim["id"] and customers["Karim"]["due_paisa"] == 5000
    assert customers["Salam"]["due_paisa"] == 700
    products = client.get(f"{API}/products", headers=other).json()
    assert [(p["id"], p["stock"]) for p in products] == [(rice["id"], 10.0)]
    # A second restore of the same backup into a shop that now has data from another shop is refused.
    again = client.post(f"{API}/backup/restore", json=body | {"confirm": True}, headers=other)
    assert again.status_code == 409 and again.json()["error"]["id"] == "ERR-BAK-009"


def test_restore_into_same_shop_refuses_to_overwrite_changed_records(client, merchant, google, session_factory):
    connect(client, merchant)
    karim = make_customer(client, merchant)
    backup_now(client, merchant)
    file_id = client.get(f"{API}/backup/remote", headers=merchant).json()[0]["file_id"]
    body = {"file_id": file_id, "password": PASSWORD, "confirm": True}
    same = client.post(f"{API}/backup/restore", json=body, headers=merchant)
    assert same.status_code == 200 and same.json()["summary"]["customers"] == {"new": 0, "identical": 1,
                                                                                 "conflict": 0}
    with session_factory() as db:
        db.get(Customer, karim["id"]).name = "Karim Mia"
        db.commit()
    r = client.post(f"{API}/backup/restore", json=body, headers=merchant)
    assert r.status_code == 409 and r.json()["error"]["id"] == "ERR-BAK-013"
    assert client.get(f"{API}/customers", headers=merchant).json()[0]["name"] == "Karim Mia"


def test_corrupted_backup_is_rejected(client, merchant, google):
    connect(client, merchant)
    make_customer(client, merchant)
    backup_now(client, merchant)
    f = google.backups()[0]
    f["data"] = f["data"][:-1] + bytes([f["data"][-1] ^ 1])
    r = client.post(f"{API}/backup/restore/preview", json={"file_id": f["id"], "password": PASSWORD},
                    headers=merchant)
    assert r.status_code == 400 and r.json()["error"]["id"] == "ERR-BAK-006"


def test_network_failure_is_retried_and_a_cut_off_run_recovers(client, merchant, google, session_factory):
    connect(client, merchant)
    make_customer(client, merchant)
    google.fail_puts = 100
    run = backup_now(client, merchant)
    assert (run["status"], run["attempts"]) == ("queued", 1)  # not marked done, queued again
    assert backup_now(client, merchant)["id"] == run["id"]  # no duplicate while one is pending
    google.fail_puts = 0
    backup.tick(session_factory)
    done = client.get(f"{API}/backup/runs/{run['id']}", headers=merchant).json()
    assert (done["status"], done["attempts"]) == ("succeeded", 3)  # the 2nd request re-ran it, still offline

    make_customer(client, merchant, name="Salam")
    with session_factory() as db:  # a run the server was killed in the middle of
        stuck = BackupRun(shop_id=done_shop(db), trigger="scheduled", status="running", attempts=1,
                          started_at=utcnow() - timedelta(hours=1))
        db.add(stuck)
        db.commit()
        stuck_id = stuck.id
    backup.tick(session_factory)
    assert client.get(f"{API}/backup/runs/{stuck_id}", headers=merchant).json()["status"] == "succeeded"


def done_shop(db) -> str:
    return db.scalar(select(BackupConnection.shop_id))


def test_revoked_access_fails_the_backup_and_tells_the_owner(client, merchant, google, session_factory):
    connect(client, merchant)
    with session_factory() as db:
        db.scalar(select(BackupConnection)).access_expires_at = utcnow() - timedelta(minutes=1)
        db.commit()
    google.revoked = True
    run = backup_now(client, merchant)
    assert run["status"] == "failed"
    status = client.get(f"{API}/backup/status", headers=merchant).json()
    assert status["status"] == "revoked" and status["last_error"]
    notes = client.get(f"{API}/notifications", headers=merchant).json()
    assert "backup_failed" in [n["type"] for n in notes]
    r = client.post(f"{API}/backup/create", headers=merchant)
    assert r.status_code == 409 and r.json()["error"]["id"] == "ERR-BAK-002"


def test_scheduled_backup_runs_when_due(client, merchant, google, session_factory):
    connect(client, merchant)
    make_customer(client, merchant)
    r = client.put(f"{API}/backup/settings", json={"auto_enabled": True, "frequency": "daily"}, headers=merchant)
    assert r.status_code == 200 and r.json()["next_due_at"]
    with session_factory() as db:
        db.scalar(select(BackupConnection)).next_due_at = utcnow() - timedelta(minutes=1)
        db.commit()
    backup.tick(session_factory)
    history = client.get(f"{API}/backup/history", headers=merchant).json()
    assert [(h["trigger"], h["status"]) for h in history] == [("scheduled", "succeeded")]
    backup.tick(session_factory)  # not due again for a day
    assert len(client.get(f"{API}/backup/history", headers=merchant).json()) == 1


def test_backup_is_per_shop_and_needs_setup(client, merchant, google):
    r = client.post(f"{API}/backup/create", headers=merchant)
    assert r.status_code == 409 and r.json()["error"]["id"] == "ERR-BAK-002"
    connect(client, merchant, password=None)
    r = client.post(f"{API}/backup/create", headers=merchant)
    assert r.json()["error"]["id"] == "ERR-BAK-004"  # no backup password yet
    assert client.put(f"{API}/backup/password", json={"password": PASSWORD}, headers=merchant).status_code == 200
    r = client.put(f"{API}/backup/password", json={"password": "another-pass"}, headers=merchant)
    assert r.status_code == 403  # changing it needs the current one
    run = backup_now(client, merchant)
    other = second_shop(client)
    assert client.get(f"{API}/backup/runs/{run['id']}", headers=other).status_code == 404
    assert client.get(f"{API}/backup/history", headers=other).json() == []
    bad = client.get(f"{API}/backup/google/callback", params={"state": "forged", "code": "x"})
    assert bad.status_code == 400
    assert client.get(f"{API}/backup/status").status_code == 401
