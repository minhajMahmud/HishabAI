"""Password hashing (scrypt) and HS256 JWT access tokens using only the Python standard library (ADR-009)."""
import base64
import hashlib
import hmac
import json
import secrets
import time

from app.core.errors import AppError

_SCRYPT_N, _SCRYPT_R, _SCRYPT_P = 2**14, 8, 1


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _unb64(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=_SCRYPT_N, r=_SCRYPT_R, p=_SCRYPT_P, dklen=32)
    return f"scrypt${_SCRYPT_N}${_SCRYPT_R}${_SCRYPT_P}${_b64(salt)}${_b64(digest)}"


def verify_password(password: str, stored: str) -> bool:
    try:
        _, n, r, p, salt, digest = stored.split("$")
        candidate = hashlib.scrypt(password.encode(), salt=_unb64(salt), n=int(n), r=int(r), p=int(p), dklen=32)
    except (ValueError, TypeError):
        return False
    return hmac.compare_digest(candidate, _unb64(digest))


# Verified against when the account does not exist, so login timing does not reveal registered numbers.
DUMMY_HASH = hash_password(secrets.token_urlsafe(16))


def create_access_token(user_id: str, session_id: str, secret: str, minutes: int) -> str:
    now = int(time.time())
    header = _b64(json.dumps({"alg": "HS256", "typ": "JWT"}).encode())
    payload = _b64(json.dumps({"sub": user_id, "sid": session_id, "iat": now, "exp": now + minutes * 60}).encode())
    signature = _b64(hmac.new(secret.encode(), f"{header}.{payload}".encode(), hashlib.sha256).digest())
    return f"{header}.{payload}.{signature}"


def decode_access_token(token: str, secret: str) -> dict:
    try:
        header, payload, signature = token.split(".")
        expected = hmac.new(secret.encode(), f"{header}.{payload}".encode(), hashlib.sha256).digest()
        if not hmac.compare_digest(expected, _unb64(signature)):
            raise ValueError("bad signature")
        if json.loads(_unb64(header)).get("alg") != "HS256":
            raise ValueError("bad alg")
        claims = json.loads(_unb64(payload))
    except (ValueError, TypeError, json.JSONDecodeError):
        raise AppError("ERR-SEC-001", 401) from None
    if not isinstance(claims, dict) or claims.get("exp", 0) < time.time():
        raise AppError("ERR-SEC-001", 401)
    return claims


def new_token() -> str:
    return secrets.token_urlsafe(32)


def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def new_reset_code() -> str:
    return f"{secrets.randbelow(10**6):06d}"


def new_invite_code() -> str:
    """Worker invitation: lives 72 h instead of minutes, so 8 digits (still capped at 5 wrong attempts)."""
    return f"{secrets.randbelow(10**8):08d}"
