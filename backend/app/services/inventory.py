"""Products, stock and price history (FR-INV-01..06). Stock = sum of inventory movements."""
import base64
import binascii
import json
from collections import defaultdict
from datetime import datetime, timedelta
from decimal import ROUND_CEILING, Decimal, InvalidOperation

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.core.validators import is_business_name, sniff_image
from app.models import InventoryMovement, PriceHistory, Product, Transaction, TransactionItem, User
from app.models.common import new_id
from app.schemas.business import (MovementOut, PackOpenIn, PriceOut, ProductImageOut, ProductIn, ProductOut,
                                  StockAdjustIn, UnitConfig)
from app.services.books import entry_time
from app.services import parties
from app.services.audit import audit
from app.services.context import Ctx

QTY = Decimal("0.001")
MAX_PHOTO_BYTES = 300 * 1024
DEAD_STOCK_DAYS = 21  # Same rule as the Flutter report calculator.


def quantity(value: Decimal | float | int, error_id: str, step: Decimal = QTY) -> Decimal:
    try:
        result = Decimal(str(value)).quantize(step)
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


def stock(db: Session, shop_id: str, product_id: str) -> Decimal:
    total = db.scalar(select(func.coalesce(func.sum(InventoryMovement.quantity_change), 0))
                      .where(InventoryMovement.shop_id == shop_id, InventoryMovement.product_id == product_id))
    return Decimal(str(total or 0)).quantize(QTY)


def stock_levels(db: Session, shop_id: str) -> dict[str, Decimal]:
    rows = db.execute(select(InventoryMovement.product_id, func.sum(InventoryMovement.quantity_change))
                      .where(InventoryMovement.shop_id == shop_id).group_by(InventoryMovement.product_id))
    return {pid: Decimal(str(total)).quantize(QTY) for pid, total in rows}


Packs = dict[str, Decimal]  # pack name -> count (or change); the product's own pack under its pack_unit


def pack_sizes(product: Product) -> Packs:
    """Every pack whose closed count is kept: the product's pack and the owner's sealed units (বস্তা ১০/২৫/৪০)."""
    sizes: Packs = {}
    if product.pack_unit and Decimal(product.pack_quantity or 0) > 0:
        sizes[product.pack_unit] = Decimal(product.pack_quantity)
    for u in (product.unit_config or {}).get("units", []):
        if u.get("sealed") and Decimal(str(u["factor"])) > 0:
            sizes[u["name"]] = Decimal(str(u["factor"]))
    return sizes


def movement_packs(product_or_unit: Product | str, m: InventoryMovement) -> Packs:
    """What one movement did to closed packs."""
    legacy = product_or_unit if isinstance(product_or_unit, str) else product_or_unit.pack_unit
    moved: Packs = {k: Decimal(v) for k, v in json.loads(m.unit_packs).items()} if m.unit_packs else {}
    if m.pack_change and legacy:
        moved[legacy] = moved.get(legacy, Decimal(0)) + Decimal(m.pack_change)
    return moved


def _counts(db: Session, shop_id: str, product_id: str | None = None) -> dict[str, Packs]:
    query = (select(InventoryMovement, Product.pack_unit).join(Product, Product.id == InventoryMovement.product_id)
             .where(InventoryMovement.shop_id == shop_id,
                    (InventoryMovement.pack_change != 0) | (InventoryMovement.unit_packs != "")))
    if product_id:
        query = query.where(InventoryMovement.product_id == product_id)
    totals: dict[str, Packs] = defaultdict(lambda: defaultdict(Decimal))
    for m, legacy in db.execute(query):
        for name, n in movement_packs(legacy or "", m).items():
            totals[m.product_id][name] += n
    return totals


def sealed(db: Session, shop_id: str, product_id: str) -> Packs:
    """Raw sums of pack changes, per pack name (may be stale: see on_hand_packs)."""
    return dict(_counts(db, shop_id, product_id).get(product_id, {}))


def sealed_levels(db: Session, shop_id: str) -> dict[str, Packs]:
    return {pid: dict(c) for pid, c in _counts(db, shop_id).items()}


