"""Customer due / supplier outstanding ledger (FR-CUST-04, FR-SUP-04, FR-PAY-02, FR-PAY-04)."""
from datetime import datetime

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import LedgerEntry
from app.schemas.business import LedgerOut
from app.services.context import Ctx


def _party_filter(customer_id: str | None, supplier_id: str | None):
    return LedgerEntry.customer_id == customer_id if customer_id else LedgerEntry.supplier_id == supplier_id


def balance(db: Session, shop_id: str, *, customer_id: str | None = None, supplier_id: str | None = None) -> int:
    total = db.scalar(select(func.coalesce(func.sum(LedgerEntry.delta_paisa), 0))
                      .where(LedgerEntry.shop_id == shop_id, _party_filter(customer_id, supplier_id)))
    return int(total or 0)


def balances(db: Session, shop_id: str, party: str) -> dict[str, int]:
    column = LedgerEntry.customer_id if party == "customer" else LedgerEntry.supplier_id
    rows = db.execute(select(column, func.sum(LedgerEntry.delta_paisa))
                      .where(LedgerEntry.shop_id == shop_id, column.is_not(None)).group_by(column))
    return {party_id: int(total) for party_id, total in rows}


def add(db: Session, ctx: Ctx, *, delta: int, source_type: str, source_id: str | None, description: str,
        occurred_at: datetime, customer_id: str | None = None, supplier_id: str | None = None,
        entry_id: str | None = None) -> LedgerEntry:
    entry = LedgerEntry(shop_id=ctx.shop_id, customer_id=customer_id, supplier_id=supplier_id, delta_paisa=delta,
                        source_type=source_type, source_id=source_id, description=description,
                        occurred_at=occurred_at, created_by=ctx.user_id)
    if entry_id:
        entry.id = entry_id
    db.add(entry)
    return entry


def entries(db: Session, shop_id: str, *, customer_id: str | None = None,
            supplier_id: str | None = None) -> list[LedgerOut]:
    rows = db.scalars(select(LedgerEntry).where(LedgerEntry.shop_id == shop_id, _party_filter(customer_id, supplier_id))
                      .order_by(LedgerEntry.occurred_at, LedgerEntry.created_at))
    running, result = 0, []
    for row in rows:
        running += row.delta_paisa
        result.append(LedgerOut(id=row.id, source_type=row.source_type, source_id=row.source_id,
                                description=row.description, delta_paisa=row.delta_paisa,
                                balance_paisa=running, occurred_at=row.occurred_at))
    return result
