"""worker designation and employee code (Part 05 worker management)

Revision ID: 0006
Revises: 0005
Create Date: 2026-12-03
"""
import sqlalchemy as sa
from alembic import op

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive and nullable: existing memberships keep working without a designation or code.
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.add_column(sa.Column("designation", sa.String(length=40), nullable=True))
        batch_op.add_column(sa.Column("employee_code", sa.String(length=20), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("shop_members") as batch_op:
        batch_op.drop_column("employee_code")
        batch_op.drop_column("designation")
