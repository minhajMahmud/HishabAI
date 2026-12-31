from datetime import datetime

from fastapi import APIRouter

from app.api.deps import DB, CurrentCustomer
from app.models import Customer, Shop
from app.schemas.customer_portal import (
    LinkedShopOut,
    PortalKhataOut,
    PortalLedgerOut,
    PortalPaymentOut,
    PortalReminderOut,
    PortalSummaryOut,
    PortalTransactionOut,
)
from app.api.direct_payments import request_out
from app.schemas.direct_payment import PaymentMethodOut, PaymentRequestIn, PaymentRequestOut
from app.services import customer_portal as service
from app.services import direct_payments

router = APIRouter(prefix="/customer", tags=["customer portal"])


@router.get("/shops", response_model=list[LinkedShopOut])
def shops(principal: CurrentCustomer, db: DB):
    return service.linked_shops(db, principal.user)


@router.get("/shops/{shop_id}/summary", response_model=PortalSummaryOut)
def summary(shop_id: str, principal: CurrentCustomer, db: DB):
    return service.summary(db, principal.user, shop_id)


@router.get("/shops/{shop_id}/transactions", response_model=list[PortalTransactionOut])
def transactions(shop_id: str, principal: CurrentCustomer, db: DB, start: datetime | None = None,
                 end: datetime | None = None):
    return service.transactions(db, principal.user, shop_id, start, end)


@router.get("/shops/{shop_id}/ledger", response_model=list[PortalLedgerOut])
def ledger(shop_id: str, principal: CurrentCustomer, db: DB):
    return service.ledger_entries(db, principal.user, shop_id)


@router.get("/shops/{shop_id}/payments", response_model=list[PortalPaymentOut])
def payments(shop_id: str, principal: CurrentCustomer, db: DB):
    return service.payments(db, principal.user, shop_id)


@router.get("/transactions", response_model=list[PortalTransactionOut])
def all_transactions(principal: CurrentCustomer, db: DB, shop_id: str | None = None, start: datetime | None = None,
                     end: datetime | None = None):
    return service.all_transactions(db, principal.user, shop_id, start, end)


@router.get("/khata", response_model=list[PortalKhataOut])
def khata(principal: CurrentCustomer, db: DB):
    return service.khata(db, principal.user)


@router.get("/reminders", response_model=list[PortalReminderOut])
def reminders(principal: CurrentCustomer, db: DB):
    return service.reminders(db, principal.user)


@router.post("/reminders/{reminder_id}/read", status_code=204)
def read_reminder(reminder_id: str, principal: CurrentCustomer, db: DB):
    service.read_reminder(db, principal.user, reminder_id)
    db.commit()


@router.get("/shops/{shop_id}/payment-methods", response_model=list[PaymentMethodOut])
def payment_methods(shop_id: str, principal: CurrentCustomer, db: DB):
    service._record_for(db, principal.user, shop_id, "customer")  # only a shop this customer is linked to
    return direct_payments.list_methods(db, shop_id, enabled_only=True)


@router.post("/shops/{shop_id}/payment-requests", response_model=PaymentRequestOut, status_code=201)
def submit_payment(shop_id: str, data: PaymentRequestIn, principal: CurrentCustomer, db: DB):
    r = direct_payments.submit(db, principal.user, shop_id, data)
    db.commit()
    return request_out(r, db.get(Shop, shop_id).shop_name, db.get(Customer, r.customer_id))


@router.get("/payment-requests", response_model=list[PaymentRequestOut])
def my_payment_requests(principal: CurrentCustomer, db: DB):
    return [request_out(r, shop.shop_name, db.get(Customer, r.customer_id))
            for r, shop in direct_payments.customer_requests(db, principal.user)]


@router.post("/payment-requests/{request_id}/cancel", response_model=PaymentRequestOut)
def cancel_payment(request_id: str, principal: CurrentCustomer, db: DB):
    r = direct_payments.cancel(db, principal.user, request_id)
    db.commit()
    return request_out(r, db.get(Shop, r.shop_id).shop_name, db.get(Customer, r.customer_id))
