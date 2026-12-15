"""Stock count (physical reconciliation): start -> enter counted quantities -> submit -> owner approves or rejects.
Only approval changes stock, through `recount` movements linked to the count."""
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import utcnow
from app.models import InventoryMovement, Product, Shop, StockCount, StockCountLine, User
from app.schemas.business import CountedIn, StockCountDetailOut, StockCountIn, StockCountLineOut, StockCountOut
from app.services import inventory
from app.services.audit import audit
from app.services.context import Ctx

OPEN = ("counting", "submitted")


def variance(line: StockCountLine) -> Decimal | None:
    if line.counted_quantity is None or line.expected_quantity is None:
        return None
    return line.counted_quantity - line.expected_quantity


def get(db: Session, ctx: Ctx, count_id: str, lock: bool = False) -> StockCount:
    query = select(StockCount).where(StockCount.id == count_id)
    if lock:
        query = query.with_for_update()
    count = db.scalar(query)
    if count is None:
        raise AppError("ERR-INV-022", 404)
    if count.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    return count


def start(db: Session, ctx: Ctx, data: StockCountIn) -> tuple[StockCount, bool]:
    # The shop row serializes starts, so two people cannot both open a count.
    db.scalar(select(Shop.id).where(Shop.id == ctx.shop_id).with_for_update())
    if data.id and db.get(StockCount, data.id) is not None:
        return get(db, ctx, data.id), True
    if db.scalar(select(StockCount.id).where(StockCount.shop_id == ctx.shop_id, StockCount.status.in_(OPEN))):
        raise AppError("ERR-INV-023", 409)
    query = select(Product.id).where(Product.shop_id == ctx.shop_id)
    if data.product_ids:
        wanted = sorted(set(data.product_ids))
        for product_id in wanted:
            inventory.get_product(db, ctx, product_id)
        query = query.where(Product.id.in_(wanted))
    else:
        query = query.where(Product.active.is_(True))
    if data.category:
        query = query.where(Product.category == data.category)
    product_ids = list(db.scalars(query))
    if not product_ids:
        raise AppError("ERR-INV-028")
    count = StockCount(shop_id=ctx.shop_id, status="counting", note=data.note.strip()[:500], created_by=ctx.user_id,
                       decision_note="")
    if data.id:
        count.id = data.id
    levels = inventory.stock_levels(db, ctx.shop_id)
    count.lines = [StockCountLine(shop_id=ctx.shop_id, product_id=product_id,
                                  system_quantity=levels.get(product_id, {}).get(inventory.SELLABLE, Decimal(0)))
                   for product_id in product_ids]
    db.add(count)
    db.flush()
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="stock_count.start", entity_type="stock_count",
          entity_id=count.id, products=len(product_ids))
    return count, False


def save_lines(db: Session, ctx: Ctx, count_id: str, counted: list[CountedIn]) -> StockCount:
    """Records what was physically found. Each saved line is compared with the stock at this moment."""
    count = get(db, ctx, count_id, lock=True)
    if count.status != "counting":
        raise AppError("ERR-INV-024", 409)
    lines = {line.product_id: line for line in count.lines}
    for item in sorted(counted, key=lambda c: c.product_id):
        line = lines.get(item.product_id)
        if line is None:
            raise AppError("ERR-INV-016", 404)
        found = inventory.quantity(item.counted_quantity, "ERR-INV-013")
        if found < 0:
            raise AppError("ERR-INV-013")
        inventory.get_product(db, ctx, item.product_id, lock=True)
        line.expected_quantity = inventory.stock(db, ctx.shop_id, item.product_id)
        line.counted_quantity, line.counted_by, line.counted_at = found, ctx.user_id, utcnow()
    return count


def submit(db: Session, ctx: Ctx, count_id: str) -> StockCount:
    count = get(db, ctx, count_id, lock=True)
    if count.status == "submitted":
        return count  # Idempotent.
    if count.status != "counting":
        raise AppError("ERR-INV-024", 409)
    if all(line.counted_quantity is None for line in count.lines):
        raise AppError("ERR-INV-025")
    count.status, count.submitted_at = "submitted", utcnow()
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="stock_count.submit", entity_type="stock_count",
          entity_id=count.id)
    return count


