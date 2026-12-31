"""Closed books: once the owner closes a period, nothing dated on or before that shop day can be recorded."""
from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config.settings import get_settings
from app.core.errors import AppError
from app.core.time import occurred_at
from app.models import Shop


def entry_time(db: Session, shop_id: str, value: datetime | None, error_id: str) -> datetime:
    """occurred_at() plus the shop's closing date: an entry in a closed period is refused (ERR-BOOK-001)."""
    at = occurred_at(value, error_id)
    closed = db.scalar(select(Shop.books_closed_until).where(Shop.id == shop_id))
    if closed is not None and at.astimezone(ZoneInfo(get_settings().shop_timezone)).date() <= closed:
        raise AppError("ERR-BOOK-001", 409)
    return at
