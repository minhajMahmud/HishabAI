"""Google OAuth 2.0 (authorization code + PKCE, confidential client) and the Drive v3 calls a backup needs.

Scope is drive.file only: the app sees just the files it created, nothing else in the user's Drive.
Every call goes from this server to Google over HTTPS; the browser never sees the client secret or a token.
"""
import base64
import hashlib
import json
import logging
import secrets
from dataclasses import dataclass
from urllib.parse import urlencode

import httpx

from app.config.settings import get_settings

log = logging.getLogger(__name__)

AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
REVOKE_URL = "https://oauth2.googleapis.com/revoke"
USERINFO_URL = "https://openidconnect.googleapis.com/v1/userinfo"
DRIVE = "https://www.googleapis.com/drive/v3"
UPLOAD = "https://www.googleapis.com/upload/drive/v3/files"
SCOPES = "openid email https://www.googleapis.com/auth/drive.file"
FOLDER = "application/vnd.google-apps.folder"
CHUNK = 8 * 1024 * 1024  # resumable upload chunk (a multiple of 256 KiB, as Drive requires)

# Tests swap in an httpx.MockTransport; production uses the real network.
transport: httpx.BaseTransport | None = None


class DriveError(Exception):
    """code: revoked (sign in again) | quota (Drive full) | network (retry later) | config | google."""

    def __init__(self, code: str, detail: str = ""):
        super().__init__(f"{code}: {detail}")
        self.code, self.detail = code, detail


def configured() -> bool:
    s = get_settings()
    return bool(s.google_client_id and s.google_client_secret and s.google_redirect_uri)


def _client() -> httpx.Client:
    return httpx.Client(transport=transport, timeout=httpx.Timeout(60, connect=15))


def _send(method: str, url: str, **kwargs) -> httpx.Response:
    try:
        with _client() as c:
            return c.request(method, url, **kwargs)
    except httpx.HTTPError as e:
        raise DriveError("network", type(e).__name__) from None


def pkce() -> tuple[str, str]:
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    return verifier, challenge


def auth_url(state: str, challenge: str) -> str:
    s = get_settings()
    return AUTH_URL + "?" + urlencode({
        "client_id": s.google_client_id, "redirect_uri": s.google_redirect_uri, "response_type": "code",
        "scope": SCOPES, "access_type": "offline", "prompt": "consent", "include_granted_scopes": "true",
        "state": state, "code_challenge": challenge, "code_challenge_method": "S256"})


@dataclass
class Tokens:
    access_token: str
    expires_in: int
    refresh_token: str | None
    scope: str


def _token(data: dict) -> Tokens:
    s = get_settings()
    r = _send("POST", TOKEN_URL, data=data | {"client_id": s.google_client_id, "client_secret": s.google_client_secret})
    body = r.json() if r.headers.get("content-type", "").startswith("application/json") else {}
    if r.status_code == 400 and body.get("error") == "invalid_grant":
        raise DriveError("revoked", "invalid_grant")
    if r.status_code != 200:
        raise DriveError("google", f"token {r.status_code} {body.get('error', '')}")
    return Tokens(body["access_token"], int(body.get("expires_in", 3600)), body.get("refresh_token"),
                  body.get("scope", ""))


def exchange(code: str, verifier: str) -> Tokens:
    return _token({"grant_type": "authorization_code", "code": code, "code_verifier": verifier,
                   "redirect_uri": get_settings().google_redirect_uri})


def refresh(refresh_token: str) -> Tokens:
    return _token({"grant_type": "refresh_token", "refresh_token": refresh_token})


def revoke(token: str) -> None:
    """Best effort: a token Google already dropped is fine."""
    try:
        _send("POST", REVOKE_URL, data={"token": token})
    except DriveError as e:
        log.warning("google revoke failed: %s", e)


def email(access_token: str) -> str:
    r = _send("GET", USERINFO_URL, headers=_auth(access_token))
    _check(r, "userinfo")
    return r.json().get("email", "")


