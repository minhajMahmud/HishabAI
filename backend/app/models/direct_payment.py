"""Direct bKash/Nagad payments: the shop's receiving numbers and the customer's "I sent it" claims.

No payment gateway. A request is only the customer's word; money enters the books only when the shop
verifies it, as an ordinary Payment through the one ledger (payment_id links the two)."""
from datetime import datetime

from sqlalchemy import BigInteger, Boolean, CheckConstraint, DateTime, ForeignKey, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.database.session import Base
from app.models.business import shop_fk
from app.models.common import created_column, id_column


class ShopPaymentMethod(Base):
    __tablename__ = "shop_payment_methods"
    __table_args__ = (
        UniqueConstraint("shop_id", "method", name="uq_shop_payment_method"),
        CheckConstraint("method IN ('bkash', 'nagad')", name="ck_shop_payment_method"),
        CheckConstraint("account_type IN ('personal', 'merchant', 'agent')", name="ck_shop_payment_account_type"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    method: Mapped[str] = mapped_column(String(10))
    account_number: Mapped[str] = mapped_column(String(11))  # 01XXXXXXXXX; never a PIN or password
    account_type: Mapped[str] = mapped_column(String(10), default="personal")
    holder_name: Mapped[str] = mapped_column(String(100), default="")
    instructions: Mapped[str] = mapped_column(String(300), default="")
    enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    updated_at: Mapped[datetime] = created_column()


class PaymentRequest(Base):
    __tablename__ = "payment_requests"
    __table_args__ = (
        # One wallet transaction ID per shop and service: the same ID submitted twice is the same payment.
        UniqueConstraint("shop_id", "method", "external_txn_id", name="uq_payment_request_txn"),
        CheckConstraint("amount_paisa > 0", name="ck_payment_request_amount"),
        CheckConstraint("status IN ('pending', 'verified', 'rejected', 'cancelled')", name="ck_payment_request_status"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    customer_id: Mapped[str] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    method: Mapped[str] = mapped_column(String(10))
    to_number: Mapped[str] = mapped_column(String(11))  # the shop number shown when it was sent
    amount_paisa: Mapped[int] = mapped_column(BigInteger)
    external_txn_id: Mapped[str] = mapped_column(String(30))
    sender_number: Mapped[str] = mapped_column(String(11), default="")
    paid_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    note: Mapped[str] = mapped_column(String(300), default="")
    status: Mapped[str] = mapped_column(String(10), default="pending", index=True)
    rejection_reason: Mapped[str] = mapped_column(String(300), default="")
    payment_id: Mapped[str | None] = mapped_column(ForeignKey("payments.id", ondelete="RESTRICT"), unique=True)
    decided_by: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = created_column()