def on_hand_packs(product: Product, on_hand: Decimal, counts: Packs) -> Packs:
    """Closed packs that can really be there: together never more than the stock (a size changed later, a count).
    Bigger packs are kept first."""
    left, result = on_hand, {}
    for name, size in sorted(pack_sizes(product).items(), key=lambda kv: -kv[1]):
        n = max(Decimal(0), min(counts.get(name, Decimal(0)),
                                (left / size).to_integral_value(rounding="ROUND_FLOOR")))
        if n:
            result[name] = n
            left -= n * size
    return result


def pack_named(product: Product, unit: str) -> str | None:
    """The pack name a typed unit refers to (by name or Bangla name), when its count is kept."""
    key = unit.strip().casefold()
    if not key:
        return None
    if product.pack_unit and key == product.pack_unit.casefold() and product.pack_unit in pack_sizes(product):
        return product.pack_unit
    u = unit_named(product, unit)
    return u["name"] if u and u.get("sealed") else None


def pack_plan(product: Product, on_hand: Decimal, counts: Packs, change: Decimal,
              typed: Packs | None = None) -> Packs:
    """Closed-pack changes for a stock change. Stock is one number; this only says how much of it is still closed.
    In: packs typed as packs stay closed. Out: packs typed as packs leave closed; the rest comes from loose,
    and when loose runs short whole packs are opened, smallest first (an implicit 'open pack')."""
    sizes, typed = pack_sizes(product), {k: v for k, v in (typed or {}).items() if k in pack_sizes(product)}
    whole = {k: v.to_integral_value(rounding="ROUND_FLOOR") for k, v in typed.items()}
    if change > 0:
        return {k: v for k, v in whole.items() if v}
    closed = on_hand_packs(product, on_hand, counts)
    plan = {k: -min(v, closed.get(k, Decimal(0))) for k, v in whole.items()}
    need = -change + sum(n * sizes[k] for k, n in plan.items())
    loose = on_hand - sum(n * sizes[k] for k, n in closed.items())
    for name, size in sorted(sizes.items(), key=lambda kv: kv[1]):
        while need > loose and closed.get(name, 0) + plan.get(name, 0) > 0:
            plan[name] = plan.get(name, Decimal(0)) - 1
            loose += size
    return {k: v for k, v in plan.items() if v}


def _store_packs(product: Product, movement: InventoryMovement, plan: Packs) -> None:
    legacy = product.pack_unit if product.pack_unit in pack_sizes(product) else None
    movement.pack_change = plan.get(legacy, Decimal(0)) if legacy else Decimal(0)
    rest = {k: str(v) for k, v in plan.items() if k != legacy and v}
    movement.unit_packs = json.dumps(rest, ensure_ascii=False, sort_keys=True) if rest else ""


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


def product_out(product: Product, on_hand: Decimal, last_sale: datetime | None, now: datetime,
                packs: Packs | None = None) -> ProductOut:
    closed = on_hand_packs(product, on_hand, packs or {})
    return ProductOut(id=product.id, name=product.name, category=product.category, unit=product.unit,
                      purchase_price_paisa=product.purchase_price_paisa,
                      selling_price_paisa=product.selling_price_paisa, minimum_stock=float(product.minimum_stock),
                      stock=float(on_hand), status=status_of(product, on_hand, last_sale, now),
                      last_sold_at=last_sale, active=product.active, created_at=product.created_at,
                      supplier_id=product.supplier_id, image_id=product.image_id,
                      sealed_packs=float(closed.pop(product.pack_unit, 0)) if product.pack_unit else 0,
                      sealed_units={k: float(v) for k, v in closed.items()}, **variant_fields(product))


def variant_fields(product: Product) -> dict:
    return dict(base_name=product.base_name or "", variant=product.variant or "", brand=product.brand or "",
                pack_unit=product.pack_unit or "", pack_quantity=float(product.pack_quantity or 0),
                pack_selling_price_paisa=product.pack_selling_price_paisa or 0,
                unit_config=product.unit_config or {})


