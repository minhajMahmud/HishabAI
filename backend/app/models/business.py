"""Shop-scoped bookkeeping records. Every table carries shop_id; services filter by the caller's shop."""
from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    String,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.time import utcnow
from app.database.session import Base
from app.models.common import Quantity, created_column, id_column


def shop_fk() -> Mapped[str]:
    return mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"), index=True)


class Customer(Base):
    __tablename__ = "customers"
    __table_args__ = (
        Index("ix_customers_shop_name", "shop_id", "name"),
        # ERR-CUST-004: a non-empty mobile number belongs to one customer per shop.
        Index(
            "uq_customers_shop_phone",
            "shop_id",
            "phone",
            unique=True,
            postgresql_where=text("phone <> ''"),
            sqlite_where=text("phone <> ''"),
        ),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    name: Mapped[str] = mapped_column(String(100))
    phone: Mapped[str] = mapped_column(String(11), default="")
    address: Mapped[str] = mapped_column(String(500), default="")
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = created_column()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class Supplier(Base):
    __tablename__ = "suppliers"
    __table_args__ = (
        Index("ix_suppliers_shop_name", "shop_id", "name"),
        Index(
            "uq_suppliers_shop_phone",
            "shop_id",
            "phone",
            unique=True,
            postgresql_where=text("phone <> ''"),
            sqlite_where=text("phone <> ''"),
        ),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    name: Mapped[str] = mapped_column(String(100))
    contact_person: Mapped[str] = mapped_column(String(100), default="")
    phone: Mapped[str] = mapped_column(String(11), default="")
    email: Mapped[str] = mapped_column(String(150), default="")
    address: Mapped[str] = mapped_column(String(500), default="")
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = created_column()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class Product(Base):
    """Current stock is NOT stored here: it is the sum of inventory_movements (FR-INV-02)."""

    __tablename__ = "products"
    __table_args__ = (
        Index("uq_products_shop_name", "shop_id", "name_key", unique=True),
        CheckConstraint("purchase_price_paisa >= 0", name="ck_products_purchase_price"),
        CheckConstraint("selling_price_paisa > 0", name="ck_products_selling_price"),
        CheckConstraint("minimum_stock >= 0", name="ck_products_minimum_stock"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    name: Mapped[str] = mapped_column(String(100))
    # Case-folded name for the per-shop duplicate rule (ERR-INV-003).
    name_key: Mapped[str] = mapped_column(String(100))
    category: Mapped[str] = mapped_column(String(50))
    unit: Mapped[str] = mapped_column(String(20))
    purchase_price_paisa: Mapped[int] = mapped_column(BigInteger)
    selling_price_paisa: Mapped[int] = mapped_column(BigInteger)
    minimum_stock: Mapped[Decimal] = mapped_column(Quantity, default=0)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = created_column()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class PriceHistory(Base):
    __tablename__ = "price_history"
    __table_args__ = (Index("ix_price_history_product", "shop_id", "product_id", "effective_at"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    product_id: Mapped[str] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"))
    purchase_price_paisa: Mapped[int] = mapped_column(BigInteger)
    selling_price_paisa: Mapped[int] = mapped_column(BigInteger)
    effective_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    source: Mapped[str] = mapped_column(String(20))  # product_update | purchase


class Transaction(Base):
    """Sale, purchase or expense (expenses live here; there is no separate expense table).
    Confirmed rows are never deleted: cancellation and correction keep the original (FR-TRANS-05)."""

    __tablename__ = "transactions"
    __table_args__ = (
        Index("ix_transactions_shop_time", "shop_id", "occurred_at"),
        CheckConstraint("kind IN ('sale', 'purchase', 'expense')", name="ck_transactions_kind"),
        CheckConstraint("total_paisa >= 0 AND paid_paisa >= 0 AND paid_paisa <= total_paisa", name="ck_transactions_amounts"),
        CheckConstraint("due_paisa = total_paisa - paid_paisa", name="ck_transactions_due"),
        CheckConstraint("status IN ('CONFIRMED', 'CANCELLED')", name="ck_transactions_status"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    kind: Mapped[str] = mapped_column(String(10))
    customer_id: Mapped[str | None] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    supplier_id: Mapped[str | None] = mapped_column(ForeignKey("suppliers.id", ondelete="RESTRICT"), index=True)
    party_name: Mapped[str | None] = mapped_column(String(100))
    total_paisa: Mapped[int] = mapped_column(BigInteger)
    paid_paisa: Mapped[int] = mapped_column(BigInteger)
    due_paisa: Mapped[int] = mapped_column(BigInteger)
    payment_method: Mapped[str] = mapped_column(String(20))
    expense_category: Mapped[str] = mapped_column(String(50), default="")
    note: Mapped[str] = mapped_column(String(500), default="")
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    source: Mapped[str] = mapped_column(String(10), default="manual")  # manual | voice | ocr | sync
    status: Mapped[str] = mapped_column(String(10), default="CONFIRMED")
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    cancel_reason: Mapped[str | None] = mapped_column(String(255))
    corrects_id: Mapped[str | None] = mapped_column(ForeignKey("transactions.id", ondelete="RESTRICT"))
    invoice_id: Mapped[str | None] = mapped_column(ForeignKey("invoice_records.id", ondelete="RESTRICT"))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()
    items: Mapped[list["TransactionItem"]] = relationship(order_by="TransactionItem.position", lazy="selectin")


class TransactionItem(Base):
    __tablename__ = "transaction_items"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="ck_items_quantity"),
        CheckConstraint("unit_price_paisa >= 0 AND total_paisa >= 0", name="ck_items_amounts"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    transaction_id: Mapped[str] = mapped_column(ForeignKey("transactions.id", ondelete="RESTRICT"), index=True)
    product_id: Mapped[str] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"), index=True)
    position: Mapped[int] = mapped_column(default=0)
    quantity: Mapped[Decimal] = mapped_column(Quantity)
    unit_price_paisa: Mapped[int] = mapped_column(BigInteger)
    total_paisa: Mapped[int] = mapped_column(BigInteger)


class InventoryMovement(Base):
    """Append-only stock ledger: the balance of a product in a state is the sum of its rows (a PostgreSQL trigger,
    migration 0007, rejects UPDATE and DELETE). Only `sellable` rows count as stock that can be sold."""

    __tablename__ = "inventory_movements"
    __table_args__ = (
        Index("ix_movements_product", "shop_id", "product_id", "occurred_at"),
        Index("ix_movements_shop_time", "shop_id", "occurred_at"),
        CheckConstraint("state IN ('sellable', 'damaged', 'quarantined')", name="ck_movements_state"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    product_id: Mapped[str] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"))
    transaction_id: Mapped[str | None] = mapped_column(ForeignKey("transactions.id", ondelete="RESTRICT"), index=True)
    quantity_change: Mapped[Decimal] = mapped_column(Quantity)
    # sellable | damaged | quarantined. Moving stock between states writes one row out and one row in.
    state: Mapped[str] = mapped_column(String(12), default="sellable", server_default="sellable")
    # Balance of this product and state around this row, in recording order (occurred_at may be backdated by an
    # offline device). NULL on rows recorded before migration 0007.
    before_quantity: Mapped[Decimal | None] = mapped_column(Quantity)
    after_quantity: Mapped[Decimal | None] = mapped_column(Quantity)
    # What caused the row when it is not a transaction: state_move | stock_count.
    reference_type: Mapped[str | None] = mapped_column(String(20))
    reference_id: Mapped[str | None] = mapped_column(String(36), index=True)
    # sale | purchase | opening | adjustment | cancellation | damaged | quarantined | restored | written_off | recount
    kind: Mapped[str] = mapped_column(String(20))
    reason: Mapped[str] = mapped_column(String(255))
    note: Mapped[str] = mapped_column(String(500), default="")
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()


class StockCount(Base):
    """Physical count of sellable stock. Staff enter quantities; the owner's approval writes the variances to the
    ledger. A shop has one open count at a time, so one difference can never be applied twice."""

    __tablename__ = "stock_counts"
    __table_args__ = (
        Index("uq_stock_counts_open", "shop_id", unique=True,
              postgresql_where=text("status IN ('counting', 'submitted')"),
              sqlite_where=text("status IN ('counting', 'submitted')")),
        CheckConstraint("status IN ('counting', 'submitted', 'approved', 'rejected')", name="ck_stock_counts_status"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    status: Mapped[str] = mapped_column(String(10), default="counting")
    note: Mapped[str] = mapped_column(String(500), default="")
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()
    submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # The owner who approved or rejected it.
    decided_by: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    decision_note: Mapped[str] = mapped_column(String(255), default="")
    lines: Mapped[list["StockCountLine"]] = relationship(lazy="selectin")


class StockCountLine(Base):
    __tablename__ = "stock_count_lines"
    __table_args__ = (
        Index("uq_stock_count_lines_product", "count_id", "product_id", unique=True),
        CheckConstraint("counted_quantity >= 0", name="ck_stock_count_lines_counted"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    count_id: Mapped[str] = mapped_column(ForeignKey("stock_counts.id", ondelete="RESTRICT"))
    product_id: Mapped[str] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"), index=True)
    # Stock when the count started; never changed.
    system_quantity: Mapped[Decimal] = mapped_column(Quantity)
    # Stock at the moment this product was counted. variance = counted - expected, so sales made between the count
    # and its approval are not undone.
    expected_quantity: Mapped[Decimal | None] = mapped_column(Quantity)
    counted_quantity: Mapped[Decimal | None] = mapped_column(Quantity)
    counted_by: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    counted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class Payment(Base):
    __tablename__ = "payments"
    __table_args__ = (
        Index("ix_payments_shop_time", "shop_id", "occurred_at"),
        CheckConstraint("amount_paisa > 0", name="ck_payments_amount"),
        CheckConstraint("direction IN ('customerReceipt', 'supplierPayment')", name="ck_payments_direction"),
        CheckConstraint("(customer_id IS NULL) <> (supplier_id IS NULL)", name="ck_payments_party"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    direction: Mapped[str] = mapped_column(String(20))
    customer_id: Mapped[str | None] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    supplier_id: Mapped[str | None] = mapped_column(ForeignKey("suppliers.id", ondelete="RESTRICT"), index=True)
    party_name: Mapped[str] = mapped_column(String(100))
    amount_paisa: Mapped[int] = mapped_column(BigInteger)
    method: Mapped[str] = mapped_column(String(20))
    reference: Mapped[str] = mapped_column(String(100), default="")
    note: Mapped[str] = mapped_column(String(500), default="")
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()


class LedgerEntry(Base):
    """Customer due / supplier outstanding = sum(delta_paisa) for the party. Append-only."""

    __tablename__ = "ledger_entries"
    __table_args__ = (
        Index("ix_ledger_customer", "shop_id", "customer_id", "occurred_at"),
        Index("ix_ledger_supplier", "shop_id", "supplier_id", "occurred_at"),
        CheckConstraint("(customer_id IS NULL) <> (supplier_id IS NULL)", name="ck_ledger_party"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    customer_id: Mapped[str | None] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"))
    supplier_id: Mapped[str | None] = mapped_column(ForeignKey("suppliers.id", ondelete="RESTRICT"))
    # opening | transaction | payment | adjustment | cancellation
    source_type: Mapped[str] = mapped_column(String(20))
    source_id: Mapped[str | None] = mapped_column(String(36))
    description: Mapped[str] = mapped_column(String(255))
    delta_paisa: Mapped[int] = mapped_column(BigInteger)
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()
