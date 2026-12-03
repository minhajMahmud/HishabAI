"""shop district and area (Part 03 onboarding)

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-03
"""
import sqlalchemy as sa
from alembic import op

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive and nullable: existing shops keep working without a district or area.
    with op.batch_alter_table("shops") as batch_op:
        batch_op.add_column(sa.Column("district", sa.String(length=60), nullable=True))
        batch_op.add_column(sa.Column("area", sa.String(length=60), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("shops") as batch_op:
        batch_op.drop_column("area")
        batch_op.drop_column("district")
