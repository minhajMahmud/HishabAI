"""Customer portal (approved target, panel_architecture §2.6): a verified customer sees only the customer
records whose mobile number equals their verified account number, one record per shop (unique index)."""
from datetime import datetime

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.models import Customer, Payment, Product, Shop, Transaction, User
from app.schemas.customer_portal import (
    LinkedShopOut,
    PortalItemOut,
    PortalLedgerOut,
    PortalPaymentOut,
    PortalSummaryOut,
    PortalTransactionOut,
)
from app.services import ledger


def _records(db: Session, user: User) -> list[tuple[Customer, Shop]]:
    return list(db.execute(select(Customer, Shop).join(Shop, Shop.id == Customer.shop_id)
                           .where(Customer.phone == user.mobile).order_by(Shop.shop_name)).all())


def _shop_out(db: Session, customer: Customer, shop: Shop) -> LinkedShopOut:
    last = db.scalar(select(func.max(Payment.occurred_at)).where(Payment.customer_id == customer.id))
    return LinkedShopOut(shop_id=shop.id, shop_name=shop.shop_name, shop_address=shop.address,
                         shop_mobile=shop.mobile, customer_name=customer.name,
                         due_paisa=ledger.balance(db, shop.id, customer_id=customer.id), last_payment_at=last)


def _record_for(db: Session, user: User, shop_id: str) -> Customer:
    customer = db.scalar(select(Customer).where(Customer.shop_id == shop_id, Customer.phone == user.mobile))
    if customer is None:
        # Same answer for "no such shop" and "not your shop": nothing is revealed about other shops.
        raise AppError("ERR-SEC-004", 404)
    return customer


def linked_shops(db: Session, user: User) -> list[LinkedShopOut]:
    return [_shop_out(db, c, s) for c, s in _records(db, user)]


def _transaction_out(t: Transaction, products: dict[str, Product]) -> PortalTransactionOut:
    items = []
    for i in t.items:
        product = products.get(i.product_id)
        items.append(PortalItemOut(product_name=product.name if product else "", unit=product.unit if product else "",
                                   quantity=float(i.quantity), unit_price_paisa=i.unit_price_paisa,
                                   total_paisa=i.total_paisa))
    return PortalTransactionOut(id=t.id, occurred_at=t.occurred_at, total_paisa=t.total_paisa, paid_paisa=t.paid_paisa,
                                due_paisa=t.due_paisa, payment_method=t.payment_method, status=t.status, items=items)


def transactions(db: Session, user: User, shop_id: str, start: datetime | None = None, end: datetime | None = None,
                 limit: int = 200) -> list[PortalTransactionOut]:
    customer = _record_for(db, user, shop_id)
    query = select(Transaction).where(Transaction.shop_id == shop_id, Transaction.customer_id == customer.id)
    if start:
        query = query.where(Transaction.occurred_at >= start)
    if end:
        query = query.where(Transaction.occurred_at < end)
    rows = list(db.scalars(query.order_by(Transaction.occurred_at.desc()).limit(min(limit, 500))))
    product_ids = {i.product_id for t in rows for i in t.items}
    products = {p.id: p for p in db.scalars(select(Product).where(Product.id.in_(product_ids)))} if product_ids else {}
    return [_transaction_out(t, products) for t in rows]


def summary(db: Session, user: User, shop_id: str) -> PortalSummaryOut:
    customer = _record_for(db, user, shop_id)
    shop = db.get(Shop, shop_id)
    count = db.scalar(select(func.count()).select_from(Transaction)
                      .where(Transaction.shop_id == shop_id, Transaction.customer_id == customer.id)) or 0
    return PortalSummaryOut(shop=_shop_out(db, customer, shop),
                            recent_transactions=transactions(db, user, shop_id, limit=5), transaction_count=count)


def ledger_entries(db: Session, user: User, shop_id: str) -> list[PortalLedgerOut]:
    customer = _record_for(db, user, shop_id)
    return [PortalLedgerOut(id=e.id, kind=e.source_type, delta_paisa=e.delta_paisa, balance_paisa=e.balance_paisa,
                            occurred_at=e.occurred_at)
            for e in ledger.entries(db, shop_id, customer_id=customer.id)]


def payments(db: Session, user: User, shop_id: str) -> list[PortalPaymentOut]:
    customer = _record_for(db, user, shop_id)
    rows = db.scalars(select(Payment).where(Payment.shop_id == shop_id, Payment.customer_id == customer.id)
                      .order_by(Payment.occurred_at.desc()))
    return [PortalPaymentOut(id=p.id, amount_paisa=p.amount_paisa, method=p.method, occurred_at=p.occurred_at)
            for p in rows]


