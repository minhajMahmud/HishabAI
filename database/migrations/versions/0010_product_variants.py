"""product variants, brand and pack size

Revision ID: 0010
Revises: 0009
Create Date: 2026-12-22
"""
import sqlalchemy as sa
from alembic import op

revision = "0010"
down_revision = "0009"
branch_labels = None
depends_on = None

COLUMNS = (("base_name", 100), ("variant", 100), ("brand", 60), ("pack_unit", 20))


def upgrade() -> None:
    # Additive with defaults: existing products become stand-alone products with no pack.
    # Skips existing columns: this was revision 0008 on another branch, so some databases already have them.
    have = {c["name"] for c in sa.inspect(op.get_bind()).get_columns("products")}
    with op.batch_alter_table("products") as batch_op:
        for name, length in COLUMNS:
            if name not in have:
                batch_op.add_column(sa.Column(name, sa.String(length=length), nullable=False, server_default=""))
        if "pack_quantity" not in have:
            batch_op.add_column(sa.Column("pack_quantity", sa.Numeric(14, 3), nullable=False, server_default="0"))


def downgrade() -> None:
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("pack_quantity")
        for name, _ in reversed(COLUMNS):
            batch_op.drop_column(name)
