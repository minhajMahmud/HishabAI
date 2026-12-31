"""Customer portal (approved target, panel_architecture §2.6): a verified customer sees only the customer
records whose mobile number equals their verified account number, one record per shop (unique index).

The merchant portal is the same read-only view of the other side: party="supplier" reads the supplier records
that carry the merchant's mobile number, i.e. what each shop bought from them and still owes them."""
from datetime import datetime

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import utcnow
from app.models import Customer, Notification, Payment, Product, Shop, Supplier, Transaction, User
from app.schemas.customer_portal import (
    LinkedShopOut,
    PortalItemOut,
    PortalKhataOut,
    PortalLedgerOut,
    PortalPaymentOut,
    PortalReminderOut,
    PortalSummaryOut,
    PortalTransactionOut,
)
from app.services import ledger


PARTIES = {"customer": Customer, "supplier": Supplier}
# The bill kind that puts money on this party's khata: a sale to a customer, a purchase from a merchant.
SALE_KIND = {"customer": "sale", "supplier": "purchase"}


def _fk(model, party: str):
    return getattr(model, f"{party}_id")  # Transaction.customer_id / Payment.supplier_id ...


def _records(db: Session, user: User, party: str) -> list[tuple[Customer | Supplier, Shop]]:
    record = PARTIES[party]
    return list(db.execute(select(record, Shop).join(Shop, Shop.id == record.shop_id)
                           .where(record.phone == user.mobile).order_by(Shop.shop_name)).all())


def _shop_out(db: Session, record: Customer | Supplier, shop: Shop, party: str) -> LinkedShopOut:
    last = db.scalar(select(func.max(Payment.occurred_at)).where(_fk(Payment, party) == record.id))
    # Customer: what they owe the shop. Supplier: what the shop still owes them (supplier outstanding).
    due = ledger.balance(db, shop.id, **{f"{party}_id": record.id})
    # Paid = recorded payments only (a pending bKash/Nagad report is not money received). Cancelled bills
    # are not counted as activity.
    paid = db.scalar(select(func.coalesce(func.sum(Payment.amount_paisa), 0)).where(
        Payment.shop_id == shop.id, _fk(Payment, party) == record.id)) or 0
    count, last_txn = db.execute(select(func.count(), func.max(Transaction.occurred_at)).where(
        Transaction.shop_id == shop.id, _fk(Transaction, party) == record.id,
        Transaction.status == "CONFIRMED")).one()
    bought, credit = db.execute(select(func.coalesce(func.sum(Transaction.total_paisa), 0),
                                       func.coalesce(func.sum(Transaction.due_paisa), 0)).where(
        Transaction.shop_id == shop.id, _fk(Transaction, party) == record.id, Transaction.status == "CONFIRMED",
        Transaction.kind == SALE_KIND[party])).one()
    return LinkedShopOut(shop_id=shop.id, shop_name=shop.shop_name, shop_address=shop.address,
                         shop_mobile=shop.mobile, customer_name=record.name, due_paisa=due, last_payment_at=last,
                         shop_status=shop.status, shop_owner_name=shop.owner_name, total_paid_paisa=paid,
                         transaction_count=count or 0, last_transaction_at=last_txn,
                         total_purchase_paisa=bought or 0, total_credit_paisa=credit or 0)


def _record_for(db: Session, user: User, shop_id: str, party: str) -> Customer | Supplier:
    model = PARTIES[party]
    record = db.scalar(select(model).where(model.shop_id == shop_id, model.phone == user.mobile))
    if record is None:
        # Same answer for "no such shop" and "not your shop": nothing is revealed about other shops.
        raise AppError("ERR-SEC-004", 404)
    return record


def linked_shops(db: Session, user: User, party: str = "customer") -> list[LinkedShopOut]:
    return [_shop_out(db, c, s, party) for c, s in _records(db, user, party)]


def _transaction_out(t: Transaction, products: dict[str, Product], shop: Shop | None = None) -> PortalTransactionOut:
    items = []
    for i in t.items:
        product = products.get(i.product_id)
        items.append(PortalItemOut(product_name=product.name if product else "", unit=product.unit if product else "",
                                   quantity=float(i.quantity), unit_price_paisa=i.unit_price_paisa,
                                   total_paisa=i.total_paisa))
    return PortalTransactionOut(id=t.id, occurred_at=t.occurred_at, total_paisa=t.total_paisa, paid_paisa=t.paid_paisa,
                                due_paisa=t.due_paisa, payment_method=t.payment_method, status=t.status, items=items,
                                kind=t.kind, shop_id=t.shop_id, shop_name=shop.shop_name if shop else "")


def transactions(db: Session, user: User, shop_id: str, start: datetime | None = None, end: datetime | None = None,
                 limit: int = 200, party: str = "customer") -> list[PortalTransactionOut]:
    record = _record_for(db, user, shop_id, party)
    query = select(Transaction).where(Transaction.shop_id == shop_id, _fk(Transaction, party) == record.id)
    if start:
        query = query.where(Transaction.occurred_at >= start)
    if end:
        query = query.where(Transaction.occurred_at < end)
    rows = list(db.scalars(query.order_by(Transaction.occurred_at.desc()).limit(min(limit, 500))))
    product_ids = {i.product_id for t in rows for i in t.items}
    products = {p.id: p for p in db.scalars(select(Product).where(Product.id.in_(product_ids)))} if product_ids else {}
    return [_transaction_out(t, products) for t in rows]