def approve(db: Session, ctx: Ctx, count_id: str, note: str) -> StockCount:
    """Applies every variance in one database transaction. Products that were not counted stay as they are."""
    count = get(db, ctx, count_id, lock=True)
    if count.status == "approved":
        return count  # Idempotent: a second tap or a retry never adjusts twice.
    if count.status != "submitted":
        raise AppError("ERR-INV-024", 409)
    now, changed = utcnow(), 0
    for line in sorted(count.lines, key=lambda item: item.product_id):
        change = variance(line)
        if change is None:
            continue
        inventory.get_product(db, ctx, line.product_id, lock=True)
        # A manual adjustment made after the count may already contain this variance.
        if db.scalar(select(InventoryMovement.id).where(
                InventoryMovement.shop_id == ctx.shop_id, InventoryMovement.product_id == line.product_id,
                InventoryMovement.kind == "adjustment", InventoryMovement.created_at > line.counted_at).limit(1)):
            raise AppError("ERR-INV-026", 409, {"product_id": line.product_id})
        if change == 0:
            continue
        if inventory.stock(db, ctx.shop_id, line.product_id) + change < 0:
            raise AppError("ERR-INV-015", 409, {"product_id": line.product_id})
        inventory.add_movement(db, ctx, product_id=line.product_id, change=change, kind="recount",
                               reason="Stock count", note=count.note, at=now, reference=("stock_count", count.id))
        changed += 1
    _decide(db, ctx, count, "approved", note, adjusted_products=changed)
    return count


def reject(db: Session, ctx: Ctx, count_id: str, note: str) -> StockCount:
    count = get(db, ctx, count_id, lock=True)
    if count.status == "rejected":
        return count
    if count.status not in OPEN:
        raise AppError("ERR-INV-024", 409)
    if not note.strip():
        raise AppError("ERR-INV-027")
    _decide(db, ctx, count, "rejected", note, reason=note.strip()[:255])
    return count


def _decide(db: Session, ctx: Ctx, count: StockCount, status: str, note: str, **details: object) -> None:
    count.status, count.decided_by, count.decided_at = status, ctx.user_id, utcnow()
    count.decision_note = note.strip()[:255]
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action=f"stock_count.{status}", entity_type="stock_count",
          entity_id=count.id, **details)


def _names(db: Session, counts: list[StockCount]) -> dict[str, str]:
    ids = {u for c in counts for u in (c.created_by, c.decided_by, *(line.counted_by for line in c.lines)) if u}
    return {i: name for i, name in db.execute(select(User.id, User.full_name).where(User.id.in_(ids)))}


def _fields(count: StockCount, names: dict[str, str]) -> dict:
    return dict(id=count.id, status=count.status, note=count.note, created_by=names.get(count.created_by, ""),
                created_at=count.created_at, submitted_at=count.submitted_at,
                decided_by=names.get(count.decided_by or ""), decided_at=count.decided_at,
                decision_note=count.decision_note, products=len(count.lines),
                counted=sum(line.counted_quantity is not None for line in count.lines),
                differences=sum(bool(variance(line)) for line in count.lines))


def detail(db: Session, count: StockCount) -> StockCountDetailOut:
    names = _names(db, [count])
    products = {p.id: p for p in db.scalars(select(Product).where(
        Product.id.in_([line.product_id for line in count.lines])))}

    def number(value: Decimal | None) -> float | None:
        return None if value is None else float(value)

    lines = [StockCountLineOut(product_id=line.product_id, product_name=products[line.product_id].name,
                               unit=products[line.product_id].unit, system_quantity=float(line.system_quantity),
                               expected_quantity=number(line.expected_quantity),
                               counted_quantity=number(line.counted_quantity), variance=number(variance(line)),
                               counted_by=names.get(line.counted_by or ""), counted_at=line.counted_at)
             for line in count.lines]
    return StockCountDetailOut(**_fields(count, names), lines=sorted(lines, key=lambda row: row.product_name))


def list_counts(db: Session, ctx: Ctx, limit: int, offset: int) -> list[StockCountOut]:
    counts = list(db.scalars(select(StockCount).where(StockCount.shop_id == ctx.shop_id)
                             .order_by(StockCount.created_at.desc()).limit(limit).offset(offset)))
    names = _names(db, counts)
    return [StockCountOut(**_fields(count, names)) for count in counts]
