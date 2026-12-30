"""Encryption for Google Drive backups (AES-256-GCM, cryptography library).

Two keys, never stored together with a backup:
- the shop's backup key: derived from the owner's backup password with scrypt and a random salt. The salt and a key
  check travel with the backup (neither reveals the key); the password never leaves the owner. Any server can
  restore with the password; without it nobody can, us included.
- the server key (BACKUP_SECRET, else derived from JWT_SECRET): encrypts Google tokens and the server's copy of
  each backup key at rest, so scheduled backups run without the password.
"""
import base64
import hashlib
import hmac
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from app.config.settings import get_settings

NONCE = 12
# scrypt cost: ~0.1 s and 16 MiB per derivation; slows password guessing on a stolen backup.
SCRYPT = {"n": 2 ** 14, "r": 8, "p": 1, "maxmem": 64 * 1024 * 1024, "dklen": 32}


def derive_key(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, **SCRYPT)


def key_check(key: bytes) -> str:
    """Tells a right password from a wrong one without revealing the key."""
    return hmac.new(key, b"hishabai-backup-key-check", hashlib.sha256).hexdigest()


def encrypt(key: bytes, data: bytes, aad: bytes) -> bytes:
    nonce = os.urandom(NONCE)
    return nonce + AESGCM(key).encrypt(nonce, data, aad)


def decrypt(key: bytes, blob: bytes, aad: bytes) -> bytes:
    """Raises cryptography.exceptions.InvalidTag on a wrong key, a wrong shop/backup (aad) or any tampering."""
    return AESGCM(key).decrypt(blob[:NONCE], blob[NONCE:], aad)


def _server_key() -> bytes:
    settings = get_settings()
    secret = settings.backup_secret or settings.jwt_secret
    return hashlib.sha256(b"hishabai-backup-server-key:" + secret.encode()).digest()


def seal(value: str | bytes, purpose: str) -> str:
    """Encrypt a token or key for storage in our database."""
    raw = value.encode() if isinstance(value, str) else value
    return base64.b64encode(encrypt(_server_key(), raw, purpose.encode())).decode()


def unseal(value: str, purpose: str) -> bytes:
    return decrypt(_server_key(), base64.b64decode(value), purpose.encode())
