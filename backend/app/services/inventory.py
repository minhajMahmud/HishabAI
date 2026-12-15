"""Products, stock and price history (FR-INV-01..06). Stock = sum of `sellable` inventory movements; damaged and
quarantined stock are separate sums of the same ledger and can never be sold."""
from datetime import datetime, timedelta
from decimal import Decimal, InvalidOperation

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, occurred_at, utcnow
from app.core.validators import is_business_name
from app.models import InventoryMovement, PriceHistory, Product, StockCount, Transaction, TransactionItem, User
from app.models.common import new_id
from app.schemas.business import (
    LedgerRowOut,
    MovementOut,
    PriceOut,
    ProductIn,
    ProductOut,
    StockAdjustIn,
    StockMoveIn,
    StockSummaryOut,
)
from app.services.audit import audit
from app.services.context import Ctx

QTY = Decimal("0.001")
DEAD_STOCK_DAYS = 21  # Same rule as the Flutter report calculator.
SELLABLE, DAMAGED, QUARANTINED = "sellable", "damaged", "quarantined"
# Ledger kind of a state move, by destination; None = the stock leaves the shop.
MOVE_KIND = {DAMAGED: "damaged", QUARANTINED: "quarantined", SELLABLE: "restored", None: "written_off"}
Levels = dict[str, Decimal]  # state -> quantity of one product


def quantity(value: Decimal | float | int, error_id: str) -> Decimal:
    try:
        result = Decimal(str(value)).quantize(QTY)
    except (InvalidOperation, ValueError):
        raise AppError(error_id) from None
    if not result.is_finite() or abs(result) >= Decimal("1e11"):
        raise AppError(error_id)
    return result


def get_product(db: Session, ctx: Ctx, product_id: str, error_id: str = "ERR-INV-016", lock: bool = False) -> Product:
    query = select(Product).where(Product.id == product_id)
    if lock:
        query = query.with_for_update()
    product = db.scalar(query)
    if product is None:
        raise AppError(error_id, 404)
    if product.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    return product


def stock(db: Session, shop_id: str, product_id: str, state: str = SELLABLE) -> Decimal:
    total = db.scalar(select(func.coalesce(func.sum(InventoryMovement.quantity_change), 0))
                      .where(InventoryMovement.shop_id == shop_id, InventoryMovement.product_id == product_id,
                             InventoryMovement.state == state))
    return Decimal(str(total or 0)).quantize(QTY)


def stock_levels(db: Session, shop_id: str, product_id: str | None = None) -> dict[str, Levels]:
    """Quantity per product and state."""
    query = select(InventoryMovement.product_id, InventoryMovement.state, func.sum(InventoryMovement.quantity_change))
    query = query.where(InventoryMovement.shop_id == shop_id)
    if product_id:
        query = query.where(InventoryMovement.product_id == product_id)
    levels: dict[str, Levels] = {}
    for pid, state, total in db.execute(query.group_by(InventoryMovement.product_id, InventoryMovement.state)):
        levels.setdefault(pid, {})[state] = Decimal(str(total)).quantize(QTY)
    return levels


def last_sales(db: Session, shop_id: str) -> dict[str, datetime]:
    rows = db.execute(
        select(TransactionItem.product_id, func.max(Transaction.occurred_at))
        .join(Transaction, Transaction.id == TransactionItem.transaction_id)
        .where(Transaction.shop_id == shop_id, Transaction.kind == "sale", Transaction.status == "CONFIRMED")
        .group_by(TransactionItem.product_id))
    return {pid: as_utc(at) for pid, at in rows}


def status_of(product: Product, on_hand: Decimal, last_sale: datetime | None, now: datetime) -> str:
    if on_hand <= 0:
        return "out_of_stock"
    if on_hand <= product.minimum_stock:
        return "low"
    reference = last_sale or as_utc(product.created_at)
    if now - reference >= timedelta(days=DEAD_STOCK_DAYS):
        return "dead"
    return "normal"


def product_out(product: Product, levels: Levels, last_sale: datetime | None, now: datetime) -> ProductOut:
    on_hand = levels.get(SELLABLE, Decimal(0))
    return ProductOut(id=product.id, name=product.name, category=product.category, unit=product.unit,
                      purchase_price_paisa=product.purchase_price_paisa,
                      selling_price_paisa=product.selling_price_paisa, minimum_stock=float(product.minimum_stock),
                      stock=float(on_hand), damaged=float(levels.get(DAMAGED, 0)),
                      quarantined=float(levels.get(QUARANTINED, 0)), status=status_of(product, on_hand, last_sale, now),
                      last_sold_at=last_sale, active=product.active, created_at=product.created_at)


