"""product photo and usual supplier

Revision ID: 0007
Revises: 0006
Create Date: 2026-12-17
"""
import sqlalchemy as sa
from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Additive and nullable: existing products keep working without a photo or supplier.
    with op.batch_alter_table("products") as batch_op:
        batch_op.add_column(sa.Column("supplier_id", sa.String(length=36), nullable=True))
        batch_op.add_column(sa.Column("image", sa.LargeBinary(), nullable=True))
        batch_op.add_column(sa.Column("image_id", sa.String(length=36), nullable=True))
        batch_op.create_foreign_key("fk_products_supplier", "suppliers", ["supplier_id"], ["id"], ondelete="RESTRICT")


def downgrade() -> None:
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_constraint("fk_products_supplier", type_="foreignkey")
        batch_op.drop_column("image_id")
        batch_op.drop_column("image")
        batch_op.drop_column("supplier_id")
