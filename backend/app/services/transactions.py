"""FR-TRANS-02..05: confirmed transactions update items, stock, prices and ledger in one DB transaction.
Records are never deleted; cancellation and correction append reversing entries."""
from collections import defaultdict
from datetime import datetime
from decimal import ROUND_HALF_UP, Decimal, InvalidOperation

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.core.validators import PAYMENT_METHODS
from app.models import InventoryMovement, Product, Transaction, TransactionItem
from app.schemas.business import MAX_PAISA, ItemOut, ReturnIn, TransactionIn, TransactionOut
from app.services.books import entry_time
from app.services import inventory, ledger, parties
from app.services.audit import audit
from app.services.context import Ctx


def to_out(t: Transaction, duplicate: bool = False) -> TransactionOut:
    return TransactionOut(
        id=t.id, kind=t.kind, customer_id=t.customer_id, supplier_id=t.supplier_id, party_name=t.party_name,
        total_paisa=t.total_paisa, paid_paisa=t.paid_paisa, due_paisa=t.due_paisa, payment_method=t.payment_method,
        discount_paisa=t.discount_paisa or 0, tax_paisa=t.tax_paisa or 0, charges_paisa=t.charges_paisa or 0,
        expense_category=t.expense_category, note=t.note, occurred_at=t.occurred_at, source=t.source,
        status=t.status, cancel_reason=t.cancel_reason, corrects_id=t.corrects_id, returns_id=t.returns_id,
        duplicate=duplicate,
        items=[ItemOut(product_id=i.product_id, quantity=float(i.quantity), unit_price_paisa=i.unit_price_paisa,
                       total_paisa=i.total_paisa,
                       entered_quantity=None if i.entered_quantity is None else float(i.entered_quantity),
                       entered_unit=i.entered_unit or "",
                       unit_factor=None if i.unit_factor is None else float(i.unit_factor),
                       entered_price_paisa=i.entered_price_paisa) for i in t.items])


RETURN_OF = {"sale": "saleReturn", "purchase": "purchaseReturn"}
# Stock direction per kind (+1 adds stock); returns move stock and the party balance the opposite way.
STOCK_SIGN = {"sale": -1, "purchase": 1, "saleReturn": 1, "purchaseReturn": -1, "expense": 0}
LEDGER_SIGN = {"sale": 1, "purchase": 1, "saleReturn": -1, "purchaseReturn": -1, "expense": 1}