def unit_named(product: Product, name: str) -> dict | None:
    """The owner-defined unit typed on a bill line (by its name or Bangla name), or None."""
    key = name.strip().casefold()
    for u in (product.unit_config or {}).get("units", []):
        if key and key in (u["name"].casefold(), (u.get("name_bn") or "").casefold()):
            return u
    return None


def _unit_config(data: UnitConfig, unit: str, pack_unit: str) -> dict:
    """Unit names are unique per product (the stock unit and pack included); every size is > 0."""
    taken = {unit.casefold(), pack_unit.casefold()} - {""}
    units = []
    for u in data.units:
        names = {n.strip().casefold() for n in (u.name, u.name_bn) if n.strip()}
        factor = quantity(u.factor, "ERR-INV-018", Decimal("0.000001"))
        if not u.name.strip() or names & taken or factor <= 0 or factor >= Decimal("1e9") or u.price_paisa < 0:
            raise AppError("ERR-INV-018")
        taken |= names
        units.append(u.model_dump(mode="json") | {"name": u.name.strip(), "name_bn": u.name_bn.strip(),
                                                  "of": u.of.strip(), "factor": str(factor)})
    for name in (data.display_unit, data.default_sale_unit, data.default_purchase_unit):
        if name.strip() and name.strip().casefold() not in taken:
            raise AppError("ERR-INV-018")
    return data.model_dump(mode="json") | {"units": units}


def list_products(db: Session, ctx: Ctx, q: str | None, include_inactive: bool,
                  status: str | None = None) -> list[ProductOut]:
    query = select(Product).where(Product.shop_id == ctx.shop_id)
    if q and q.strip():
        query = query.where(Product.name.ilike(f"%{q.strip()}%") | Product.category.ilike(f"%{q.strip()}%"))
    if not include_inactive:
        query = query.where(Product.active.is_(True))
    levels, sales, now = stock_levels(db, ctx.shop_id), last_sales(db, ctx.shop_id), utcnow()
    packs = sealed_levels(db, ctx.shop_id)
    result = [product_out(p, levels.get(p.id, Decimal(0)), sales.get(p.id), now, packs.get(p.id))
              for p in db.scalars(query.order_by(Product.name))]
    return [p for p in result if status is None or p.status == status]


def one_product(db: Session, ctx: Ctx, product_id: str) -> ProductOut:
    product = get_product(db, ctx, product_id)
    return product_out(product, stock(db, ctx.shop_id, product.id), last_sales(db, ctx.shop_id).get(product.id), utcnow(),
                       sealed(db, ctx.shop_id, product.id))


def _add_movement(db: Session, ctx: Ctx, *, product_id: str, change: Decimal, kind: str, reason: str,
                  at: datetime, transaction_id: str | None = None, note: str = "",
                  movement_id: str | None = None, packs: Packs | None = None,
                  typed: Packs | None = None) -> InventoryMovement:
    """packs: the closed-pack changes; None = work them out from the stock change and the packs [typed]
    (caller holds the product lock)."""
    product = db.get(Product, product_id)
    if packs is None:
        packs = pack_plan(product, stock(db, ctx.shop_id, product_id), sealed(db, ctx.shop_id, product_id), change,
                          typed)
    movement = InventoryMovement(shop_id=ctx.shop_id, product_id=product_id, transaction_id=transaction_id,
                                 quantity_change=change, kind=kind, reason=reason, note=note, occurred_at=at,
                                 created_by=ctx.user_id)
    _store_packs(product, movement, packs)
    if movement_id:
        movement.id = movement_id
    db.add(movement)
    return movement


def record_price(db: Session, ctx: Ctx, product: Product, source: str, at: datetime) -> None:
    db.add(PriceHistory(shop_id=ctx.shop_id, product_id=product.id, purchase_price_paisa=product.purchase_price_paisa,
                        selling_price_paisa=product.selling_price_paisa, effective_at=at, source=source))


def _photo(encoded: str) -> bytes:
    try:
        data = base64.b64decode(encoded, validate=True)
    except (binascii.Error, ValueError):
        raise AppError("ERR-INV-017") from None
    if len(data) > MAX_PHOTO_BYTES or sniff_image(data) is None:
        raise AppError("ERR-INV-017")
    return data


