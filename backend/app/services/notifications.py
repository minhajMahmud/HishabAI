"""FR-NOTIF-01..04: in-app reminders generated from current records (no push provider is integrated)."""
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import utcnow
from app.models import BackupConnection, Customer, Notification, Shop, Supplier
from app.services import inventory, ledger
from app.services.insights import forecast
from app.services.context import Ctx


def refresh(db: Session, ctx: Ctx, shop: Shop) -> None:
    wanted: list[tuple[str, str, str, int | None]] = []
    for p in inventory.list_products(db, ctx, None, False):
        if p.status in ("low", "out_of_stock"):
            wanted.append(("low_stock", p.id, p.name, None))
    names = {c.id: c.name for c in db.scalars(select(Customer).where(Customer.shop_id == ctx.shop_id))}
    for cid, due in ledger.balances(db, ctx.shop_id, "customer").items():
        if due > 0:
            wanted.append(("customer_due", cid, names.get(cid, ""), due))
    names = {s.id: s.name for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id))}
    for sid, owed in ledger.balances(db, ctx.shop_id, "supplier").items():
        if owed > 0:
            # Q-04: no due dates exist, so this reminds about the outstanding balance, not a deadline.
            wanted.append(("supplier_outstanding", sid, names.get(sid, ""), owed))
    try:
        gap = forecast(db, ctx, shop, 7)["shortfall_paisa"]
        if gap > 0:
            wanted.append(("cash_flow", shop.id, shop.shop_name, gap))
    except AppError:
        pass  # Too little history for an estimate: no cash-flow reminder.
    backup = db.get(BackupConnection, ctx.shop_id)
    if backup is not None and backup.last_error:
        wanted.append(("backup_failed", shop.id, shop.shop_name, None))  # gone once a backup succeeds again
    still = {(kind, target) for kind, target, _, _ in wanted}
    unread = set()
    for n in db.scalars(select(Notification).where(
            Notification.shop_id == ctx.shop_id, Notification.read_at.is_(None))):
        if (n.type, n.target_id) in still:
            unread.add((n.type, n.target_id))
        else:
            db.delete(n)  # Resolved (restocked, paid off): an unread reminder would be wrong now.
    for kind, target, name, amount in wanted:
        if (kind, target) not in unread:
            db.add(Notification(shop_id=ctx.shop_id, type=kind, target_id=target, target_name=name[:100],
                                amount_paisa=amount))


def list_notifications(db: Session, ctx: Ctx) -> list[Notification]:
    return list(db.scalars(select(Notification).where(Notification.shop_id == ctx.shop_id)
                           .order_by(Notification.created_at.desc()).limit(200)))


def mark_read(db: Session, ctx: Ctx, notification_id: str) -> Notification:
    row = db.get(Notification, notification_id)
    if row is None:
        raise AppError("ERR-NOTIF-404", 404)
    if row.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    row.read_at = row.read_at or utcnow()
    return row