# Sort key and whether it runs high to low. The name breaks ties, so pages never overlap.
PRODUCT_SORT = {
    "name": (lambda p: 0, False),
    "stock_low": (lambda p: p.stock, False),
    "stock_high": (lambda p: p.stock, True),
    "value": (lambda p: p.stock * p.purchase_price_paisa, True),
}


def list_products(db: Session, ctx: Ctx, q: str | None, include_inactive: bool, status: str | None = None,
                  category: str | None = None, held: bool = False, sort: str = "name", limit: int | None = None,
                  offset: int = 0) -> list[ProductOut]:
    query = select(Product).where(Product.shop_id == ctx.shop_id)
    if q and q.strip():
        query = query.where(Product.name.ilike(f"%{q.strip()}%") | Product.category.ilike(f"%{q.strip()}%"))
    if category:
        query = query.where(Product.category == category)
    if not include_inactive:
        query = query.where(Product.active.is_(True))
    levels, sales, now = stock_levels(db, ctx.shop_id), last_sales(db, ctx.shop_id), utcnow()
    result = [product_out(p, levels.get(p.id, {}), sales.get(p.id), now)
              for p in db.scalars(query.order_by(Product.name, Product.id))]
    result = [p for p in result if (status is None or p.status == status) and (not held or p.damaged or p.quarantined)]
    key, descending = PRODUCT_SORT[sort]
    result.sort(key=key, reverse=descending)  # Stable, also in reverse: equal rows stay in name order.
    return result[offset:None if limit is None else offset + limit]


def one_product(db: Session, ctx: Ctx, product_id: str) -> ProductOut:
    product = get_product(db, ctx, product_id)
    levels = stock_levels(db, ctx.shop_id, product.id).get(product.id, {})
    return product_out(product, levels, last_sales(db, ctx.shop_id).get(product.id), utcnow())


def _add_movement(db: Session, ctx: Ctx, *, product_id: str, change: Decimal, kind: str, reason: str,
                  at: datetime, transaction_id: str | None = None, note: str = "",
                  movement_id: str | None = None, state: str = SELLABLE,
                  reference: tuple[str, str] | None = None) -> InventoryMovement:
    """The only writer of the ledger. The caller holds the product lock, so `before` cannot go stale."""
    before = stock(db, ctx.shop_id, product_id, state)
    movement = InventoryMovement(shop_id=ctx.shop_id, product_id=product_id, transaction_id=transaction_id,
                                 quantity_change=change, kind=kind, reason=reason, note=note, occurred_at=at,
                                 created_by=ctx.user_id, state=state, before_quantity=before,
                                 after_quantity=before + change, reference_type=reference[0] if reference else None,
                                 reference_id=reference[1] if reference else None)
    if movement_id:
        movement.id = movement_id
    db.add(movement)
    return movement


def record_price(db: Session, ctx: Ctx, product: Product, source: str, at: datetime) -> None:
    db.add(PriceHistory(shop_id=ctx.shop_id, product_id=product.id, purchase_price_paisa=product.purchase_price_paisa,
                        selling_price_paisa=product.selling_price_paisa, effective_at=at, source=source))


