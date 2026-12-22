"""sales and purchase returns linked to the original transaction

Revision ID: 0009
Revises: 0008
Create Date: 2026-12-22
"""
import sqlalchemy as sa
from alembic import op

revision = "0009"
down_revision = "0008"
branch_labels = None
depends_on = None

OLD_KINDS = "kind IN ('sale', 'purchase', 'expense')"
NEW_KINDS = "kind IN ('sale', 'purchase', 'expense', 'saleReturn', 'purchaseReturn')"


def upgrade() -> None:
    # Additive: widen kind (purchaseReturn is 14 chars), allow the two return kinds, add a nullable link.
    with op.batch_alter_table("transactions") as batch_op:
        batch_op.alter_column("kind", type_=sa.String(20), existing_type=sa.String(10), existing_nullable=False)
        batch_op.drop_constraint("ck_transactions_kind", type_="check")
        batch_op.create_check_constraint("ck_transactions_kind", NEW_KINDS)
        batch_op.add_column(sa.Column("returns_id", sa.String(36), nullable=True))
        batch_op.create_foreign_key("fk_transactions_returns_id", "transactions", ["returns_id"], ["id"],
                                    ondelete="RESTRICT")
        batch_op.create_index("ix_transactions_returns_id", ["returns_id"])


def downgrade() -> None:
    # Refuses (check constraint) while return rows exist: cancel or remove them first.
    with op.batch_alter_table("transactions") as batch_op:
        batch_op.drop_index("ix_transactions_returns_id")
        batch_op.drop_constraint("fk_transactions_returns_id", type_="foreignkey")
        batch_op.drop_column("returns_id")
        batch_op.drop_constraint("ck_transactions_kind", type_="check")
        batch_op.create_check_constraint("ck_transactions_kind", OLD_KINDS)
        batch_op.alter_column("kind", type_=sa.String(10), existing_type=sa.String(20), existing_nullable=False)