def product_image(db: Session, ctx: Ctx, product_id: str) -> ProductImageOut:
    product = get_product(db, ctx, product_id)
    if product.image is None:
        raise AppError("ERR-API-404", 404)
    return ProductImageOut(image_id=product.image_id, image=base64.b64encode(product.image).decode())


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
    if "supplier_id" in data.model_fields_set:
        values["supplier_id"] = parties.get_supplier(db, ctx, data.supplier_id).id if data.supplier_id else None
    for field in ("base_name", "variant", "brand"):
        if field in data.model_fields_set:
            values[field] = getattr(data, field).strip()
    if {"pack_unit", "pack_quantity"} & data.model_fields_set:
        pack_quantity = quantity(data.pack_quantity, "ERR-INV-011")
        # A pack needs both its name and its size; half a pack definition is dropped, not guessed.
        has_pack = bool(data.pack_unit.strip()) and pack_quantity > 0
        values["pack_unit"] = data.pack_unit.strip() if has_pack else ""
        values["pack_quantity"] = pack_quantity if has_pack else Decimal(0)
        values["pack_selling_price_paisa"] = data.pack_selling_price_paisa if has_pack else 0
    if data.pack_selling_price_paisa < 0:
        raise AppError("ERR-INV-009")
    if data.unit_config is not None:
        values["unit_config"] = _unit_config(data.unit_config, unit, values.get(
            "pack_unit", existing.pack_unit if existing is not None else ""))
    if "image" in data.model_fields_set:
        values["image"] = _photo(data.image) if data.image else None
        values["image_id"] = (data.image_id or new_id()) if data.image else None
    if existing is None:
        product = Product(shop_id=ctx.shop_id, **values)
        if data.id:
            product.id = data.id
        db.add(product)
        db.flush()
        record_price(db, ctx, product, "product_update", now)
        if opening > 0:
            _add_movement(db, ctx, product_id=product.id, change=opening, kind="opening", reason="Opening stock", at=now,
                          typed=_opening_packs(product, data.opening_packs, opening))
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
    typed = None
    if data.entered_unit.strip() or data.entered_quantity is not None:
        # "+4 বস্তা ২৫": those 4 stay closed. It must agree with the change, as on a bill line.
        name = pack_named(product, data.entered_unit)
        entered = quantity(data.entered_quantity or 0, "ERR-INV-013")
        if not name or entered <= 0 or abs(entered * pack_sizes(product)[name] - abs(change)) > QTY:
            raise AppError("ERR-INV-013")
        typed = {name: entered}
    movement = _add_movement(db, ctx, product_id=product.id, change=change, kind="adjustment",
                             reason=data.reason.strip()[:255], note=data.note.strip()[:500],
                             at=entry_time(db, ctx.shop_id, data.occurred_at, "ERR-INV-013"), movement_id=data.id, typed=typed)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="adjust_stock", entity_type="product",
          entity_id=product.id, change=str(change), reason=data.reason.strip())
    return movement, False


def _opening_packs(product: Product, packs: dict[str, Decimal], opening: Decimal) -> Packs:
    """Closed packs inside the opening stock: known pack sizes, whole numbers, together within the stock."""
    typed: Packs = {}
    for unit, n in packs.items():
        name, count = pack_named(product, unit), quantity(n, "ERR-INV-013")
        if not name or count < 0 or count != count.to_integral_value():
            raise AppError("ERR-INV-013")
        typed[name] = typed.get(name, Decimal(0)) + count
    if sum(n * pack_sizes(product)[k] for k, n in typed.items()) > opening:
        raise AppError("ERR-INV-013")
    return typed


