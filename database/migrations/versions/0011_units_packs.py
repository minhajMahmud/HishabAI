"""units on bill lines, sealed packs, pack selling price

Revision ID: 0011
Revises: 0010
Create Date: 2026-12-30
"""
import sqlalchemy as sa
from alembic import op

revision = "0011"
down_revision = "0010"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive only. Old lines keep NULL entered_* (they were typed in the stock unit); old stock counts as loose.
    with op.batch_alter_table("transaction_items") as batch_op:
        batch_op.add_column(sa.Column("entered_quantity", sa.Numeric(14, 3), nullable=True))
        batch_op.add_column(sa.Column("entered_unit", sa.String(length=20), nullable=False, server_default=""))
        batch_op.add_column(sa.Column("unit_factor", sa.Numeric(18, 6), nullable=True))
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.add_column(sa.Column("pack_change", sa.Numeric(14, 3), nullable=False, server_default="0"))
    with op.batch_alter_table("products") as batch_op:
        batch_op.add_column(sa.Column("pack_selling_price_paisa", sa.BigInteger(), nullable=False,
                                      server_default="0"))


def downgrade() -> None:
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("pack_selling_price_paisa")
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.drop_column("pack_change")
    with op.batch_alter_table("transaction_items") as batch_op:
        batch_op.drop_column("unit_factor")
        batch_op.drop_column("entered_unit")
        batch_op.drop_column("entered_quantity")
