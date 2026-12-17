"""Field rules shared with the Flutter validators (core/utils/validators.dart) and the SRS field tables."""
import re
import unicodedata

from app.core.errors import AppError

MOBILE = re.compile(r"^01[3-9]\d{8}$")
EMAIL = re.compile(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")
TIME = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
PAYMENT_METHODS = {"CASH", "BANK", "MOBILE_BANKING", "OTHER"}


def _letters_only(text: str, extra: str) -> bool:
    return all(unicodedata.category(c)[0] in "LM" or c in extra for c in text)


def is_person_name(text: str) -> bool:
    return 0 < len(text) <= 100 and _letters_only(text, " .'-") and any(not c.isspace() for c in text)


def is_business_name(text: str, limit: int = 100) -> bool:
    ok = all(unicodedata.category(c)[0] in "LMN" or c in " .,&'()/-" for c in text)
    return 0 < len(text) <= limit and ok


def is_mobile(text: str) -> bool:
    return bool(MOBILE.match(text))


def is_email(text: str) -> bool:
    return 5 <= len(text) <= 150 and bool(EMAIL.match(text))


def check_password(password: str) -> None:
    if not password:
        raise AppError("ERR-AUTH-008")
    if len(password) < 8:
        raise AppError("ERR-AUTH-009")
    ok = (
        len(password) <= 128
        and re.search("[A-Z]", password)
        and re.search("[a-z]", password)
        and re.search("[0-9]", password)
        and re.search("[^A-Za-z0-9]", password)
    )
    if not ok:
        raise AppError("ERR-AUTH-010")


def check_payment_method(method: str, error_id: str) -> None:
    if method not in PAYMENT_METHODS:
        raise AppError(error_id)


def sniff_image(data: bytes) -> tuple[str, str] | None:
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg", ".jpg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png", ".png"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp", ".webp"
    return None
