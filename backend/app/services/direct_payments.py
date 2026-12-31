"""Direct bKash/Nagad payments without a gateway.

The shop lists its own receiving numbers; the customer sends money in their wallet app and reports the
transaction ID here. That report (a PaymentRequest) never touches the books. Only the shop's verification
records the money, as an ordinary customer receipt through payments.record (one ledger, one Payment)."""
import re
from datetime import timedelta

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.core.validators import is_mobile
from app.models import Customer, Notification, PaymentRequest, Shop, ShopPaymentMethod, User
from app.schemas.business import PaymentIn
from app.services import ledger, payments
from app.services.audit import audit
from app.services.context import Ctx
from app.services.customer_portal import _record_for, _records

METHODS = ("bkash", "nagad")
ACCOUNT_TYPES = ("personal", "merchant", "agent")
# Shown in the customer's portal as notifications (never in the shop's own list).
VERIFIED, REJECTED = "payment_verified", "payment_rejected"


def normalize_mobile(text: str) -> str:
    """'+880 1711-234567' / '8801711234567' / '01711234567' -> '01711234567'; '' stays ''."""
    digits = re.sub(r"\D", "", text or "")
    if digits.startswith("880"):
        digits = digits[2:]
    return digits


def _mobile(text: str, error_id: str, required: bool = True) -> str:
    number = normalize_mobile(text)
    if not number and not required:
        return ""
    if not is_mobile(number):
        raise AppError(error_id)
    return number


# --- shop settings ---------------------------------------------------------------------------------------

def list_methods(db: Session, shop_id: str, enabled_only: bool = False) -> list[ShopPaymentMethod]:
    q = select(ShopPaymentMethod).where(ShopPaymentMethod.shop_id == shop_id)
    if enabled_only:
        q = q.where(ShopPaymentMethod.enabled.is_(True))
    return sorted(db.scalars(q), key=lambda m: METHODS.index(m.method))


def save_methods(db: Session, ctx: Ctx, items: list) -> list[ShopPaymentMethod]:
    """Owner only (checked by the route). Each item replaces that service's settings; numbers are normalized."""
    current = {m.method: m for m in list_methods(db, ctx.shop_id)}
    for item in items:
        if item.method not in METHODS:
            raise AppError("ERR-PAYREQ-001")
        if item.account_type not in ACCOUNT_TYPES:
            raise AppError("ERR-PAYREQ-001")
        number = _mobile(item.account_number, "ERR-PAYREQ-003", required=item.enabled)
        row = current.get(item.method)
        if row is None:
            if not number:
                continue  # turned off and never set: nothing to keep
            row = ShopPaymentMethod(shop_id=ctx.shop_id, method=item.method)
            db.add(row)
        before = row.account_number
        row.account_number = number or row.account_number
        row.account_type, row.enabled = item.account_type, item.enabled
        row.holder_name, row.instructions = item.holder_name.strip()[:100], item.instructions.strip()[:300]
        row.updated_at = utcnow()
        # Who changed a receiving number, and from what: customers' money goes to it.
        audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="payment_method.save", entity_type="shop",
              entity_id=ctx.shop_id, method=item.method, enabled=item.enabled,
              number_changed=(before or "") != row.account_number or None)
    db.flush()
    return list_methods(db, ctx.shop_id)


# --- customer side ---------------------------------------------------------------------------------------

def submit(db: Session, user: User, shop_id: str, data) -> PaymentRequest:
    record = _record_for(db, user, shop_id, "customer")
    shop = db.get(Shop, shop_id)
    if shop.status != "active":
        raise AppError("ERR-PAYREQ-007", 409)
    method = next((m for m in list_methods(db, shop_id, True) if m.method == data.method), None)
    if method is None:
        raise AppError("ERR-PAYREQ-001")
    if data.amount_paisa <= 0:
        raise AppError("ERR-PAY-005")
    if data.amount_paisa > ledger.balance(db, shop_id, customer_id=record.id):
        raise AppError("ERR-PAY-006", 409)  # more than is owed: the shop could not record it either
    txn = re.sub(r"[\s-]", "", data.external_txn_id).upper()
    if not re.fullmatch(r"[A-Z0-9]{6,30}", txn):
        raise AppError("ERR-PAYREQ-005")
    paid_at = as_utc(data.paid_at) if data.paid_at else utcnow()
    if paid_at > utcnow() + timedelta(minutes=5) or paid_at < utcnow() - timedelta(days=60):
        raise AppError("ERR-PAYREQ-006")
    request = PaymentRequest(shop_id=shop_id, customer_id=record.id, user_id=user.id, method=data.method,
                             to_number=method.account_number, amount_paisa=data.amount_paisa, external_txn_id=txn,
                             sender_number=_mobile(data.sender_number, "ERR-PAYREQ-003", required=False),
                             paid_at=paid_at, note=data.note.strip()[:300])
    db.add(request)
    try:
        db.flush()  # the unique (shop, method, txn) index settles two identical submissions at once
    except IntegrityError:
        db.rollback()
        raise AppError("ERR-PAYREQ-002", 409) from None
    audit(db, shop_id=shop_id, user_id=user.id, action="payment_request.submit", entity_type="payment_request",
          entity_id=request.id, amount_paisa=request.amount_paisa, method=request.method)
    return request


