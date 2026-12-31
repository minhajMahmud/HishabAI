from datetime import date, datetime

from sqlalchemy import JSON, BigInteger, Date, DateTime, ForeignKey, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.time import utcnow
from app.database.session import Base
from app.models.common import created_column, id_column


class Shop(Base):
    """One shop per merchant account (v1 authorization: the owner may access only their shop, ADR-003)."""

    __tablename__ = "shops"
    id: Mapped[str] = id_column()
    owner_user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"), unique=True)
    shop_name: Mapped[str] = mapped_column(String(100))
    owner_name: Mapped[str] = mapped_column(String(100))
    mobile: Mapped[str] = mapped_column(String(11))
    email: Mapped[str | None] = mapped_column(String(150))
    address: Mapped[str] = mapped_column(String(255))
    district: Mapped[str | None] = mapped_column(String(60))
    area: Mapped[str | None] = mapped_column(String(60))  # upazila, thana or area
    business_type: Mapped[str] = mapped_column(String(30))
    opening_time: Mapped[str] = mapped_column(String(5), default="08:00")
    closing_time: Mapped[str] = mapped_column(String(5), default="22:00")
    description: Mapped[str | None] = mapped_column(String(500))
    currency: Mapped[str] = mapped_column(String(3), default="BDT")
    opening_cash_paisa: Mapped[int] = mapped_column(BigInteger, default=0)
    # active | suspended. Only a platform admin changes it; a suspended shop is closed to its owner and workers.
    status: Mapped[str] = mapped_column(String(10), default="active", server_default="active")
    # Books closed up to and including this shop day (owner sets it); NULL = nothing closed.
    books_closed_until: Mapped[date | None] = mapped_column(Date)
    created_at: Mapped[datetime] = created_column()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


# Shop-level permissions an owner can grant a worker (srs_amendment_roles.md, AR-PERM-01). The owner has all.
# corrections: cancel or correct a recorded transaction; finance: profit and loss, cash flow and the finance
# summary; insights: AI business insights. Stored as JSON, so adding a permission needs no migration.
WORKER_PERMISSIONS = ("sales", "purchases", "customers", "suppliers", "inventory", "payments", "voice", "invoices",
                      "reports", "notifications", "corrections", "finance", "insights")
# Every active worker has voice entry and notifications, like the owner. Voice only makes drafts: saving one still
# needs the sales/purchases permission. Invoice scan needs the "invoices" grant (re-opened 2026-12-24).
WORKER_ALWAYS = frozenset({"voice", "notifications"})


class ShopMember(Base):
    """Worker of a shop. One shop per worker; the owner invites, grants permissions, deactivates and removes."""

    __tablename__ = "shop_members"
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), unique=True)
    # invited (has not set a password yet) | active | inactive (owner turned access off).
    status: Mapped[str] = mapped_column(String(10), default="active", server_default="active")
    permissions: Mapped[list[str]] = mapped_column(JSON, default=list)
    # Shop-level job title and staff number the owner keeps for this worker; not a role, grants nothing.
    designation: Mapped[str | None] = mapped_column(String(40))
    employee_code: Mapped[str | None] = mapped_column(String(20))
    created_at: Mapped[datetime] = created_column()
