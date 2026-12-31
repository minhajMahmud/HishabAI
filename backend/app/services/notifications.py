"""FR-NOTIF-01..04: in-app reminders generated from current records (no push provider is integrated).

A due reminder (তাগাদা) the shop sends is a row of type REMINDER for the customer: it is shown in that customer's
portal, never in the shop's own list, and refresh() leaves it alone."""
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import utcnow
from app.models import BackupConnection, Customer, Notification, Shop, Supplier, User
from app.services import direct_payments, inventory, ledger
from app.services.audit import audit
from app.services.parties import get_customer
from app.services.insights import forecast
from app.services.context import Ctx


REMINDER = "due_reminder"
# Rows meant for a customer's portal (target_id = customer), never the shop's own list.
PORTAL_TYPES = (REMINDER, "payment_verified", "payment_rejected")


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
    for request, customer in direct_payments.shop_requests(db, ctx, "pending"):
        wanted.append(("payment_request", request.id, customer.name, request.amount_paisa))  # gone once decided
    backup = db.get(BackupConnection, ctx.shop_id)
    if backup is not None and backup.last_error:
        wanted.append(("backup_failed", shop.id, shop.shop_name, None))  # gone once a backup succeeds again
    still = {(kind, target) for kind, target, _, _ in wanted}
    unread = set()
    for n in db.scalars(select(Notification).where(
            Notification.shop_id == ctx.shop_id, Notification.read_at.is_(None), Notification.type.notin_(PORTAL_TYPES))):
        if (n.type, n.target_id) in still:
            unread.add((n.type, n.target_id))
        else:
            db.delete(n)  # Resolved (restocked, paid off): an unread reminder would be wrong now.
    for kind, target, name, amount in wanted:
        if (kind, target) not in unread:
            db.add(Notification(shop_id=ctx.shop_id, type=kind, target_id=target, target_name=name[:100],
                                amount_paisa=amount))


def list_notifications(db: Session, ctx: Ctx) -> list[Notification]:
    return list(db.scalars(select(Notification).where(Notification.shop_id == ctx.shop_id, Notification.type.notin_(PORTAL_TYPES))
                           .order_by(Notification.created_at.desc()).limit(200)))


def mark_read(db: Session, ctx: Ctx, notification_id: str) -> Notification:
    row = db.get(Notification, notification_id)
    if row is None or row.type in PORTAL_TYPES:
        raise AppError("ERR-NOTIF-404", 404)
    if row.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    row.read_at = row.read_at or utcnow()
    return row


def send_reminder(db: Session, ctx: Ctx, customer_id: str) -> dict:
    """Puts a due reminder in the customer's portal; one unread reminder per customer, the newest amount."""
    customer = get_customer(db, ctx, customer_id)
    due = ledger.balance(db, ctx.shop_id, customer_id=customer.id)
    if due <= 0:
        raise AppError("ERR-NOTIF-005", 409)
    for old in db.scalars(select(Notification).where(
            Notification.shop_id == ctx.shop_id, Notification.type == REMINDER,
            Notification.target_id == customer.id, Notification.read_at.is_(None))):
        db.delete(old)
    db.add(Notification(shop_id=ctx.shop_id, type=REMINDER, target_id=customer.id,
                        target_name=customer.name[:100], amount_paisa=due))
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="customer.reminder", entity_type="customer",
          entity_id=customer.id, amount_paisa=due)
    # The portal links a customer by mobile number: without an account on it the reminder waits until they sign up.
    delivered = bool(customer.phone) and db.scalar(
        select(User.id).where(User.mobile == customer.phone, User.role == "customer")) is not None
    return {"due_paisa": due, "delivered": delivered}
