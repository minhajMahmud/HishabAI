"""product variants, brand and pack size

Revision ID: 0008
Revises: 0007
Create Date: 2026-12-22
"""
import sqlalchemy as sa
from alembic import op

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None

COLUMNS = (("base_name", 100), ("variant", 100), ("brand", 60), ("pack_unit", 20))


def upgrade() -> None:
    # Additive with defaults: existing products become stand-alone products with no pack.
    with op.batch_alter_table("products") as batch_op:
        for name, length in COLUMNS:
            batch_op.add_column(sa.Column(name, sa.String(length=length), nullable=False, server_default=""))
        batch_op.add_column(sa.Column("pack_quantity", sa.Numeric(14, 3), nullable=False, server_default="0"))


def downgrade() -> None:
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("pack_quantity")
        for name, _ in reversed(COLUMNS):
            batch_op.drop_column(name)