def open_pack(db: Session, ctx: Ctx, data: PackOpenIn) -> tuple[InventoryMovement, bool]:
    """Break whole packs into loose stock. Stock does not change: only how much of it is still sealed."""
    if data.id:
        previous = db.get(InventoryMovement, data.id)
        if previous is not None:
            if previous.shop_id != ctx.shop_id or previous.product_id != data.product_id:
                raise AppError("ERR-SEC-004", 403)
            return previous, True
    product = get_product(db, ctx, data.product_id, lock=True)
    packs = quantity(data.packs, "ERR-INV-013")
    name = pack_named(product, data.unit or product.pack_unit or "")
    if not name or packs == 0 or packs != packs.to_integral_value():
        raise AppError("ERR-INV-013")
    sizes = pack_sizes(product)
    on_hand, raw = stock(db, ctx.shop_id, product.id), sealed(db, ctx.shop_id, product.id)
    closed = on_hand_packs(product, on_hand, raw)
    sealed_now = closed.get(name, Decimal(0))
    if packs > sealed_now:
        raise AppError("ERR-INV-015", 409)
    # Negative = repack: loose stock goes back into whole packs (360 loose eggs -> 1 carton).
    loose = on_hand - sum(n * sizes[k] for k, n in closed.items())
    if packs < 0 and -packs * sizes[name] > loose:
        raise AppError("ERR-INV-019", 409)
    movement = _add_movement(db, ctx, product_id=product.id, change=Decimal(0),
                             kind="packOpen" if packs > 0 else "repack",
                             reason="Pack opened" if packs > 0 else "Repacked", note=data.note.strip()[:500],
                             at=entry_time(db, ctx.shop_id, data.occurred_at, "ERR-INV-013"), movement_id=data.id,
                             # From what is really sealed, so a stale (over-counted) sum cannot swallow the change.
                             packs={name: sealed_now - raw.get(name, Decimal(0)) - packs})
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="open_pack", entity_type="product",
          entity_id=product.id, packs=str(packs), unit=name)
    return movement, False


def movements(db: Session, ctx: Ctx, product_id: str) -> list[MovementOut]:
    """Newest first, each with the stock before and after it and, for bill lines, the quantity as typed."""
    get_product(db, ctx, product_id)
    rows = list(db.scalars(select(InventoryMovement).where(InventoryMovement.shop_id == ctx.shop_id,
                                                           InventoryMovement.product_id == product_id)
                           .order_by(InventoryMovement.occurred_at, InventoryMovement.created_at)))
    typed: dict[str, list[TransactionItem]] = {}
    for item in db.scalars(select(TransactionItem).where(
            TransactionItem.transaction_id.in_({m.transaction_id for m in rows if m.transaction_id}),
            TransactionItem.product_id == product_id).order_by(TransactionItem.position)):
        typed.setdefault(item.transaction_id, []).append(item)
    names = dict(db.execute(select(User.id, User.full_name).where(User.id.in_({m.created_by for m in rows}))).all())
    result, running, queues = [], Decimal(0), {}
    for m in rows:
        before, running = running, running + Decimal(m.quantity_change)
        # One movement per bill line, in line order (1 ডজন + 2 হালি = two); a cancellation reuses them.
        queue = queues.setdefault((m.transaction_id, m.kind), list(typed.get(m.transaction_id, [])))
        item = queue.pop(0) if queue and m.kind in ("sale", "purchase", "cancellation") else None
        result.append(MovementOut(
            id=m.id, product_id=m.product_id, transaction_id=m.transaction_id,
            quantity_change=float(m.quantity_change), kind=m.kind, reason=m.reason, note=m.note,
            occurred_at=m.occurred_at, pack_change=float(m.pack_change or 0),
            unit_packs={k: float(v) for k, v in json.loads(m.unit_packs).items()} if m.unit_packs else {},
            entered_quantity=float(item.entered_quantity) if item and item.entered_quantity is not None else None,
            entered_unit=item.entered_unit if item else "", stock_before=float(before), stock_after=float(running),
            user_name=names.get(m.created_by, "")))
    return result[::-1]


def price_history(db: Session, ctx: Ctx, product_id: str) -> list[PriceOut]:
    get_product(db, ctx, product_id)
    rows = db.scalars(select(PriceHistory).where(PriceHistory.shop_id == ctx.shop_id,
                                                 PriceHistory.product_id == product_id)
                      .order_by(PriceHistory.effective_at.desc()))
    return [PriceOut(purchase_price_paisa=r.purchase_price_paisa, selling_price_paisa=r.selling_price_paisa,
                     effective_at=r.effective_at, source=r.source) for r in rows]


add_movement = _add_movement
