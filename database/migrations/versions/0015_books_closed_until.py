"""Shop books closing date: entries dated on or before it are refused

Revision ID: 0015
Revises: 0014
Create Date: 2026-12-31
"""
import sqlalchemy as sa
from alembic import op

revision = "0015"
down_revision = "0014"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # One nullable column; existing shops stay open (NULL = nothing closed).
    with op.batch_alter_table("shops") as batch:
        batch.add_column(sa.Column("books_closed_until", sa.Date(), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("shops") as batch:
        batch.drop_column("books_closed_until")