def save_product(db: Session, ctx: Ctx, data: ProductIn) -> Product:
    name, category, unit = data.name.strip(), data.category.strip(), data.unit.strip()
    if not name:
        raise AppError("ERR-INV-001")
    if not is_business_name(name):
        raise AppError("ERR-INV-002")
    if not category:
        raise AppError("ERR-INV-004")
    if not unit:
        raise AppError("ERR-INV-005")
    if data.purchase_price_paisa < 0:
        raise AppError("ERR-INV-007")
    # AMB-20: selling price must be > 0 (error matrix ERR-INV-009 is the business rule).
    if data.selling_price_paisa <= 0:
        raise AppError("ERR-INV-009")
    minimum, opening = quantity(data.minimum_stock, "ERR-INV-011"), quantity(data.opening_stock, "ERR-INV-013")
    if minimum < 0:
        raise AppError("ERR-INV-011")
    if opening < 0:
        raise AppError("ERR-INV-013")
    existing = db.get(Product, data.id) if data.id else None
    if existing is not None and existing.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    key = name.casefold()
    if db.scalar(select(Product.id).where(Product.shop_id == ctx.shop_id, Product.name_key == key,
                                          Product.id != (data.id or ""))):
        raise AppError("ERR-INV-003", 409)
    now = utcnow()
    values = dict(name=name, name_key=key, category=category, unit=unit,
                  purchase_price_paisa=data.purchase_price_paisa, selling_price_paisa=data.selling_price_paisa,
                  minimum_stock=minimum, active=data.active)
    if existing is None:
        product = Product(shop_id=ctx.shop_id, **values)
        if data.id:
            product.id = data.id
        db.add(product)
        db.flush()
        record_price(db, ctx, product, "product_update", now)
        if opening > 0:
            _add_movement(db, ctx, product_id=product.id, change=opening, kind="opening", reason="Opening stock", at=now)
        audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="create", entity_type="product",
              entity_id=product.id, opening_stock=str(opening))
        return product
    price_changed = (existing.purchase_price_paisa, existing.selling_price_paisa) != (
        data.purchase_price_paisa, data.selling_price_paisa)
    for k, v in values.items():
        setattr(existing, k, v)
    if price_changed:
        record_price(db, ctx, existing, "product_update", now)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="update", entity_type="product", entity_id=existing.id)
    return existing


def adjust_stock(db: Session, ctx: Ctx, data: StockAdjustIn) -> tuple[InventoryMovement, bool]:
    """FR-INV-05: adjustment with a mandatory reason; idempotent by movement id."""
    if data.id:
        previous = db.get(InventoryMovement, data.id)
        if previous is not None:
            if previous.shop_id != ctx.shop_id or previous.product_id != data.product_id:
                raise AppError("ERR-SEC-004", 403)
            return previous, True
    if not data.reason.strip():
        raise AppError("ERR-INV-014")
    if (data.actual_stock is None) == (data.quantity_change is None):
        raise AppError("ERR-INV-013")
    product = get_product(db, ctx, data.product_id, lock=True)
    current = stock(db, ctx.shop_id, product.id)
    if data.actual_stock is not None:
        target = quantity(data.actual_stock, "ERR-INV-013")
        change = target - current
    else:
        change = quantity(data.quantity_change, "ERR-INV-013")
    if change == 0:
        raise AppError("ERR-INV-013")
    if current + change < 0:
        raise AppError("ERR-INV-015", 409)
    movement = _add_movement(db, ctx, product_id=product.id, change=change, kind="adjustment",
                             reason=data.reason.strip()[:255], note=data.note.strip()[:500],
                             at=occurred_at(data.occurred_at, "ERR-INV-013"), movement_id=data.id)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="adjust_stock", entity_type="product",
          entity_id=product.id, change=str(change), reason=data.reason.strip())
    return movement, False


def move_stock(db: Session, ctx: Ctx, data: StockMoveIn) -> bool:
    """Move stock between states, or out of the shop (to_state None = written off). One row out and one row in under
    one reference, so nothing appears or disappears unexplained. Returns True for a replay of the same id."""
    reason, note = data.reason.strip()[:255], data.note.strip()[:500]
    if not reason:
        raise AppError("ERR-INV-014")
    if data.from_state == data.to_state:
        raise AppError("ERR-INV-021")
    amount = quantity(data.quantity, "ERR-INV-013")
    if amount <= 0:
        raise AppError("ERR-INV-013")
    product = get_product(db, ctx, data.product_id, lock=True)
    # Checked under the lock, so a retry that overlaps the first request cannot move the stock twice.
    previous = db.get(InventoryMovement, data.id) if data.id else None
    if previous is not None:
        if previous.shop_id != ctx.shop_id:
            raise AppError("ERR-SEC-004", 403)
        if (previous.product_id, previous.state, previous.quantity_change, previous.kind) != (
                product.id, data.from_state, -amount, MOVE_KIND[data.to_state]):
            raise AppError("ERR-INV-029", 409)
        return True
    if stock(db, ctx.shop_id, product.id, data.from_state) < amount:
        raise AppError("ERR-INV-020", 409)
    move_id, now = data.id or new_id(), utcnow()
    common = dict(product_id=product.id, kind=MOVE_KIND[data.to_state], reason=reason, note=note, at=now,
                  reference=("state_move", move_id))
    _add_movement(db, ctx, change=-amount, state=data.from_state, movement_id=move_id, **common)
    if data.to_state is not None:
        _add_movement(db, ctx, change=amount, state=data.to_state, **common)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="move_stock", entity_type="product",
          entity_id=product.id, quantity=str(amount), from_state=data.from_state,
          to_state=data.to_state or "written_off", reason=reason)
    return False