def _auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def _check(r: httpx.Response, what: str) -> None:
    if r.status_code < 300:
        return
    reason = ""
    try:
        errors = r.json().get("error", {})
        reason = (errors.get("errors") or [{}])[0].get("reason", "") if isinstance(errors, dict) else str(errors)
    except ValueError:
        pass
    if r.status_code == 401:
        raise DriveError("revoked", what)
    if r.status_code == 403 and reason in ("storageQuotaExceeded", "quotaExceeded"):
        raise DriveError("quota", reason)
    if r.status_code in (429, 500, 502, 503, 504) or reason in ("rateLimitExceeded", "userRateLimitExceeded"):
        raise DriveError("network", f"{what} {r.status_code}")
    raise DriveError("google", f"{what} {r.status_code} {reason}")


def find(token: str, name: str, parent: str | None, folder: bool = False) -> str | None:
    q = [f"name = '{_quote(name)}'", "trashed = false"]
    q.append(f"mimeType {'=' if folder else '!='} '{FOLDER}'")
    if parent:
        q.append(f"'{parent}' in parents")
    r = _send("GET", f"{DRIVE}/files", headers=_auth(token),
              params={"q": " and ".join(q), "fields": "files(id)", "spaces": "drive", "pageSize": 10})
    _check(r, "find")
    files = r.json().get("files", [])
    return files[0]["id"] if files else None


def ensure_folder(token: str, name: str, parent: str | None = None) -> str:
    found = find(token, name, parent, folder=True)
    if found:
        return found
    meta = {"name": name, "mimeType": FOLDER} | ({"parents": [parent]} if parent else {})
    r = _send("POST", f"{DRIVE}/files", headers=_auth(token), params={"fields": "id"}, json=meta)
    _check(r, "folder")
    return r.json()["id"]


def upload(token: str, name: str, parent: str, data: bytes, mime: str, properties: dict[str, str]) -> dict:
    """Resumable upload in chunks; a dropped chunk is asked for again from where Drive says it stopped.
    Returns the file's id, size and md5Checksum as Drive stored them (for verification)."""
    meta = {"name": name, "parents": [parent], "mimeType": mime, "appProperties": properties}
    r = _send("POST", UPLOAD, params={"uploadType": "resumable", "fields": "id,size,md5Checksum"},
              headers=_auth(token) | {"X-Upload-Content-Type": mime, "X-Upload-Content-Length": str(len(data))},
              json=meta)
    _check(r, "upload-start")
    session, offset, retries = r.headers["Location"], 0, 0
    while True:
        end = min(offset + CHUNK, len(data))
        headers = {"Content-Range": f"bytes {offset}-{end - 1}/{len(data)}" if data else "bytes */0"}
        try:
            r = _send("PUT", session, headers=headers, content=data[offset:end])
        except DriveError:
            retries += 1
            if retries > 3:
                raise
            # Ask Drive how much arrived, then go on from there.
            r = _send("PUT", session, headers={"Content-Range": f"bytes */{len(data)}"})
        if r.status_code in (200, 201):
            return r.json()
        if r.status_code == 308:
            got = r.headers.get("Range")
            offset = int(got.split("-")[1]) + 1 if got else 0
            continue
        _check(r, "upload")


def metadata(token: str, file_id: str) -> dict:
    r = _send("GET", f"{DRIVE}/files/{file_id}", headers=_auth(token),
              params={"fields": "id,name,size,md5Checksum,appProperties,trashed,createdTime"})
    _check(r, "metadata")
    return r.json()


def download(token: str, file_id: str) -> bytes:
    r = _send("GET", f"{DRIVE}/files/{file_id}", headers=_auth(token), params={"alt": "media"})
    _check(r, "download")
    return r.content


def list_files(token: str, parent: str) -> list[dict]:
    files, page = [], None
    while True:
        params = {"q": f"'{parent}' in parents and trashed = false", "pageSize": 200,
                  "fields": "nextPageToken,files(id,name,size,md5Checksum,appProperties,createdTime)",
                  "spaces": "drive", "orderBy": "createdTime desc"}
        if page:
            params["pageToken"] = page
        r = _send("GET", f"{DRIVE}/files", headers=_auth(token), params=params)
        _check(r, "list")
        body = r.json()
        files += body.get("files", [])
        page = body.get("nextPageToken")
        if not page:
            return files


def storage(token: str) -> dict:
    r = _send("GET", f"{DRIVE}/about", headers=_auth(token), params={"fields": "storageQuota"})
    _check(r, "about")
    return r.json().get("storageQuota", {})


def _quote(value: str) -> str:
    return value.replace("\\", "\\\\").replace("'", "\\'")


def json_bytes(value) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
