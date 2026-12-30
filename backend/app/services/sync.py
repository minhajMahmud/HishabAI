"""FR-SYNC-03/04: apply uploaded offline operations in client order through the same services as the
online API. Each operation commits on its own; APPLIED ops are idempotent by op_id + payload hash."""
import hashlib
import json
from collections.abc import Callable

from pydantic import BaseModel, ValidationError
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.errors import MESSAGES, AppError
from app.core.time import utcnow
from app.models import SyncOperation
from app.schemas.ai import SyncOperationIn, SyncResultOut, SyncStatusOut
from app.schemas.business import (
    CustomerIn,
    DueAdjustIn,
    PaymentIn,
    ProductIn,
    ReturnIn,
    PackOpenIn,
    StockAdjustIn,
    SupplierIn,
    TransactionIn,
)
from app.services import inventory, parties, payments, transactions
from app.services.context import Ctx

MAX_BATCH = 200
# Failures that can succeed later (e.g. a referenced record arrives in a later batch): the client retries.
RETRYABLE = {"ERR-TRANS-003", "ERR-TRANS-005", "ERR-TRANS-017", "ERR-TRANS-019", "ERR-CUST-010", "ERR-SUP-007",
             "ERR-INV-016", "ERR-INV-015", "ERR-PAY-006", "ERR-PAY-007", "ERR-SEC-005"}


class CancelOp(BaseModel):
    id: str
    reason: str


class ReturnOp(ReturnIn):
    transaction_id: str  # the original sale or purchase


class SetActiveOp(BaseModel):
    id: str
    active: bool


def _set_customer_active(db: Session, ctx: Ctx, op: SetActiveOp) -> bool:
    customer = parties.get_customer(db, ctx, op.id)
    parties.save_customer(db, ctx, CustomerIn(id=customer.id, name=customer.name, phone=customer.phone,
                                              address=customer.address, active=op.active))
    return False


def _upsert(save: Callable) -> Callable[[Session, Ctx, BaseModel], bool]:
    def run(db: Session, ctx: Ctx, payload: BaseModel) -> bool:
        save(db, ctx, payload)
        return False  # Upserts converge on replay, so there is no separate duplicate state.
    return run


HANDLERS: dict[str, tuple[type[BaseModel], Callable[[Session, Ctx, BaseModel], bool]]] = {
    "customer.upsert": (CustomerIn, _upsert(parties.save_customer)),
    "customer.set_active": (SetActiveOp, _set_customer_active),
    "supplier.upsert": (SupplierIn, _upsert(parties.save_supplier)),
    "product.upsert": (ProductIn, _upsert(inventory.save_product)),
    "stock.adjust": (StockAdjustIn, lambda db, ctx, p: inventory.adjust_stock(db, ctx, p)[1]),
    "stock.openPack": (PackOpenIn, lambda db, ctx, p: inventory.open_pack(db, ctx, p)[1]),
    "transaction.create": (TransactionIn, lambda db, ctx, p: transactions.create(db, ctx, p, source="sync")[1]),
    "transaction.cancel": (CancelOp, _upsert(lambda db, ctx, p: transactions.cancel(db, ctx, p.id, p.reason))),
    "transaction.return": (ReturnOp, lambda db, ctx, p: transactions.return_(db, ctx, p.transaction_id, p)[1]),
    "payment.create": (PaymentIn, lambda db, ctx, p: payments.record(db, ctx, p)[1]),
    "due.adjust": (DueAdjustIn, lambda db, ctx, p: payments.adjust_due(db, ctx, p)[1]),
}


def _hash(op: SyncOperationIn) -> str:
    return hashlib.sha256(json.dumps([op.type, op.payload], sort_keys=True, default=str).encode()).hexdigest()


def _log(db: Session, ctx: Ctx, op: SyncOperationIn, digest: str, status: str, error_id: str | None) -> None:
    row = db.scalar(select(SyncOperation).where(SyncOperation.shop_id == ctx.shop_id, SyncOperation.op_id == op.op_id))
    if row is None:
        row = SyncOperation(shop_id=ctx.shop_id, op_id=op.op_id, op_type=op.type, payload_hash=digest, attempts=0,
                            client_created_at=op.created_at)
        db.add(row)
    row.attempts += 1
    row.status, row.error_id, row.payload_hash, row.last_attempt_at = status, error_id, digest, utcnow()
    if status == "APPLIED":
        row.applied_at = utcnow()