def all_transactions(db: Session, user: User, shop_id: str | None = None, start: datetime | None = None,
                     end: datetime | None = None, limit: int = 500, party: str = "customer") -> list[PortalTransactionOut]:
    """Bills from every linked shop (or one), newest first. Each record is this user's own row in that shop."""
    pairs = [(r, s) for r, s in _records(db, user, party) if shop_id is None or s.id == shop_id]
    if not pairs:
        return []
    shops = {s.id: s for _, s in pairs}
    fk = _fk(Transaction, party)
    query = select(Transaction).where(or_(*[(Transaction.shop_id == s.id) & (fk == r.id) for r, s in pairs]))
    if start:
        query = query.where(Transaction.occurred_at >= start)
    if end:
        query = query.where(Transaction.occurred_at < end)
    rows = list(db.scalars(query.order_by(Transaction.occurred_at.desc()).limit(min(limit, 1000))))
    product_ids = {i.product_id for t in rows for i in t.items}
    products = {p.id: p for p in db.scalars(select(Product).where(Product.id.in_(product_ids)))} if product_ids else {}
    return [_transaction_out(t, products, shops[t.shop_id]) for t in rows]


def khata(db: Session, user: User, party: str = "customer") -> list[PortalKhataOut]:
    """Every shop's ledger merged by time. Each shop keeps its own balance; running = sum across shops."""
    lines = []
    for record, shop in _records(db, user, party):
        for e in ledger.entries(db, shop.id, **{f"{party}_id": record.id}):
            lines.append((e, shop))
    lines.sort(key=lambda x: x[0].occurred_at)
    running, out = 0, []
    for e, shop in lines:
        running += e.delta_paisa
        out.append(PortalKhataOut(id=e.id, kind=e.source_type, delta_paisa=e.delta_paisa,
                                  balance_paisa=e.balance_paisa, occurred_at=e.occurred_at, shop_id=shop.id,
                                  shop_name=shop.shop_name, running_paisa=running))
    return out


def summary(db: Session, user: User, shop_id: str, party: str = "customer") -> PortalSummaryOut:
    record = _record_for(db, user, shop_id, party)
    shop = db.get(Shop, shop_id)
    count = db.scalar(select(func.count()).select_from(Transaction)
                      .where(Transaction.shop_id == shop_id, _fk(Transaction, party) == record.id)) or 0
    return PortalSummaryOut(shop=_shop_out(db, record, shop, party), transaction_count=count,
                            recent_transactions=transactions(db, user, shop_id, limit=5, party=party))


def ledger_entries(db: Session, user: User, shop_id: str, party: str = "customer") -> list[PortalLedgerOut]:
    record = _record_for(db, user, shop_id, party)
    return [PortalLedgerOut(id=e.id, kind=e.source_type, delta_paisa=e.delta_paisa, balance_paisa=e.balance_paisa,
                            occurred_at=e.occurred_at)
            for e in ledger.entries(db, shop_id, **{f"{party}_id": record.id})]


def payments(db: Session, user: User, shop_id: str, party: str = "customer") -> list[PortalPaymentOut]:
    record = _record_for(db, user, shop_id, party)
    rows = db.scalars(select(Payment).where(Payment.shop_id == shop_id, _fk(Payment, party) == record.id)
                      .order_by(Payment.occurred_at.desc()))
    return [PortalPaymentOut(id=p.id, amount_paisa=p.amount_paisa, method=p.method, occurred_at=p.occurred_at)
            for p in rows]




def _reminders(db: Session, user: User):
    return [(n, shop) for c, shop in _records(db, user, "customer") for n in db.scalars(
        select(Notification).where(Notification.shop_id == shop.id, Notification.type.in_(("due_reminder", "payment_verified", "payment_rejected")),
                                   Notification.target_id == c.id).order_by(Notification.created_at.desc()).limit(20))]


def reminders(db: Session, user: User) -> list[PortalReminderOut]:
    """Due reminders the customer's shops sent them, newest first."""
    rows = sorted(_reminders(db, user), key=lambda r: r[0].created_at, reverse=True)
    return [PortalReminderOut(id=n.id, shop_id=shop.id, shop_name=shop.shop_name, amount_paisa=n.amount_paisa or 0,
                              created_at=n.created_at, read=n.read_at is not None, kind=n.type) for n, shop in rows]


def read_reminder(db: Session, user: User, reminder_id: str) -> None:
    for n, _ in _reminders(db, user):
        if n.id == reminder_id:
            n.read_at = n.read_at or utcnow()
            return
    raise AppError("ERR-NOTIF-404", 404)  # not theirs or not there: same answer, no probing other shops