def line_total(quantity: Decimal, unit_price: int) -> int:
    return int((quantity * unit_price).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def _entered(item) -> tuple[Decimal, str, Decimal] | None:
    """The line as typed ("1 বস্তা" x 25 = 25 কেজি). It must agree with the stock quantity; it never changes stock."""
    if item.entered_quantity is None and item.unit_factor is None and not item.entered_unit.strip():
        return None
    if item.entered_quantity is None or item.unit_factor is None or not item.entered_unit.strip():
        raise AppError("ERR-TRANS-008")
    entered = inventory.quantity(item.entered_quantity, "ERR-TRANS-008")
    try:
        factor = Decimal(str(item.unit_factor)).quantize(Decimal("0.000001"))
    except InvalidOperation:
        raise AppError("ERR-TRANS-008") from None
    if entered <= 0 or not factor.is_finite() or factor <= 0 or factor >= Decimal("1e9"):
        raise AppError("ERR-TRANS-008")
    # One rounding step of the stock quantity (0.001) is the most the two may differ.
    if abs(entered * factor - inventory.quantity(item.quantity, "ERR-TRANS-008")) > inventory.QTY:
        raise AppError("ERR-TRANS-008")
    return entered, item.entered_unit.strip(), factor


def item_total(item, qty: Decimal, price: int) -> int:
    """A price per typed unit (৳58 a হালি) is the line's own price: total = typed quantity x it, no drift."""
    if item.entered_price_paisa is None:
        return line_total(qty, price)
    if item.entered_price_paisa < 0 or _entered(item) is None:
        raise AppError("ERR-TRANS-009")
    return line_total(_entered(item)[0], item.entered_price_paisa)


def _whole_only(product: Product, item, qty: Decimal) -> None:
    """Owner rules: eggs never in halves; a হালি only whole unless the owner allows fractions."""
    config = product.unit_config or {}
    if config.get("whole") and qty != qty.to_integral_value():
        raise AppError("ERR-TRANS-023")
    entered = _entered(item)
    unit = inventory.unit_named(product, entered[1]) if entered else None
    if unit and not unit.get("fractional") and entered[0] != entered[0].to_integral_value():
        raise AppError("ERR-TRANS-023")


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
            _entered(item)
            lines.append((item.product_id, qty, item.unit_price_paisa, item.selling_price_paisa))
        total = sum(item_total(item, q, p) for item, (_, q, p, _) in zip(data.items, lines))
    adjustments = (data.discount_paisa, data.tax_paisa, data.charges_paisa)
    if any(a < 0 for a in adjustments):
        raise AppError("ERR-TRANS-010")
    if any(adjustments) and data.kind not in ("purchase", "sale"):
        raise AppError("ERR-TRANS-015")  # memo adjustments: an expense is a single amount
    total += data.tax_paisa + data.charges_paisa - data.discount_paisa
    if total <= 0 or total > MAX_PAISA:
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


def _same(existing: Transaction, data: TransactionIn, total: int, lines) -> bool:
    # Items too: the same total with different lines is a different sale and must not hide behind the replay.
    stored = sorted((i.product_id, Decimal(i.quantity).quantize(inventory.QTY), i.unit_price_paisa)
                    for i in existing.items)
    return (existing.kind, existing.customer_id, existing.supplier_id, existing.total_paisa, existing.paid_paisa,
            stored) == (data.kind, data.customer_id, data.supplier_id, total, data.paid_paisa,
                        sorted((pid, qty, price) for pid, qty, price, _ in lines))


def create(db: Session, ctx: Ctx, data: TransactionIn, *, source: str = "manual", invoice_id: str | None = None,
           corrects_id: str | None = None) -> tuple[Transaction, bool]:
    lines, total = _validate(data, source)
    if data.id:
        existing = db.get(Transaction, data.id)
        if existing is not None:
            if existing.shop_id != ctx.shop_id:
                raise AppError("ERR-SEC-004", 403)
            if not _same(existing, data, total, lines):
                raise AppError("ERR-TRANS-020", 409)
            return existing, True  # Replay of an already recorded transaction (FR-SYNC-04).
    at = entry_time(db, ctx.shop_id, data.occurred_at, "ERR-TRANS-014")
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
            # Turned off = not for sale for now. Buying it again from a supplier puts it back in stock and on sale.
            if data.kind != "purchase":
                raise AppError("ERR-TRANS-024", 409)
            product.active = True
            audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="reactivate", entity_type="product",
                  entity_id=product.id, reason="purchase")
        products[product_id] = product
    # A sale already made offline is a fact: it syncs even if the owner tightened the rule since.
    for item, (product_id, qty, _, _) in zip(data.items, lines) if source != "sync" else ():
        _whole_only(products[product_id], item, qty)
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
        discount_paisa=data.discount_paisa, tax_paisa=data.tax_paisa, charges_paisa=data.charges_paisa,
        payment_method=data.payment_method, expense_category=data.expense_category.strip()[:50], note=note,
        occurred_at=at, source=source, status="CONFIRMED", corrects_id=corrects_id, invoice_id=invoice_id,
        created_by=ctx.user_id)
    if data.id:
        transaction.id = data.id
    db.add(transaction)
    db.flush()
    for position, (product_id, qty, price, selling) in enumerate(lines):
        product = products[product_id]
        entered = _entered(data.items[position])
        entered_quantity, entered_unit, factor = entered or (None, "", None)
        db.add(TransactionItem(shop_id=ctx.shop_id, transaction_id=transaction.id, product_id=product_id,
                               position=position, quantity=qty, unit_price_paisa=price,
                               total_paisa=item_total(data.items[position], qty, price),
                               entered_quantity=entered_quantity, entered_unit=entered_unit, unit_factor=factor,
                               entered_price_paisa=data.items[position].entered_price_paisa))
        change = -qty if data.kind == "sale" else qty
        pack = inventory.pack_named(product, entered_unit)
        inventory.add_movement(db, ctx, product_id=product_id, change=change, kind=data.kind, reason=data.kind,
                               at=at, transaction_id=transaction.id,
                               typed={pack: entered_quantity} if pack else None)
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
    if _returns(db, transaction.id):
        raise AppError("ERR-TRANS-022", 409)
    when = entry_time(db, ctx.shop_id, at, "ERR-TRANS-014")
    # Sealed packs the transaction moved, per product, so the cancellation moves them back.
    moved: dict[str, dict[str, Decimal]] = defaultdict(lambda: defaultdict(Decimal))
    for m in db.scalars(select(InventoryMovement).where(InventoryMovement.transaction_id == transaction.id)):
        for name, n in inventory.movement_packs(inventory.get_product(db, ctx, m.product_id), m).items():
            moved[m.product_id][name] += n
    for item in sorted(transaction.items, key=lambda i: i.product_id):
        product = inventory.get_product(db, ctx, item.product_id, lock=True)
        reverse = -STOCK_SIGN[transaction.kind] * item.quantity
        on_hand = inventory.stock(db, ctx.shop_id, item.product_id)
        if on_hand + reverse < 0:
            raise AppError("ERR-TRANS-018", 409)
        # Packs the sale took go back closed; packs a purchase brought in leave (opening others if they are gone).
        back = moved.pop(item.product_id, {})
        packs = {k: -v for k, v in back.items() if v < 0}
        if any(v > 0 for v in back.values()):
            packs = inventory.pack_plan(product, on_hand, inventory.sealed(db, ctx.shop_id, item.product_id), reverse,
                                        {k: v for k, v in back.items() if v > 0})
        inventory.add_movement(db, ctx, product_id=item.product_id, change=reverse, kind="cancellation",
                               reason=f"Cancellation: {reason}"[:255], at=when, transaction_id=transaction.id,
                               packs=packs)
    if transaction.due_paisa > 0:
        party = {"customer_id": transaction.customer_id, "supplier_id": transaction.supplier_id}
        reverse_due = -LEDGER_SIGN[transaction.kind] * transaction.due_paisa
        # Reversing more than the open balance would invent a refund/credit rule the SRS does not define.
        if ledger.balance(db, ctx.shop_id, **party) + reverse_due < 0:
            raise AppError("ERR-TRANS-018", 409)
        ledger.add(db, ctx, **party, delta=reverse_due, source_type="cancellation",
                   source_id=transaction.id, description=f"Transaction cancellation: {reason}"[:255], occurred_at=when)
    transaction.status, transaction.cancelled_at, transaction.cancel_reason = "CANCELLED", utcnow(), reason[:255]
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="cancel", entity_type="transaction",
          entity_id=transaction.id, reason=reason)
    return transaction


