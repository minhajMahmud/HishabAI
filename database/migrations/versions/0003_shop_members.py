"""merchant staff: shop membership

Revision ID: 0003
Revises: 0002
Create Date: 2026-12-03
"""
import sqlalchemy as sa
from alembic import op

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive only: a new table; existing owners and customers are unaffected.
    op.create_table(
        "shop_members",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("shop_id", sa.String(length=36), nullable=False),
        sa.Column("user_id", sa.String(length=36), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["shop_id"], ["shops.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id"),
    )
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.create_index(batch_op.f("ix_shop_members_shop_id"), ["shop_id"], unique=False)


def downgrade() -> None:
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.drop_index(batch_op.f("ix_shop_members_shop_id"))
    op.drop_table("shop_members")
