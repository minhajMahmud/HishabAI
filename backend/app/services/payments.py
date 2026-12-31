"""FR-PAY-01..07. Payments reduce the balance of the party they are recorded against.
FR-PAY-04 (AMB-02): its title says supplier, its text says customer; recording a payment reduces the
matching party's ledger in both directions, so both readings hold. Still awaiting stakeholder confirmation."""
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.validators import check_payment_method
from app.models import LedgerEntry, Payment
from app.schemas.business import DueAdjustIn, LedgerOut, PaymentIn, PaymentOut
from app.services.books import entry_time
from app.services import ledger, parties
from app.services.audit import audit
from app.services.context import Ctx


def to_out(db: Session, p: Payment, duplicate: bool = False) -> PaymentOut:
    party = {"customer_id": p.customer_id} if p.customer_id else {"supplier_id": p.supplier_id}
    return PaymentOut(id=p.id, direction=p.direction, party_id=p.customer_id or p.supplier_id, party_name=p.party_name,
                      amount_paisa=p.amount_paisa, method=p.method, reference=p.reference, note=p.note,
                      occurred_at=p.occurred_at, balance_after_paisa=ledger.balance(db, p.shop_id, **party),
                      duplicate=duplicate)


def record(db: Session, ctx: Ctx, data: PaymentIn) -> tuple[Payment, bool]:
    customer = data.direction == "customerReceipt"
    if not data.party_id:
        raise AppError("ERR-PAY-001" if customer else "ERR-PAY-002")
    if data.amount_paisa <= 0:
        raise AppError("ERR-PAY-005")
    check_payment_method(data.method, "ERR-PAY-009")
    if data.id:
        existing = db.get(Payment, data.id)
        if existing is not None:
            if existing.shop_id != ctx.shop_id:
                raise AppError("ERR-SEC-004", 403)
            if (existing.direction, existing.customer_id or existing.supplier_id, existing.amount_paisa) != (
                    data.direction, data.party_id, data.amount_paisa):
                raise AppError("ERR-PAY-013", 409)
            return existing, True
    at = entry_time(db, ctx.shop_id, data.occurred_at, "ERR-PAY-008")
    if customer:
        party = parties.get_customer(db, ctx, data.party_id, lock=True)
        key = {"customer_id": party.id}
    else:
        party = parties.get_supplier(db, ctx, data.party_id, lock=True)
        key = {"supplier_id": party.id}
    if data.amount_paisa > ledger.balance(db, ctx.shop_id, **key):
        raise AppError("ERR-PAY-006" if customer else "ERR-PAY-007", 409)
    payment = Payment(shop_id=ctx.shop_id, direction=data.direction, party_name=party.name,
                      amount_paisa=data.amount_paisa, method=data.method, reference=data.reference.strip()[:100],
                      note=data.note.strip()[:500], occurred_at=at, created_by=ctx.user_id, **key)
    if data.id:
        payment.id = data.id
    db.add(payment)
    db.flush()
    ledger.add(db, ctx, **key, delta=-data.amount_paisa, source_type="payment", source_id=payment.id,
               description=data.direction, occurred_at=at)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="create", entity_type="payment", entity_id=payment.id,
          amount_paisa=data.amount_paisa, direction=data.direction)
    return payment, False


def adjust_due(db: Session, ctx: Ctx, data: DueAdjustIn) -> tuple[LedgerEntry, bool]:
    """FR-PAY-07: the owner (the only authorized role) adjusts a due with a mandatory reason; audited."""
    if data.id:
        existing = db.get(LedgerEntry, data.id)
        if existing is not None:
            if existing.shop_id != ctx.shop_id or existing.delta_paisa != data.delta_paisa:
                raise AppError("ERR-PAY-013", 409)
            return existing, True
    if data.delta_paisa == 0:
        raise AppError("ERR-PAY-010")
    if not data.reason.strip():
        raise AppError("ERR-PAY-011")
    if data.party_type == "customer":
        key = {"customer_id": parties.get_customer(db, ctx, data.party_id, lock=True).id}
    else:
        key = {"supplier_id": parties.get_supplier(db, ctx, data.party_id, lock=True).id}
    if ledger.balance(db, ctx.shop_id, **key) + data.delta_paisa < 0:
        raise AppError("ERR-PAY-010", 409)
    entry = ledger.add(db, ctx, **key, delta=data.delta_paisa, source_type="adjustment", source_id=None,
                       description=f"Adjustment: {data.reason.strip()}"[:255],
                       occurred_at=entry_time(db, ctx.shop_id, data.occurred_at, "ERR-PAY-008"), entry_id=data.id)
    db.flush()
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="adjust_due", entity_type=data.party_type,
          entity_id=data.party_id, delta_paisa=data.delta_paisa, reason=data.reason.strip())
    return entry, False


def list_payments(db: Session, ctx: Ctx, *, direction: str | None = None, party_id: str | None = None,
                  start: datetime | None = None, end: datetime | None = None, limit: int = 200) -> list[PaymentOut]:
    query = select(Payment).where(Payment.shop_id == ctx.shop_id)
    if direction:
        query = query.where(Payment.direction == direction)
    if party_id:
        query = query.where((Payment.customer_id == party_id) | (Payment.supplier_id == party_id))
    if start:
        query = query.where(Payment.occurred_at >= start)
    if end:
        query = query.where(Payment.occurred_at < end)
    rows = db.scalars(query.order_by(Payment.occurred_at.desc()).limit(min(limit, 500)))
    return [to_out(db, p) for p in rows]


def ledger_out(entry: LedgerEntry, balance: int) -> LedgerOut:
    return LedgerOut(id=entry.id, source_type=entry.source_type, source_id=entry.source_id,
                     description=entry.description, delta_paisa=entry.delta_paisa, balance_paisa=balance,
                     occurred_at=entry.occurred_at)
