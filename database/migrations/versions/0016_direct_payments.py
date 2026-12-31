"""Direct bKash/Nagad payments: shop receiving numbers and customer payment requests

Revision ID: 0016
Revises: 0015
Create Date: 2027-01-01
"""
import sqlalchemy as sa
from alembic import op

revision = "0016"
down_revision = "0015"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Two new tables only; no existing row is changed.
    op.create_table(
        "shop_payment_methods",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("shop_id", sa.String(36), sa.ForeignKey("shops.id", ondelete="RESTRICT"), nullable=False),
        sa.Column("method", sa.String(10), nullable=False),
        sa.Column("account_number", sa.String(11), nullable=False),
        sa.Column("account_type", sa.String(10), nullable=False),
        sa.Column("holder_name", sa.String(100), nullable=False),
        sa.Column("instructions", sa.String(300), nullable=False),
        sa.Column("enabled", sa.Boolean(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("shop_id", "method", name="uq_shop_payment_method"),
        sa.CheckConstraint("method IN ('bkash', 'nagad')", name="ck_shop_payment_method"),
        sa.CheckConstraint("account_type IN ('personal', 'merchant', 'agent')", name="ck_shop_payment_account_type"),
    )
    op.create_index("ix_shop_payment_methods_shop_id", "shop_payment_methods", ["shop_id"])
    op.create_table(
        "payment_requests",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("shop_id", sa.String(36), sa.ForeignKey("shops.id", ondelete="RESTRICT"), nullable=False),
        sa.Column("customer_id", sa.String(36), sa.ForeignKey("customers.id", ondelete="RESTRICT"), nullable=False),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("users.id", ondelete="RESTRICT"), nullable=False),
        sa.Column("method", sa.String(10), nullable=False),
        sa.Column("to_number", sa.String(11), nullable=False),
        sa.Column("amount_paisa", sa.BigInteger(), nullable=False),
        sa.Column("external_txn_id", sa.String(30), nullable=False),
        sa.Column("sender_number", sa.String(11), nullable=False),
        sa.Column("paid_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("note", sa.String(300), nullable=False),
        sa.Column("status", sa.String(10), nullable=False),
        sa.Column("rejection_reason", sa.String(300), nullable=False),
        sa.Column("payment_id", sa.String(36), sa.ForeignKey("payments.id", ondelete="RESTRICT"), unique=True),
        sa.Column("decided_by", sa.String(36), sa.ForeignKey("users.id", ondelete="RESTRICT")),
        sa.Column("decided_at", sa.DateTime(timezone=True)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("shop_id", "method", "external_txn_id", name="uq_payment_request_txn"),
        sa.CheckConstraint("amount_paisa > 0", name="ck_payment_request_amount"),
        sa.CheckConstraint("status IN ('pending', 'verified', 'rejected', 'cancelled')", name="ck_payment_request_status"),
    )
    op.create_index("ix_payment_requests_shop_id", "payment_requests", ["shop_id"])
    op.create_index("ix_payment_requests_customer_id", "payment_requests", ["customer_id"])
    op.create_index("ix_payment_requests_status", "payment_requests", ["status"])


def downgrade() -> None:
    op.drop_table("payment_requests")
    op.drop_table("shop_payment_methods")
