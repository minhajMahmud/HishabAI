"""owner-defined units per product, line price per typed unit

Revision ID: 0012
Revises: 0011
Create Date: 2026-12-30
"""
import sqlalchemy as sa
from alembic import op

revision = "0012"
down_revision = "0011"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive only. '{}' = no custom units (the product works as before); NULL price = line priced per stock unit.
    with op.batch_alter_table("products") as batch_op:
        batch_op.add_column(sa.Column("unit_config", sa.JSON(), nullable=False, server_default="{}"))
    with op.batch_alter_table("transaction_items") as batch_op:
        batch_op.add_column(sa.Column("entered_price_paisa", sa.BigInteger(), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("transaction_items") as batch_op:
        batch_op.drop_column("entered_price_paisa")
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("unit_config")
