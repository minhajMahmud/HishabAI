from datetime import datetime
from typing import Literal

from fastapi import APIRouter, Response

from app.api.deps import DB, CurrentShop, CurrentStaffShop, staff_with
from app.schemas.business import (
    CancelIn,
    CorrectIn,
    DueAdjustIn,
    LedgerOut,
    PaymentIn,
    PaymentOut,
    ReturnIn,
    TransactionIn,
    TransactionOut,
)
from app.services import ledger, payments, transactions

router = APIRouter(prefix="/transactions", tags=["transactions"])
payments_router = APIRouter(prefix="/payments", tags=["payments"])
CanPay = staff_with("payments")
CanCorrect = staff_with("corrections")


@router.post("", response_model=TransactionOut, status_code=201)
def create_transaction(data: TransactionIn, ctx: CurrentStaffShop, db: DB, response: Response):
    ctx.require("sales" if data.kind == "sale" else "purchases")
    transaction, duplicate = transactions.create(db, ctx, data)
    db.commit()
    if duplicate:
        response.status_code = 200
    return transactions.to_out(transaction, duplicate)


@router.get("", response_model=list[TransactionOut])
def list_transactions(ctx: CurrentStaffShop, db: DB, kind: Literal["sale", "purchase", "expense", "saleReturn", "purchaseReturn"] | None = None,
                      status: Literal["CONFIRMED", "CANCELLED"] | None = None, customer_id: str | None = None,
                      supplier_id: str | None = None, start: datetime | None = None, end: datetime | None = None,
                      limit: int = 100, offset: int = 0):
    rows = transactions.list_transactions(db, ctx, kind=kind, status=status, customer_id=customer_id,
                                          supplier_id=supplier_id, start=start, end=end, limit=limit, offset=offset)
    return [transactions.to_out(t) for t in rows]


@router.get("/{transaction_id}", response_model=TransactionOut)
def get_transaction(transaction_id: str, ctx: CurrentStaffShop, db: DB):
    return transactions.to_out(transactions.get(db, ctx, transaction_id))


@router.post("/{transaction_id}/cancel", response_model=TransactionOut)
def cancel_transaction(transaction_id: str, data: CancelIn, ctx: CanCorrect, db: DB):
    transaction = transactions.cancel(db, ctx, transaction_id, data.reason)
    db.commit()
    return transactions.to_out(transaction)


@router.post("/{transaction_id}/return", response_model=TransactionOut, status_code=201)
def return_transaction(transaction_id: str, data: ReturnIn, ctx: CanCorrect, db: DB, response: Response):
    returned, duplicate = transactions.return_(db, ctx, transaction_id, data)
    db.commit()
    if duplicate:
        response.status_code = 200
    return transactions.to_out(returned, duplicate)


@router.post("/{transaction_id}/correct", response_model=TransactionOut, status_code=201)
def correct_transaction(transaction_id: str, data: CorrectIn, ctx: CanCorrect, db: DB):
    corrected = transactions.correct(db, ctx, transaction_id, data.reason, data.transaction)
    db.commit()
    return transactions.to_out(corrected)


@payments_router.post("", response_model=PaymentOut, status_code=201)
def record_payment(data: PaymentIn, ctx: CanPay, db: DB, response: Response):
    payment, duplicate = payments.record(db, ctx, data)
    db.commit()
    if duplicate:
        response.status_code = 200
    return payments.to_out(db, payment, duplicate)


@payments_router.get("", response_model=list[PaymentOut])
def list_payments(ctx: CurrentStaffShop, db: DB, direction: Literal["customerReceipt", "supplierPayment"] | None = None,
                  party_id: str | None = None, start: datetime | None = None, end: datetime | None = None):
    return payments.list_payments(db, ctx, direction=direction, party_id=party_id, start=start, end=end)


@payments_router.post("/due-adjustments", response_model=LedgerOut, status_code=201)
def adjust_due(data: DueAdjustIn, ctx: CurrentShop, db: DB):
    entry, _ = payments.adjust_due(db, ctx, data)
    db.commit()
    key = {"customer_id": entry.customer_id} if entry.customer_id else {"supplier_id": entry.supplier_id}
    return payments.ledger_out(entry, ledger.balance(db, ctx.shop_id, **key))
