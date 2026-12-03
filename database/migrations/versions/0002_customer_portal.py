"""customer portal: user role, phone verification

Revision ID: 0002
Revises: 0001
Create Date: 2026-12-02
"""
import sqlalchemy as sa
from alembic import op

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive only: existing accounts become shop owners, which is what they are today.
    with op.batch_alter_table("users") as batch_op:
        batch_op.add_column(sa.Column("role", sa.String(length=10), nullable=False, server_default="owner"))
        batch_op.add_column(sa.Column("phone_verified_at", sa.DateTime(timezone=True), nullable=True))
    op.create_table(
        "phone_verifications",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("user_id", sa.String(length=36), nullable=False),
        sa.Column("code_hash", sa.String(length=64), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("used_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    with op.batch_alter_table("phone_verifications") as batch_op:
        batch_op.create_index(batch_op.f("ix_phone_verifications_user_id"), ["user_id"], unique=False)


def downgrade() -> None:
    with op.batch_alter_table("phone_verifications") as batch_op:
        batch_op.drop_index(batch_op.f("ix_phone_verifications_user_id"))
    op.drop_table("phone_verifications")
    with op.batch_alter_table("users") as batch_op:
        batch_op.drop_column("phone_verified_at")
        batch_op.drop_column("role")
