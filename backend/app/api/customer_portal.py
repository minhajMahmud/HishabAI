from datetime import datetime

from fastapi import APIRouter

from app.api.deps import DB, CurrentCustomer
from app.schemas.customer_portal import (
    LinkedShopOut,
    PortalLedgerOut,
    PortalPaymentOut,
    PortalSummaryOut,
    PortalTransactionOut,
)
from app.services import customer_portal as service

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