def _movement_fields(m: InventoryMovement) -> dict:
    def number(value: Decimal | None) -> float | None:
        return None if value is None else float(value)

    return dict(id=m.id, product_id=m.product_id, transaction_id=m.transaction_id,
                quantity_change=float(m.quantity_change), kind=m.kind, reason=m.reason, note=m.note,
                occurred_at=m.occurred_at, state=m.state, before_quantity=number(m.before_quantity),
                after_quantity=number(m.after_quantity), reference_type=m.reference_type, reference_id=m.reference_id)


def movement_out(m: InventoryMovement) -> MovementOut:
    return MovementOut(**_movement_fields(m))


def stock_ledger(db: Session, ctx: Ctx, *, product_id: str | None = None, category: str | None = None,
                 state: str | None = None, kind: str | None = None, transaction_id: str | None = None,
                 q: str | None = None, start: datetime | None = None, end: datetime | None = None, limit: int = 50,
                 offset: int = 0) -> list[LedgerRowOut]:
    """Shop-wide movement history, newest first, with the product and the person who recorded each row."""
    query = (select(InventoryMovement, Product, User.full_name)
             .join(Product, Product.id == InventoryMovement.product_id)
             .join(User, User.id == InventoryMovement.created_by)
             .where(InventoryMovement.shop_id == ctx.shop_id))
    for column, value in ((InventoryMovement.product_id, product_id), (Product.category, category),
                          (InventoryMovement.state, state), (InventoryMovement.kind, kind),
                          (InventoryMovement.transaction_id, transaction_id)):
        if value:
            query = query.where(column == value)
    if q and q.strip():
        query = query.where(Product.name.ilike(f"%{q.strip()}%") | Product.category.ilike(f"%{q.strip()}%"))
    if start:
        query = query.where(InventoryMovement.occurred_at >= as_utc(start))
    if end:
        query = query.where(InventoryMovement.occurred_at < as_utc(end))
    rows = db.execute(query.order_by(InventoryMovement.occurred_at.desc(), InventoryMovement.created_at.desc(),
                                     InventoryMovement.id).limit(limit).offset(offset))
    return [LedgerRowOut(**_movement_fields(m), product_name=p.name, unit=p.unit, performed_by=name)
            for m, p, name in rows]


def summary(db: Session, ctx: Ctx) -> StockSummaryOut:
    """Products are counted, not units: adding kilograms to pieces would mean nothing. Values are at purchase price."""
    everything = list_products(db, ctx, None, True)
    active = [p for p in everything if p.active]

    def value(field: str) -> int:
        return int(sum(round(getattr(p, field) * p.purchase_price_paisa) for p in everything))

    open_count = db.scalar(select(StockCount.id).where(StockCount.shop_id == ctx.shop_id,
                                                       StockCount.status.in_(("counting", "submitted"))))
    return StockSummaryOut(
        products=len(active), low=sum(p.status == "low" for p in active),
        out_of_stock=sum(p.status == "out_of_stock" for p in active),
        damaged=sum(p.damaged > 0 for p in everything), quarantined=sum(p.quarantined > 0 for p in everything),
        sellable_value_paisa=value("stock"), damaged_value_paisa=value("damaged"),
        quarantined_value_paisa=value("quarantined"), open_count_id=open_count)


def movements(db: Session, ctx: Ctx, product_id: str) -> list[MovementOut]:
    get_product(db, ctx, product_id)
    rows = db.scalars(select(InventoryMovement).where(InventoryMovement.shop_id == ctx.shop_id,
                                                      InventoryMovement.product_id == product_id)
                      .order_by(InventoryMovement.occurred_at.desc(), InventoryMovement.created_at.desc()))
    return [movement_out(m) for m in rows]


def price_history(db: Session, ctx: Ctx, product_id: str) -> list[PriceOut]:
    get_product(db, ctx, product_id)
    rows = db.scalars(select(PriceHistory).where(PriceHistory.shop_id == ctx.shop_id,
                                                 PriceHistory.product_id == product_id)
                      .order_by(PriceHistory.effective_at.desc()))
    return [PriceOut(purchase_price_paisa=r.purchase_price_paisa, selling_price_paisa=r.selling_price_paisa,
                     effective_at=r.effective_at, source=r.source) for r in rows]


add_movement = _add_movement
