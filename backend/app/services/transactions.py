"""FR-TRANS-02..05: confirmed transactions update items, stock, prices and ledger in one DB transaction.
Records are never deleted; cancellation and correction append reversing entries."""
from collections import defaultdict
from datetime import datetime
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, occurred_at, utcnow
from app.core.validators import PAYMENT_METHODS
from app.models import Product, Transaction, TransactionItem
from app.schemas.business import ItemOut, TransactionIn, TransactionOut
from app.services import inventory, ledger, parties
from app.services.audit import audit
from app.services.context import Ctx


def to_out(t: Transaction, duplicate: bool = False) -> TransactionOut:
    return TransactionOut(
        id=t.id, kind=t.kind, customer_id=t.customer_id, supplier_id=t.supplier_id, party_name=t.party_name,
        total_paisa=t.total_paisa, paid_paisa=t.paid_paisa, due_paisa=t.due_paisa, payment_method=t.payment_method,
        expense_category=t.expense_category, note=t.note, occurred_at=t.occurred_at, source=t.source,
        status=t.status, cancel_reason=t.cancel_reason, corrects_id=t.corrects_id, duplicate=duplicate,
        items=[ItemOut(product_id=i.product_id, quantity=float(i.quantity), unit_price_paisa=i.unit_price_paisa,
                       total_paisa=i.total_paisa) for i in t.items])