def customer_requests(db: Session, user: User) -> list[tuple[PaymentRequest, Shop]]:
    ids = {c.id: shop for c, shop in _records(db, user, "customer")}
    if not ids:
        return []
    rows = db.scalars(select(PaymentRequest).where(PaymentRequest.customer_id.in_(ids))
                      .order_by(PaymentRequest.created_at.desc()).limit(200))
    return [(r, ids[r.customer_id]) for r in rows]


def cancel(db: Session, user: User, request_id: str) -> PaymentRequest:
    request = next((r for r, _ in customer_requests(db, user) if r.id == request_id), None)
    if request is None:
        raise AppError("ERR-SEC-004", 404)
    if request.status != "pending":
        raise AppError("ERR-PAYREQ-004", 409)
    request.status, request.decided_at = "cancelled", utcnow()
    return request


# --- shop side -------------------------------------------------------------------------------------------

def shop_requests(db: Session, ctx: Ctx, status: str | None = None) -> list[tuple[PaymentRequest, Customer]]:
    q = (select(PaymentRequest, Customer).join(Customer, Customer.id == PaymentRequest.customer_id)
         .where(PaymentRequest.shop_id == ctx.shop_id))
    if status:
        q = q.where(PaymentRequest.status == status)
    return list(db.execute(q.order_by(PaymentRequest.created_at.desc()).limit(200)).all())


def _pending(db: Session, ctx: Ctx, request_id: str) -> PaymentRequest:
    request = db.scalar(select(PaymentRequest).where(PaymentRequest.id == request_id).with_for_update())
    if request is None or request.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 404)  # another shop's request looks the same as none
    if request.status != "pending":
        raise AppError("ERR-PAYREQ-004", 409)  # already verified, rejected or cancelled: never twice
    return request


def _notify(db: Session, request: PaymentRequest, kind: str) -> None:
    shop = db.get(Shop, request.shop_id)
    db.add(Notification(shop_id=request.shop_id, type=kind, target_id=request.customer_id,
                        target_name=shop.shop_name[:100], amount_paisa=request.amount_paisa))


def verify(db: Session, ctx: Ctx, request_id: str) -> PaymentRequest:
    """The shop saw the money in its own wallet statement: record it once, as a customer receipt."""
    request = _pending(db, ctx, request_id)
    label = "bKash" if request.method == "bkash" else "Nagad"
    # The Payment takes the request's ID: payments.record treats a repeat as the same payment, not a second one.
    payment, _ = payments.record(db, ctx, PaymentIn(
        id=request.id, direction="customerReceipt", party_id=request.customer_id, amount_paisa=request.amount_paisa,
        method="MOBILE_BANKING", reference=f"{label} {request.external_txn_id}",
        note=request.note or f"{label} → {request.to_number}", occurred_at=request.paid_at))
    request.status, request.payment_id = "verified", payment.id
    request.decided_by, request.decided_at = ctx.user_id, utcnow()
    _notify(db, request, VERIFIED)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="payment_request.verify",
          entity_type="payment_request", entity_id=request.id, payment_id=payment.id)
    return request


def reject(db: Session, ctx: Ctx, request_id: str, reason: str) -> PaymentRequest:
    reason = reason.strip()
    if not reason:
        raise AppError("ERR-PAYREQ-008")
    request = _pending(db, ctx, request_id)
    request.status, request.rejection_reason = "rejected", reason[:300]
    request.decided_by, request.decided_at = ctx.user_id, utcnow()
    _notify(db, request, REJECTED)
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="payment_request.reject",
          entity_type="payment_request", entity_id=request.id)
    return request
