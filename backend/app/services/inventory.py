"""Products, stock and price history (FR-INV-01..06). Stock = sum of inventory movements."""
import base64
import binascii
from datetime import datetime, timedelta
from decimal import Decimal, InvalidOperation

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, occurred_at, utcnow
from app.core.validators import is_business_name, sniff_image
from app.models import InventoryMovement, PriceHistory, Product, Transaction, TransactionItem
from app.models.common import new_id
from app.schemas.business import MovementOut, PriceOut, ProductImageOut, ProductIn, ProductOut, StockAdjustIn
from app.services import parties
from app.services.audit import audit
from app.services.context import Ctx

QTY = Decimal("0.001")
MAX_PHOTO_BYTES = 300 * 1024
DEAD_STOCK_DAYS = 21  # Same rule as the Flutter report calculator.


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


def stock(db: Session, shop_id: str, product_id: str) -> Decimal:
    total = db.scalar(select(func.coalesce(func.sum(InventoryMovement.quantity_change), 0))
                      .where(InventoryMovement.shop_id == shop_id, InventoryMovement.product_id == product_id))
    return Decimal(str(total or 0)).quantize(QTY)


def stock_levels(db: Session, shop_id: str) -> dict[str, Decimal]:
    rows = db.execute(select(InventoryMovement.product_id, func.sum(InventoryMovement.quantity_change))
                      .where(InventoryMovement.shop_id == shop_id).group_by(InventoryMovement.product_id))
    return {pid: Decimal(str(total)).quantize(QTY) for pid, total in rows}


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


def product_out(product: Product, on_hand: Decimal, last_sale: datetime | None, now: datetime) -> ProductOut:
    return ProductOut(id=product.id, name=product.name, category=product.category, unit=product.unit,
                      purchase_price_paisa=product.purchase_price_paisa,
                      selling_price_paisa=product.selling_price_paisa, minimum_stock=float(product.minimum_stock),
                      stock=float(on_hand), status=status_of(product, on_hand, last_sale, now),
                      last_sold_at=last_sale, active=product.active, created_at=product.created_at,
                      supplier_id=product.supplier_id, image_id=product.image_id, **variant_fields(product))


def variant_fields(product: Product) -> dict:
    return dict(base_name=product.base_name or "", variant=product.variant or "", brand=product.brand or "",
                pack_unit=product.pack_unit or "", pack_quantity=float(product.pack_quantity or 0))


def list_products(db: Session, ctx: Ctx, q: str | None, include_inactive: bool,
                  status: str | None = None) -> list[ProductOut]:
    query = select(Product).where(Product.shop_id == ctx.shop_id)
    if q and q.strip():
        query = query.where(Product.name.ilike(f"%{q.strip()}%") | Product.category.ilike(f"%{q.strip()}%"))
    if not include_inactive:
        query = query.where(Product.active.is_(True))
    levels, sales, now = stock_levels(db, ctx.shop_id), last_sales(db, ctx.shop_id), utcnow()
    result = [product_out(p, levels.get(p.id, Decimal(0)), sales.get(p.id), now)
              for p in db.scalars(query.order_by(Product.name))]
    return [p for p in result if status is None or p.status == status]


def one_product(db: Session, ctx: Ctx, product_id: str) -> ProductOut:
    product = get_product(db, ctx, product_id)
    return product_out(product, stock(db, ctx.shop_id, product.id), last_sales(db, ctx.shop_id).get(product.id), utcnow())


def _add_movement(db: Session, ctx: Ctx, *, product_id: str, change: Decimal, kind: str, reason: str,
                  at: datetime, transaction_id: str | None = None, note: str = "",
                  movement_id: str | None = None) -> InventoryMovement:
    movement = InventoryMovement(shop_id=ctx.shop_id, product_id=product_id, transaction_id=transaction_id,
                                 quantity_change=change, kind=kind, reason=reason, note=note, occurred_at=at,
                                 created_by=ctx.user_id)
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


def movements(db: Session, ctx: Ctx, product_id: str) -> list[MovementOut]:
    get_product(db, ctx, product_id)
    rows = db.scalars(select(InventoryMovement).where(InventoryMovement.shop_id == ctx.shop_id,
                                                      InventoryMovement.product_id == product_id)
                      .order_by(InventoryMovement.occurred_at.desc(), InventoryMovement.created_at.desc()))
    return [MovementOut(id=m.id, product_id=m.product_id, transaction_id=m.transaction_id,
                        quantity_change=float(m.quantity_change), kind=m.kind, reason=m.reason, note=m.note,
                        occurred_at=m.occurred_at) for m in rows]


def price_history(db: Session, ctx: Ctx, product_id: str) -> list[PriceOut]:
    get_product(db, ctx, product_id)
    rows = db.scalars(select(PriceHistory).where(PriceHistory.shop_id == ctx.shop_id,
                                                 PriceHistory.product_id == product_id)
                      .order_by(PriceHistory.effective_at.desc()))
    return [PriceOut(purchase_price_paisa=r.purchase_price_paisa, selling_price_paisa=r.selling_price_paisa,
                     effective_at=r.effective_at, source=r.source) for r in rows]


add_movement = _add_movement