def _returns(db: Session, original_id: str) -> list[Transaction]:
    return list(db.scalars(select(Transaction).where(Transaction.returns_id == original_id,
                                                     Transaction.status == "CONFIRMED")))


def return_(db: Session, ctx: Ctx, original_id: str, data: ReturnIn) -> tuple[Transaction, bool]:
    """Give back part or all of a confirmed sale (stock comes back) or purchase (stock goes out).
    Value uses the original prices, scaled by the original's discount/VAT/charges; never more than is left."""
    reason = data.reason.strip()
    if not reason or not data.items or data.payment_method not in PAYMENT_METHODS:
        raise AppError("ERR-TRANS-015")
    if data.refund_paisa < 0:
        raise AppError("ERR-TRANS-011")
    original = get(db, ctx, original_id, lock=True)  # Lock: two returns of one sale must not both pass.
    if data.id:
        existing = db.get(Transaction, data.id)
        if existing is not None:
            if existing.shop_id != ctx.shop_id:
                raise AppError("ERR-SEC-004", 403)
            if existing.returns_id != original.id or existing.paid_paisa != data.refund_paisa:
                raise AppError("ERR-TRANS-020", 409)
            return existing, True
    if original.status != "CONFIRMED" or original.kind not in RETURN_OF:
        raise AppError("ERR-TRANS-018", 409)
    bought: dict[str, Decimal] = defaultdict(Decimal)
    value_of: dict[str, int] = defaultdict(int)
    for item in original.items:
        bought[item.product_id] += Decimal(item.quantity)
        value_of[item.product_id] += item.total_paisa
    earlier = _returns(db, original.id)
    left = dict(bought)
    for r in earlier:
        for item in r.items:
            left[item.product_id] -= Decimal(item.quantity)
    asked: dict[str, Decimal] = defaultdict(Decimal)
    for item in data.items:
        qty = inventory.quantity(item.quantity, "ERR-TRANS-008")
        if qty <= 0:
            raise AppError("ERR-TRANS-008")
        if item.product_id not in bought:
            raise AppError("ERR-TRANS-021", 409)
        asked[item.product_id] += qty
    if any(qty > left[pid] for pid, qty in asked.items()):
        raise AppError("ERR-TRANS-021", 409)

    lines = []  # (product_id, qty, average unit price) in the original's money
    for pid, qty in sorted(asked.items()):
        lines.append((pid, qty, int((Decimal(value_of[pid]) / bought[pid]).quantize(Decimal(1), ROUND_HALF_UP))))
    items_total = sum(i.total_paisa for i in original.items)
    already = sum(r.total_paisa for r in earlier)
    if all(left[pid] == asked.get(pid, 0) for pid in bought):
        total = original.total_paisa - already  # Last return takes exactly what is left: no rounding drift.
    else:
        exact = sum(Decimal(value_of[pid]) * qty / bought[pid] for pid, qty in asked.items())
        total = int((exact * original.total_paisa / items_total).quantize(Decimal(1), ROUND_HALF_UP))
        total = min(total, original.total_paisa - already)
    if total <= 0:
        raise AppError("ERR-TRANS-010")
    if data.refund_paisa > total:
        raise AppError("ERR-TRANS-012")
    credit = total - data.refund_paisa
    party = {"customer_id": original.customer_id, "supplier_id": original.supplier_id}
    if credit > 0:
        if not (original.customer_id or original.supplier_id):
            raise AppError("ERR-TRANS-004")  # Walk-in sale: the return must be refunded in full.
        if original.customer_id:
            parties.get_customer(db, ctx, original.customer_id, lock=True)
        else:
            parties.get_supplier(db, ctx, original.supplier_id, lock=True)
        # Taking more off than is owed would create shop credit, a rule the SRS does not define: refund it instead.
        if ledger.balance(db, ctx.shop_id, **party) < credit:
            raise AppError("ERR-TRANS-012")
    kind = RETURN_OF[original.kind]
    at = entry_time(db, ctx.shop_id, data.occurred_at, "ERR-TRANS-014")
    for pid, qty, _ in lines:
        inventory.get_product(db, ctx, pid, lock=True)
        if STOCK_SIGN[kind] < 0 and inventory.stock(db, ctx.shop_id, pid) < qty:
            raise AppError("ERR-TRANS-019", 409)
    transaction = Transaction(
        shop_id=ctx.shop_id, kind=kind, customer_id=original.customer_id, supplier_id=original.supplier_id,
        party_name=original.party_name, total_paisa=total, paid_paisa=data.refund_paisa, due_paisa=credit,
        payment_method=data.payment_method, note=reason[:500], occurred_at=at, source="manual",
        status="CONFIRMED", returns_id=original.id, created_by=ctx.user_id)
    if data.id:
        transaction.id = data.id
    db.add(transaction)
    db.flush()
    for position, (pid, qty, price) in enumerate(lines):
        db.add(TransactionItem(shop_id=ctx.shop_id, transaction_id=transaction.id, product_id=pid,
                               position=position, quantity=qty, unit_price_paisa=price,
                               total_paisa=line_total(qty, price)))
        inventory.add_movement(db, ctx, product_id=pid, change=STOCK_SIGN[kind] * qty, kind="return",
                               reason=f"Return: {reason}"[:255], at=at, transaction_id=transaction.id)
    if credit > 0:
        ledger.add(db, ctx, **party, delta=-credit, source_type="transaction", source_id=transaction.id,
                   description=kind, occurred_at=at)
    db.flush()
    db.refresh(transaction)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="return", entity_type="transaction",
          entity_id=transaction.id, returns_id=original.id, total_paisa=total, refund_paisa=data.refund_paisa)
    return transaction, False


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