# Same rules as the REST endpoints: adjusting a due is an owner decision (fraud-sensitive); cancelling and returns
# (refunds) need the `corrections` permission; everything else needs the worker permission the matching endpoint needs.
# None = owner only.
OP_PERMISSION: dict[str, str | None] = {
    "customer.upsert": "customers", "customer.set_active": "customers", "supplier.upsert": "suppliers",
    "product.upsert": "inventory", "stock.adjust": "inventory", "stock.openPack": "inventory", "payment.create": "payments",
    "transaction.cancel": "corrections", "transaction.return": "corrections", "due.adjust": None,
}


def required_permission(op_type: str, payload: BaseModel) -> str | None:
    if op_type == "transaction.create":
        return "sales" if getattr(payload, "kind", None) == "sale" else "purchases"
    return OP_PERMISSION[op_type]


def apply_batch(db: Session, ctx: Ctx, operations: list[SyncOperationIn], *,
                is_owner: bool = True, permissions: frozenset[str] = frozenset()) -> list[SyncResultOut]:
    if len(operations) > MAX_BATCH:
        raise AppError("ERR-API-413", 413)
    results = []
    for op in operations:
        digest = _hash(op)
        done = db.scalar(select(SyncOperation).where(SyncOperation.shop_id == ctx.shop_id,
                                                     SyncOperation.op_id == op.op_id,
                                                     SyncOperation.status == "APPLIED"))
        if done is not None:
            same = done.payload_hash == digest
            results.append(SyncResultOut(op_id=op.op_id, status="DUPLICATE" if same else "FAILED",
                                         error_id=None if same else "ERR-SYNC-004",
                                         message=None if same else MESSAGES["ERR-SYNC-004"]))
            continue
        handler = HANDLERS.get(op.type)
        try:
            if handler is None:
                raise AppError("ERR-SYNC-004")
            model, run = handler
            try:
                payload = model.model_validate(op.payload)
            except ValidationError:
                raise AppError("ERR-SYNC-004") from None
            if not is_owner:
                needed = required_permission(op.type, payload)
                if needed is None or needed not in permissions:
                    raise AppError("ERR-SEC-002", 403)
            duplicate = run(db, ctx, payload)
            _log(db, ctx, op, digest, "APPLIED", None)
            db.commit()
            results.append(SyncResultOut(op_id=op.op_id, status="DUPLICATE" if duplicate else "SYNCED"))
        except IntegrityError:
            # The same op arrived twice at once (PostgreSQL): the other request won the insert.
            db.rollback()
            won = db.scalar(select(SyncOperation.payload_hash).where(SyncOperation.shop_id == ctx.shop_id,
                                                                     SyncOperation.op_id == op.op_id,
                                                                     SyncOperation.status == "APPLIED"))
            db.commit()
            results.append(SyncResultOut(op_id=op.op_id, status="DUPLICATE") if won == digest else
                           SyncResultOut(op_id=op.op_id, status="FAILED", error_id="ERR-SEC-005",
                                         message=MESSAGES["ERR-SEC-005"], retryable=True))
        except AppError as error:
            db.rollback()
            _log(db, ctx, op, digest, "FAILED", error.error_id)
            db.commit()
            results.append(SyncResultOut(op_id=op.op_id, status="FAILED", error_id=error.error_id,
                                         message=MESSAGES.get(error.error_id, error.error_id),
                                         retryable=error.error_id in RETRYABLE))
    return results


def status(db: Session, ctx: Ctx) -> SyncStatusOut:
    counts = dict(db.execute(select(SyncOperation.status, func.count()).where(SyncOperation.shop_id == ctx.shop_id)
                             .group_by(SyncOperation.status)).all())
    last = db.scalar(select(func.max(SyncOperation.applied_at)).where(SyncOperation.shop_id == ctx.shop_id))
    return SyncStatusOut(applied=counts.get("APPLIED", 0), failed=counts.get("FAILED", 0), last_applied_at=last)