def line_total(quantity: Decimal, unit_price: int) -> int:
    return int((quantity * unit_price).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def _validate(data: TransactionIn, source: str) -> tuple[list[tuple[str, Decimal, int, int | None]], int]:
    if data.kind is None:
        raise AppError("ERR-TRANS-001")
    # UNKNOWN exists only on device records created before payment methods were captured (schema v2).
    allowed = PAYMENT_METHODS | ({"UNKNOWN"} if source == "sync" else set())
    if data.payment_method not in allowed:
        raise AppError("ERR-TRANS-015")
    if data.paid_paisa < 0:
        raise AppError("ERR-TRANS-011")
    lines: list[tuple[str, Decimal, int, int | None]] = []
    if data.kind == "expense":
        if data.items or not data.expense_category.strip():
            raise AppError("ERR-TRANS-015")
        if data.expense_amount_paisa <= 0:
            raise AppError("ERR-TRANS-010")
        total = data.expense_amount_paisa
    else:
        if not data.items:
            raise AppError("ERR-TRANS-002")
        for item in data.items:
            qty = inventory.quantity(item.quantity, "ERR-TRANS-008")
            if qty <= 0:
                raise AppError("ERR-TRANS-008")
            if item.unit_price_paisa < 0:
                raise AppError("ERR-TRANS-009")
            if item.selling_price_paisa is not None and (data.kind != "purchase" or item.selling_price_paisa <= 0):
                raise AppError("ERR-INV-009")
            lines.append((item.product_id, qty, item.unit_price_paisa, item.selling_price_paisa))
        total = sum(line_total(q, p) for _, q, p, _ in lines)
    if total <= 0:
        raise AppError("ERR-TRANS-010")
    if data.paid_paisa > total:
        raise AppError("ERR-TRANS-012")
    due = total - data.paid_paisa
    if data.kind == "expense" and due > 0:
        raise AppError("ERR-TRANS-015")  # Expenses are paid in full.
    if data.kind == "sale" and data.supplier_id:
        raise AppError("ERR-TRANS-015")
    if data.kind == "sale" and due > 0 and not data.customer_id:
        raise AppError("ERR-TRANS-004")  # Credit sales need a customer.
    if data.kind == "purchase" and (not data.supplier_id or data.customer_id):
        raise AppError("ERR-TRANS-015")
    if data.kind == "expense" and (data.customer_id or data.supplier_id):
        raise AppError("ERR-TRANS-015")
    return lines, total


def _same(existing: Transaction, data: TransactionIn, lines: list[tuple[str, Decimal, int, int | None]],
          total: int) -> bool:
    if [(i.product_id, i.quantity, i.unit_price_paisa) for i in existing.items] != [line[:3] for line in lines]:
        return False
    return (existing.kind, existing.customer_id, existing.supplier_id, existing.total_paisa, existing.paid_paisa) == (
        data.kind, data.customer_id, data.supplier_id, total, data.paid_paisa)


def create(db: Session, ctx: Ctx, data: TransactionIn, *, source: str = "manual", invoice_id: str | None = None,
           corrects_id: str | None = None) -> tuple[Transaction, bool]:
    lines, total = _validate(data, source)
    if data.id:
        existing = db.get(Transaction, data.id)
        if existing is not None:
            if existing.shop_id != ctx.shop_id:
                raise AppError("ERR-SEC-004", 403)
            if not _same(existing, data, lines, total):
                raise AppError("ERR-TRANS-020", 409)
            return existing, True  # Replay of an already recorded transaction (FR-SYNC-04).
    at = occurred_at(data.occurred_at, "ERR-TRANS-014")
    party_name = None
    if data.customer_id:
        customer = parties.get_customer(db, ctx, data.customer_id, lock=True)
        if not customer.active:
            raise AppError("ERR-TRANS-005", 404)
        party_name = customer.name
    if data.supplier_id:
        supplier = parties.get_supplier(db, ctx, data.supplier_id, lock=True)
        if not supplier.active:
            raise AppError("ERR-SUP-007", 404)
        party_name = supplier.name

    # Lock products in a stable order so concurrent sales cannot both pass the stock check.
    products: dict[str, Product] = {}
    for product_id in sorted({line[0] for line in lines}):
        product = inventory.get_product(db, ctx, product_id, "ERR-TRANS-003", lock=True)
        if not product.active:
            raise AppError("ERR-TRANS-003", 404)
        products[product_id] = product
    if data.kind == "sale":
        needed: dict[str, Decimal] = defaultdict(Decimal)
        for product_id, qty, _, _ in lines:
            needed[product_id] += qty
        for product_id, qty in needed.items():
            if inventory.stock(db, ctx.shop_id, product_id) < qty:
                raise AppError("ERR-TRANS-019", 409)

    note = data.note.strip()[:500]
    transaction = Transaction(
        shop_id=ctx.shop_id, kind=data.kind, customer_id=data.customer_id, supplier_id=data.supplier_id,
        party_name=party_name, total_paisa=total, paid_paisa=data.paid_paisa, due_paisa=total - data.paid_paisa,
        payment_method=data.payment_method, expense_category=data.expense_category.strip()[:50], note=note,
        occurred_at=at, source=source, status="CONFIRMED", corrects_id=corrects_id, invoice_id=invoice_id,
        created_by=ctx.user_id)
    if data.id:
        transaction.id = data.id
    db.add(transaction)
    db.flush()
    for position, (product_id, qty, price, selling) in enumerate(lines):
        db.add(TransactionItem(shop_id=ctx.shop_id, transaction_id=transaction.id, product_id=product_id,
                               position=position, quantity=qty, unit_price_paisa=price,
                               total_paisa=line_total(qty, price)))
        inventory.add_movement(db, ctx, product_id=product_id, change=-qty if data.kind == "sale" else qty,
                               kind=data.kind, reason=data.kind, at=at, transaction_id=transaction.id)
        product = products[product_id]
        if data.kind == "purchase" and selling is not None and (
                product.purchase_price_paisa, product.selling_price_paisa) != (price, selling):
            product.purchase_price_paisa, product.selling_price_paisa = price, selling
            inventory.record_price(db, ctx, product, "purchase", at)
    if transaction.due_paisa > 0:
        ledger.add(db, ctx, customer_id=data.customer_id, supplier_id=data.supplier_id,
                   delta=transaction.due_paisa, source_type="transaction", source_id=transaction.id,
                   description=data.kind, occurred_at=at)
    db.flush()
    db.refresh(transaction)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="create", entity_type="transaction",
          entity_id=transaction.id, kind=data.kind, total_paisa=total, source=source)
    return transaction, False


