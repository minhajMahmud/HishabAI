"""role alignment: worker role, member status and permissions, shop status

Revision ID: 0004
Revises: 0003
Create Date: 2026-12-03
"""
import sqlalchemy as sa
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None

# Existing staff keep the access they had before permissions existed (daily operations except voice/OCR/reports).
LEGACY_PERMISSIONS = '["sales", "purchases", "customers", "suppliers", "inventory", "payments"]'


def upgrade() -> None:
    # Staff accounts were stored as role "merchant"; the SRS uses "merchant" for the registering shop owner.
    op.execute("UPDATE users SET role = 'worker' WHERE role = 'merchant'")
    with op.batch_alter_table("shops") as batch_op:
        batch_op.add_column(sa.Column("status", sa.String(length=10), server_default="active", nullable=False))
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.add_column(sa.Column("status", sa.String(length=10), server_default="active", nullable=False))
        batch_op.add_column(sa.Column("permissions", sa.JSON(), server_default=sa.text("'[]'"), nullable=True))
    op.execute(f"UPDATE shop_members SET permissions = '{LEGACY_PERMISSIONS}'")
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.alter_column("permissions", existing_type=sa.JSON(), nullable=False, server_default=None)


def downgrade() -> None:
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.drop_column("permissions")
        batch_op.drop_column("status")
    with op.batch_alter_table("shops") as batch_op:
        batch_op.drop_column("status")
    op.execute("UPDATE users SET role = 'merchant' WHERE role = 'worker'")
