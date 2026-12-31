"""Shop side of direct bKash/Nagad payments: receiving numbers (owner) and payment requests (payments staff)."""
from fastapi import APIRouter

from app.models import Customer
from app.api.deps import DB, CurrentShop, CurrentStaffShop, staff_with
from app.schemas.direct_payment import PaymentMethodOut, PaymentMethodsIn, PaymentRequestOut, RejectIn
from app.services import direct_payments as service

router = APIRouter(tags=["direct payments"])
CanPayments = staff_with("payments")


def request_out(r, shop_name: str, customer) -> PaymentRequestOut:
    return PaymentRequestOut(
        id=r.id, shop_id=r.shop_id, shop_name=shop_name, customer_id=r.customer_id, customer_name=customer.name,
        customer_phone=customer.phone, method=r.method, to_number=r.to_number, amount_paisa=r.amount_paisa,
        external_txn_id=r.external_txn_id, sender_number=r.sender_number, paid_at=r.paid_at, note=r.note,
        status=r.status, rejection_reason=r.rejection_reason, created_at=r.created_at, decided_at=r.decided_at)


@router.get("/shop/payment-methods", response_model=list[PaymentMethodOut])
def get_methods(ctx: CurrentStaffShop, db: DB):
    return service.list_methods(db, ctx.shop_id)


@router.put("/shop/payment-methods", response_model=list[PaymentMethodOut])
def put_methods(data: PaymentMethodsIn, ctx: CurrentShop, db: DB):
    rows = service.save_methods(db, ctx, data.methods)
    db.commit()
    return rows


@router.get("/payment-requests", response_model=list[PaymentRequestOut])
def list_requests(ctx: CanPayments, db: DB, status: str | None = None):
    return [request_out(r, ctx.shop.shop_name, c) for r, c in service.shop_requests(db, ctx, status)]


def _decided(db, ctx, r) -> PaymentRequestOut:
    db.commit()
    return request_out(r, ctx.shop.shop_name, db.get(Customer, r.customer_id))


@router.post("/payment-requests/{request_id}/verify", response_model=PaymentRequestOut)
def verify(request_id: str, ctx: CanPayments, db: DB):
    return _decided(db, ctx, service.verify(db, ctx, request_id))


@router.post("/payment-requests/{request_id}/reject", response_model=PaymentRequestOut)
def reject(request_id: str, data: RejectIn, ctx: CanPayments, db: DB):
    return _decided(db, ctx, service.reject(db, ctx, request_id, data.reason))
