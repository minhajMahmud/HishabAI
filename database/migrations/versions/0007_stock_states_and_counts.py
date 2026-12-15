"""stock states, before/after balances and stock counts; ledger made append-only

Revision ID: 0007
Revises: 0006
Create Date: 2026-12-14
"""
import sqlalchemy as sa
from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None

OPEN = "status IN ('counting', 'submitted')"


def upgrade() -> None:
    # Additive. Every existing movement becomes `sellable`, so each product's stock (the sum) is unchanged.
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.add_column(sa.Column("state", sa.String(length=12), server_default="sellable", nullable=False))
        batch_op.add_column(sa.Column("before_quantity", sa.Numeric(14, 3), nullable=True))
        batch_op.add_column(sa.Column("after_quantity", sa.Numeric(14, 3), nullable=True))
        batch_op.add_column(sa.Column("reference_type", sa.String(length=20), nullable=True))
        batch_op.add_column(sa.Column("reference_id", sa.String(length=36), nullable=True))
        batch_op.create_check_constraint("ck_movements_state", "state IN ('sellable', 'damaged', 'quarantined')")
        batch_op.create_index("ix_movements_shop_time", ["shop_id", "occurred_at"])
        batch_op.create_index(batch_op.f("ix_inventory_movements_reference_id"), ["reference_id"])

    op.create_table(
        "stock_counts",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("shop_id", sa.String(length=36), nullable=False),
        sa.Column("status", sa.String(length=10), nullable=False),
        sa.Column("note", sa.String(length=500), nullable=False),
        sa.Column("created_by", sa.String(length=36), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("decided_by", sa.String(length=36), nullable=True),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("decision_note", sa.String(length=255), nullable=False),
        sa.CheckConstraint("status IN ('counting', 'submitted', 'approved', 'rejected')",
                           name="ck_stock_counts_status"),
        sa.ForeignKeyConstraint(["shop_id"], ["shops.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["created_by"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["decided_by"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_stock_counts_shop_id", "stock_counts", ["shop_id"])
    op.create_index("uq_stock_counts_open", "stock_counts", ["shop_id"], unique=True,
                    postgresql_where=sa.text(OPEN), sqlite_where=sa.text(OPEN))
    op.create_table(
        "stock_count_lines",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("shop_id", sa.String(length=36), nullable=False),
        sa.Column("count_id", sa.String(length=36), nullable=False),
        sa.Column("product_id", sa.String(length=36), nullable=False),
        sa.Column("system_quantity", sa.Numeric(14, 3), nullable=False),
        sa.Column("expected_quantity", sa.Numeric(14, 3), nullable=True),
        sa.Column("counted_quantity", sa.Numeric(14, 3), nullable=True),
        sa.Column("counted_by", sa.String(length=36), nullable=True),
        sa.Column("counted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("counted_quantity >= 0", name="ck_stock_count_lines_counted"),
        sa.ForeignKeyConstraint(["shop_id"], ["shops.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["count_id"], ["stock_counts.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["product_id"], ["products.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["counted_by"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_stock_count_lines_shop_id", "stock_count_lines", ["shop_id"])
    op.create_index("ix_stock_count_lines_product_id", "stock_count_lines", ["product_id"])
    op.create_index("uq_stock_count_lines_product", "stock_count_lines", ["count_id", "product_id"], unique=True)

    if op.get_bind().dialect.name == "postgresql":
        op.execute("""
            CREATE FUNCTION inventory_movements_append_only() RETURNS trigger AS $$
            BEGIN
                RAISE EXCEPTION 'inventory_movements is append-only; record a reversing movement instead';
            END;
            $$ LANGUAGE plpgsql""")
        op.execute("""
            CREATE TRIGGER trg_inventory_movements_append_only
            BEFORE UPDATE OR DELETE ON inventory_movements
            FOR EACH ROW EXECUTE FUNCTION inventory_movements_append_only()""")


def downgrade() -> None:
    bind = op.get_bind()
    # Without `state`, damaged and quarantined rows would be summed as sellable stock.
    if bind.scalar(sa.text("SELECT count(*) FROM inventory_movements WHERE state <> 'sellable'")):
        raise RuntimeError("Cannot downgrade: damaged or quarantined stock has been recorded.")
    if bind.dialect.name == "postgresql":
        op.execute("DROP TRIGGER trg_inventory_movements_append_only ON inventory_movements")
        op.execute("DROP FUNCTION inventory_movements_append_only()")
    op.drop_table("stock_count_lines")
    op.drop_table("stock_counts")
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.drop_index(batch_op.f("ix_inventory_movements_reference_id"))
        batch_op.drop_index("ix_movements_shop_time")
        batch_op.drop_constraint("ck_movements_state", type_="check")
        for column in ("reference_id", "reference_type", "after_quantity", "before_quantity", "state"):
            batch_op.drop_column(column)
