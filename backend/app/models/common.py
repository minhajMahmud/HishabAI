import uuid
from datetime import datetime
from decimal import Decimal

from sqlalchemy import DateTime, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.time import utcnow

# Quantities keep 3 decimals (e.g. 1.25 kg); money is integer paisa (BigInteger) everywhere.
Quantity = Numeric(14, 3)


def new_id() -> str:
    return str(uuid.uuid4())


def id_column() -> Mapped[str]:
    # Client-generated UUIDs are accepted as primary keys so offline records keep their identity.
    return mapped_column(String(36), primary_key=True, default=new_id)


def created_column() -> Mapped[datetime]:
    return mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)


ZERO = Decimal("0")
