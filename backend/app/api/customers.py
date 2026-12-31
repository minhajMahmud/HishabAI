from fastapi import APIRouter

from app.api.deps import DB, CurrentStaffShop, staff_with
from app.schemas.business import CustomerIn, CustomerOut, LedgerOut, PaymentOut, SupplierIn, SupplierOut, TransactionOut
from app.services import ledger, notifications, parties, payments, transactions

customers = APIRouter(prefix="/customers", tags=["customers"])
suppliers = APIRouter(prefix="/suppliers", tags=["suppliers"])
# Reads stay open to every active worker (needed to pick a party in a sale or purchase); writes need a permission.
CanCustomers = staff_with("customers")
CanSuppliers = staff_with("suppliers")


@customers.get("", response_model=list[CustomerOut])
def list_customers(ctx: CurrentStaffShop, db: DB, q: str | None = None, include_inactive: bool = False):
    return parties.list_customers(db, ctx, q, include_inactive)


@customers.post("", response_model=CustomerOut, status_code=201)
def create_customer(data: CustomerIn, ctx: CanCustomers, db: DB):
    customer = parties.save_customer(db, ctx, data.model_copy(update={"id": data.id}))
    db.commit()
    return parties.customer_out(db, customer)


@customers.put("/{customer_id}", response_model=CustomerOut)
def update_customer(customer_id: str, data: CustomerIn, ctx: CanCustomers, db: DB):
    parties.get_customer(db, ctx, customer_id)
    customer = parties.save_customer(db, ctx, data.model_copy(update={"id": customer_id, "opening_due_paisa": 0}))
    db.commit()
    return parties.customer_out(db, customer)


@customers.get("/{customer_id}", response_model=CustomerOut)
def get_customer(customer_id: str, ctx: CurrentStaffShop, db: DB):
    return parties.customer_out(db, parties.get_customer(db, ctx, customer_id))


@customers.get("/{customer_id}/transactions", response_model=list[TransactionOut])
def customer_transactions(customer_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_customer(db, ctx, customer_id)
    return [transactions.to_out(t) for t in transactions.list_transactions(db, ctx, customer_id=customer_id, limit=500)]


@customers.get("/{customer_id}/ledger", response_model=list[LedgerOut])
def customer_ledger(customer_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_customer(db, ctx, customer_id)
    return ledger.entries(db, ctx.shop_id, customer_id=customer_id)


@customers.get("/{customer_id}/payments", response_model=list[PaymentOut])
def customer_payments(customer_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_customer(db, ctx, customer_id)
    return payments.list_payments(db, ctx, direction="customerReceipt", party_id=customer_id)


@customers.post("/{customer_id}/reminder")
def send_reminder(customer_id: str, ctx: CurrentStaffShop, db: DB) -> dict:
    result = notifications.send_reminder(db, ctx, customer_id)
    db.commit()
    return result


@suppliers.get("", response_model=list[SupplierOut])
def list_suppliers(ctx: CurrentStaffShop, db: DB, q: str | None = None, include_inactive: bool = False):
    return parties.list_suppliers(db, ctx, q, include_inactive)


@suppliers.post("", response_model=SupplierOut, status_code=201)
def create_supplier(data: SupplierIn, ctx: CanSuppliers, db: DB):
    supplier = parties.save_supplier(db, ctx, data)
    db.commit()
    return parties.supplier_out(db, supplier)


@suppliers.put("/{supplier_id}", response_model=SupplierOut)
def update_supplier(supplier_id: str, data: SupplierIn, ctx: CanSuppliers, db: DB):
    parties.get_supplier(db, ctx, supplier_id)
    supplier = parties.save_supplier(db, ctx, data.model_copy(update={"id": supplier_id}))
    db.commit()
    return parties.supplier_out(db, supplier)


@suppliers.get("/{supplier_id}", response_model=SupplierOut)
def get_supplier(supplier_id: str, ctx: CurrentStaffShop, db: DB):
    return parties.supplier_out(db, parties.get_supplier(db, ctx, supplier_id))


@suppliers.get("/{supplier_id}/purchases", response_model=list[TransactionOut])
def supplier_purchases(supplier_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_supplier(db, ctx, supplier_id)
    return [transactions.to_out(t) for t in transactions.list_transactions(db, ctx, supplier_id=supplier_id, limit=500)]


@suppliers.get("/{supplier_id}/ledger", response_model=list[LedgerOut])
def supplier_ledger(supplier_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_supplier(db, ctx, supplier_id)
    return ledger.entries(db, ctx.shop_id, supplier_id=supplier_id)


@suppliers.get("/{supplier_id}/payments", response_model=list[PaymentOut])
def supplier_payments(supplier_id: str, ctx: CurrentStaffShop, db: DB):
    parties.get_supplier(db, ctx, supplier_id)
    return payments.list_payments(db, ctx, direction="supplierPayment", party_id=supplier_id)