def get(db: Session, ctx: Ctx, transaction_id: str, lock: bool = False) -> Transaction:
    query = select(Transaction).where(Transaction.id == transaction_id)
    if lock:
        query = query.with_for_update()
    transaction = db.scalar(query)
    if transaction is None:
        raise AppError("ERR-TRANS-017", 404)
    if transaction.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    return transaction


def cancel(db: Session, ctx: Ctx, transaction_id: str, reason: str, at: datetime | None = None) -> Transaction:
    reason = reason.strip()
    if not reason:
        raise AppError("ERR-TRANS-015")
    transaction = get(db, ctx, transaction_id, lock=True)
    if transaction.status == "CANCELLED":
        return transaction  # Idempotent.
    when = occurred_at(at, "ERR-TRANS-014")
    for item in sorted(transaction.items, key=lambda i: i.product_id):
        inventory.get_product(db, ctx, item.product_id, lock=True)
        reverse = item.quantity if transaction.kind == "sale" else -item.quantity
        if inventory.stock(db, ctx.shop_id, item.product_id) + reverse < 0:
            raise AppError("ERR-TRANS-018", 409)
        inventory.add_movement(db, ctx, product_id=item.product_id, change=reverse, kind="cancellation",
                               reason=f"Cancellation: {reason}"[:255], at=when, transaction_id=transaction.id)
    if transaction.due_paisa > 0:
        party = {"customer_id": transaction.customer_id, "supplier_id": transaction.supplier_id}
        # Reversing more than the open balance would invent a refund/credit rule the SRS does not define.
        if ledger.balance(db, ctx.shop_id, **party) < transaction.due_paisa:
            raise AppError("ERR-TRANS-018", 409)
        ledger.add(db, ctx, **party, delta=-transaction.due_paisa, source_type="cancellation",
                   source_id=transaction.id, description=f"Transaction cancellation: {reason}"[:255], occurred_at=when)
    transaction.status, transaction.cancelled_at, transaction.cancel_reason = "CANCELLED", utcnow(), reason[:255]
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="cancel", entity_type="transaction",
          entity_id=transaction.id, reason=reason)
    return transaction


def correct(db: Session, ctx: Ctx, transaction_id: str, reason: str, data: TransactionIn) -> Transaction:
    """FR-TRANS-05: cancel the original and record the corrected version, linked by corrects_id."""
    if not reason.strip():
        raise AppError("ERR-TRANS-015")
    original = get(db, ctx, transaction_id)
    if original.status == "CANCELLED" or data.kind != original.kind:
        raise AppError("ERR-TRANS-018", 409)
    if data.id == original.id:
        raise AppError("ERR-TRANS-020", 409)
    cancel(db, ctx, transaction_id, f"Corrected: {reason}")
    data = data.model_copy(update={"occurred_at": data.occurred_at or as_utc(original.occurred_at)})
    corrected, _ = create(db, ctx, data, source=original.source, corrects_id=original.id)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="correct", entity_type="transaction",
          entity_id=original.id, corrected_by=corrected.id, reason=reason.strip())
    return corrected


def list_transactions(db: Session, ctx: Ctx, *, kind: str | None = None, status: str | None = None,
                      customer_id: str | None = None, supplier_id: str | None = None,
                      start: datetime | None = None, end: datetime | None = None,
                      limit: int = 100, offset: int = 0) -> list[Transaction]:
    query = select(Transaction).where(Transaction.shop_id == ctx.shop_id)
    for column, value in ((Transaction.kind, kind), (Transaction.status, status),
                          (Transaction.customer_id, customer_id), (Transaction.supplier_id, supplier_id)):
        if value:
            query = query.where(column == value)
    if start:
        query = query.where(Transaction.occurred_at >= start)
    if end:
        query = query.where(Transaction.occurred_at < end)
    return list(db.scalars(query.order_by(Transaction.occurred_at.desc()).limit(min(limit, 500)).offset(offset)))
