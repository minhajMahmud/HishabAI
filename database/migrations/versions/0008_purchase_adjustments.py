"""discount, tax and other charges on transactions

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

COLUMNS = ("discount_paisa", "tax_paisa", "charges_paisa")


def upgrade() -> None:
    # Additive with default 0: every existing transaction keeps its total (items only, no adjustments).
    with op.batch_alter_table("transactions") as batch_op:
        for name in COLUMNS:
            batch_op.add_column(sa.Column(name, sa.BigInteger(), nullable=False, server_default="0"))
        batch_op.create_check_constraint(
            "ck_transactions_adjustments", "discount_paisa >= 0 AND tax_paisa >= 0 AND charges_paisa >= 0")


def downgrade() -> None:
    with op.batch_alter_table("transactions") as batch_op:
        batch_op.drop_constraint("ck_transactions_adjustments", type_="check")
        for name in reversed(COLUMNS):
            batch_op.drop_column(name)
