"""sealed counts per owner-defined pack size (বস্তা ১০ / ২৫ / ৪০ কেজি)

Revision ID: 0013
Revises: 0012
Create Date: 2026-12-30
"""
import sqlalchemy as sa
from alembic import op

revision = "0013"
down_revision = "0012"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive only. '' = the movement moved no sized packs (every existing row); the old pack keeps pack_change.
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.add_column(sa.Column("unit_packs", sa.Text(), nullable=False, server_default=""))


def downgrade() -> None:
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.drop_column("unit_packs")
