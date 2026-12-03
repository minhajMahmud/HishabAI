from datetime import UTC, datetime, timedelta

from app.core.errors import AppError


def utcnow() -> datetime:
    return datetime.now(UTC)


def as_utc(value: datetime) -> datetime:
    # SQLite returns naive datetimes; all stored values are UTC.
    return value.replace(tzinfo=UTC) if value.tzinfo is None else value.astimezone(UTC)


def occurred_at(value: datetime | None, error_id: str) -> datetime:
    """Client-supplied event time (offline records keep their real time); future times are rejected."""
    if value is None:
        return utcnow()
    value = as_utc(value)
    if value > utcnow() + timedelta(minutes=5) or value.year < 2000:
        raise AppError(error_id)
    return value
