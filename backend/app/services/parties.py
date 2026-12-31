"""Customers (FR-CUST-01..04) and suppliers (FR-SUP-01..04)."""
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import utcnow
from app.core.validators import is_business_name, is_email, is_mobile
from app.models import Customer, Supplier, User
from app.schemas.business import CustomerIn, CustomerOut, SupplierIn, SupplierOut
from app.services import ledger
from app.services.audit import audit
from app.services.context import Ctx


def _owned(db: Session, model, ctx: Ctx, entity_id: str, not_found: str, lock: bool = False):
    query = select(model).where(model.id == entity_id)
    if lock:
        query = query.with_for_update()
    row = db.scalar(query)
    if row is None:
        raise AppError(not_found, 404)
    if row.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    return row


def get_customer(db: Session, ctx: Ctx, customer_id: str, lock: bool = False) -> Customer:
    return _owned(db, Customer, ctx, customer_id, "ERR-CUST-010", lock)


def get_supplier(db: Session, ctx: Ctx, supplier_id: str, lock: bool = False) -> Supplier:
    return _owned(db, Supplier, ctx, supplier_id, "ERR-SUP-007", lock)


def account_names(db: Session, phones) -> dict[str, str]:
    """Mobile -> the name on that customer's own verified HishabAI account. The account owns the person's name;
    the shop's saved name stays the shop's alias and is never overwritten (linking is by verified mobile)."""
    phones = {p for p in phones if p}
    if not phones:
        return {}
    return dict(db.execute(select(User.mobile, User.full_name).where(
        User.mobile.in_(phones), User.role == "customer", User.phone_verified_at.is_not(None))).all())


def customer_out(db: Session, customer: Customer, due: int | None = None,
                 account_name: str | None = None) -> CustomerOut:
    if due is None:
        due = ledger.balance(db, customer.shop_id, customer_id=customer.id)
    if account_name is None:
        account_name = account_names(db, [customer.phone]).get(customer.phone)
    return CustomerOut(id=customer.id, name=customer.name, phone=customer.phone, address=customer.address,
                       active=customer.active, due_paisa=due, account_name=account_name)


def supplier_out(db: Session, supplier: Supplier, outstanding: int | None = None) -> SupplierOut:
    if outstanding is None:
        outstanding = ledger.balance(db, supplier.shop_id, supplier_id=supplier.id)
    return SupplierOut(id=supplier.id, name=supplier.name, contact_person=supplier.contact_person,
                       phone=supplier.phone, email=supplier.email, address=supplier.address,
                       active=supplier.active, outstanding_paisa=outstanding)


def save_customer(db: Session, ctx: Ctx, data: CustomerIn) -> Customer:
    name, phone, address = data.name.strip(), data.phone.strip(), data.address.strip()
    if not name:
        raise AppError("ERR-CUST-001")
    if not is_business_name(name):
        raise AppError("ERR-CUST-002")
    if phone and not is_mobile(phone):
        raise AppError("ERR-CUST-003")
    if len(address) > 500:
        raise AppError("ERR-CUST-005")
    if data.opening_due_paisa < 0:
        raise AppError("ERR-CUST-007")
    existing = db.get(Customer, data.id) if data.id else None
    if existing is not None and existing.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    if phone:
        clash = db.scalar(select(Customer.id).where(Customer.shop_id == ctx.shop_id, Customer.phone == phone,
                                                    Customer.id != (data.id or "")))
        if clash:
            raise AppError("ERR-CUST-004", 409)
    if existing is None:
        customer = Customer(shop_id=ctx.shop_id, name=name, phone=phone, address=address, active=data.active)
        if data.id:
            customer.id = data.id
        db.add(customer)
        db.flush()
        if data.opening_due_paisa > 0:
            ledger.add(db, ctx, customer_id=customer.id, delta=data.opening_due_paisa, source_type="opening",
                       source_id=customer.id, description="Opening due", occurred_at=utcnow())
        audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="create", entity_type="customer",
              entity_id=customer.id, opening_due_paisa=data.opening_due_paisa)
        return customer
    if existing.active and not data.active and ledger.balance(db, ctx.shop_id, customer_id=existing.id) > 0:
        raise AppError("ERR-CUST-011", 409)
    existing.name, existing.phone, existing.address, existing.active = name, phone, address, data.active
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="update", entity_type="customer", entity_id=existing.id)
    return existing


def list_customers(db: Session, ctx: Ctx, q: str | None, include_inactive: bool) -> list[CustomerOut]:
    query = select(Customer).where(Customer.shop_id == ctx.shop_id)
    if q is not None:
        term = q.strip()
        if not term:
            raise AppError("ERR-CUST-008")
        query = query.where(or_(Customer.name.ilike(f"%{term}%"), Customer.phone.like(f"%{term}%")))
    if not include_inactive:
        query = query.where(Customer.active.is_(True))
    dues = ledger.balances(db, ctx.shop_id, "customer")
    rows = list(db.scalars(query.order_by(Customer.name)))
    names = account_names(db, [c.phone for c in rows])
    return [customer_out(db, c, dues.get(c.id, 0), names.get(c.phone, "")) for c in rows]


def save_supplier(db: Session, ctx: Ctx, data: SupplierIn) -> Supplier:
    name, phone, email = " ".join(data.name.split()), data.phone.strip(), data.email.strip().lower()
    if not name:
        raise AppError("ERR-SUP-001")
    if not is_business_name(name):
        raise AppError("ERR-SUP-002")
    if phone and not is_mobile(phone):
        raise AppError("ERR-SUP-003")
    if email and not is_email(email):
        raise AppError("ERR-SUP-004")
    if len(data.address.strip()) > 500:
        raise AppError("ERR-SUP-005")
    existing = db.get(Supplier, data.id) if data.id else None
    if existing is not None and existing.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    # ERR-SUP-006 ("same information"): interpreted as the same non-empty mobile number in this shop.
    if phone and db.scalar(select(Supplier.id).where(Supplier.shop_id == ctx.shop_id, Supplier.phone == phone,
                                                    Supplier.id != (data.id or ""))):
        raise AppError("ERR-SUP-006", 409)
    # Two suppliers with one name cannot be told apart in voice entry, so the name is unique per shop too.
    if db.scalar(select(Supplier.id).where(Supplier.shop_id == ctx.shop_id, func.lower(Supplier.name) == name.lower(),
                                           Supplier.id != (data.id or ""))):
        raise AppError("ERR-SUP-006", 409)
    values = dict(name=name, contact_person=data.contact_person.strip(), phone=phone, email=email,
                  address=data.address.strip(), active=data.active)
    if existing is None:
        supplier = Supplier(shop_id=ctx.shop_id, **values)
        if data.id:
            supplier.id = data.id
        db.add(supplier)
        db.flush()
        audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="create", entity_type="supplier", entity_id=supplier.id)
        return supplier
    for key, value in values.items():
        setattr(existing, key, value)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="update", entity_type="supplier", entity_id=existing.id)
    return existing


def list_suppliers(db: Session, ctx: Ctx, q: str | None, include_inactive: bool) -> list[SupplierOut]:
    query = select(Supplier).where(Supplier.shop_id == ctx.shop_id)
    if q and q.strip():
        term = q.strip()
        query = query.where(or_(Supplier.name.ilike(f"%{term}%"), Supplier.phone.like(f"%{term}%")))
    if not include_inactive:
        query = query.where(Supplier.active.is_(True))
    outstanding = ledger.balances(db, ctx.shop_id, "supplier")
    return [supplier_out(db, s, outstanding.get(s.id, 0)) for s in db.scalars(query.order_by(Supplier.name))]
