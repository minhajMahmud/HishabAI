"""Merchant portal: the customer portal's read-only view, for a supplier. Shops that saved this account's mobile
number as a supplier show what they bought from the merchant, what they paid and what they still owe."""
from datetime import datetime

from fastapi import APIRouter

from app.api.deps import DB, CurrentMerchant
from app.schemas.customer_portal import (
    LinkedShopOut,
    PortalKhataOut,
    PortalLedgerOut,
    PortalPaymentOut,
    PortalSummaryOut,
    PortalTransactionOut,
)
from app.services import customer_portal as service

router = APIRouter(prefix="/merchant", tags=["merchant portal"])
PARTY = "supplier"


@router.get("/shops", response_model=list[LinkedShopOut])
def shops(principal: CurrentMerchant, db: DB):
    return service.linked_shops(db, principal.user, PARTY)


@router.get("/shops/{shop_id}/summary", response_model=PortalSummaryOut)
def summary(shop_id: str, principal: CurrentMerchant, db: DB):
    return service.summary(db, principal.user, shop_id, PARTY)


@router.get("/shops/{shop_id}/transactions", response_model=list[PortalTransactionOut])
def transactions(shop_id: str, principal: CurrentMerchant, db: DB, start: datetime | None = None,
                 end: datetime | None = None):
    return service.transactions(db, principal.user, shop_id, start, end, party=PARTY)


@router.get("/shops/{shop_id}/ledger", response_model=list[PortalLedgerOut])
def ledger(shop_id: str, principal: CurrentMerchant, db: DB):
    return service.ledger_entries(db, principal.user, shop_id, PARTY)


@router.get("/shops/{shop_id}/payments", response_model=list[PortalPaymentOut])
def payments(shop_id: str, principal: CurrentMerchant, db: DB):
    return service.payments(db, principal.user, shop_id, PARTY)


@router.get("/transactions", response_model=list[PortalTransactionOut])
def all_transactions(principal: CurrentMerchant, db: DB, shop_id: str | None = None, start: datetime | None = None,
                     end: datetime | None = None):
    return service.all_transactions(db, principal.user, shop_id, start, end, party=PARTY)


@router.get("/khata", response_model=list[PortalKhataOut])
def khata(principal: CurrentMerchant, db: DB):
    return service.khata(db, principal.user, PARTY)
