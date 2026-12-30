"""Shop-scoped bookkeeping records. Every table carries shop_id; services filter by the caller's shop."""
from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    JSON,
    Index,
    LargeBinary,
    Numeric,
    String,
    Text,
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
    supplier_id: Mapped[str | None] = mapped_column(
        ForeignKey("suppliers.id", name="fk_products_supplier", ondelete="RESTRICT"))
    # Small photo, loaded only by its own endpoint. image_id changes with every new photo, so devices know
    # when to download it again.
    image: Mapped[bytes | None] = mapped_column(LargeBinary, deferred=True)
    image_id: Mapped[str | None] = mapped_column(String(36))
    # Variant grouping: "মিনিকেট" (variant) of "চাল" (base_name). Empty base_name = a stand-alone product.
    base_name: Mapped[str] = mapped_column(String(100), default="")
    variant: Mapped[str] = mapped_column(String(100), default="")
    brand: Mapped[str] = mapped_column(String(60), default="")
    # Bought in packs: 1 pack_unit (বস্তা) = pack_quantity units (25 কেজি). Stock is always kept in `unit`.
    pack_unit: Mapped[str] = mapped_column(String(20), default="")
    pack_quantity: Mapped[Decimal] = mapped_column(Quantity, default=0)
    # Price of one whole pack when it differs from pack_quantity x selling price (0 = no separate price).
    pack_selling_price_paisa: Mapped[int] = mapped_column(BigInteger, default=0)
    # Owner-defined units (হালি = 4, ট্রে = 30 ...): data, not schema. See schemas.business.UnitConfig. {} = none.
    unit_config: Mapped[dict] = mapped_column(JSON, default=dict)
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
        CheckConstraint("kind IN ('sale', 'purchase', 'expense', 'saleReturn', 'purchaseReturn')",
                        name="ck_transactions_kind"),
        CheckConstraint("total_paisa >= 0 AND paid_paisa >= 0 AND paid_paisa <= total_paisa", name="ck_transactions_amounts"),
        CheckConstraint("due_paisa = total_paisa - paid_paisa", name="ck_transactions_due"),
        CheckConstraint("status IN ('CONFIRMED', 'CANCELLED')", name="ck_transactions_status"),
        CheckConstraint("discount_paisa >= 0 AND tax_paisa >= 0 AND charges_paisa >= 0",
                        name="ck_transactions_adjustments"),
    )
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    kind: Mapped[str] = mapped_column(String(20))
    customer_id: Mapped[str | None] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    supplier_id: Mapped[str | None] = mapped_column(ForeignKey("suppliers.id", ondelete="RESTRICT"), index=True)
    party_name: Mapped[str | None] = mapped_column(String(100))
    total_paisa: Mapped[int] = mapped_column(BigInteger)
    paid_paisa: Mapped[int] = mapped_column(BigInteger)
    due_paisa: Mapped[int] = mapped_column(BigInteger)
    # Memo adjustments (sales and purchases): total = item lines - discount + tax + charges; stock moves by the items.
    discount_paisa: Mapped[int] = mapped_column(BigInteger, default=0, server_default="0")
    tax_paisa: Mapped[int] = mapped_column(BigInteger, default=0, server_default="0")
    charges_paisa: Mapped[int] = mapped_column(BigInteger, default=0, server_default="0")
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
    # saleReturn / purchaseReturn: the original sale or purchase this row gives back (partly or fully).
    returns_id: Mapped[str | None] = mapped_column(ForeignKey("transactions.id", ondelete="RESTRICT"), index=True)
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
    # What was typed ("1 বস্তা") and the conversion used then; quantity/unit_price are always in the stock unit.
    # Kept so a later pack-size change does not rewrite history. NULL/'' = typed in the stock unit.
    entered_quantity: Mapped[Decimal | None] = mapped_column(Quantity)
    entered_unit: Mapped[str] = mapped_column(String(20), default="")
    unit_factor: Mapped[Decimal | None] = mapped_column(Numeric(18, 6))
    # Price of one typed unit (৳58 a হালি); when set, total = entered_quantity x this, so no rounding drift.
    entered_price_paisa: Mapped[int | None] = mapped_column(BigInteger)


class InventoryMovement(Base):
    __tablename__ = "inventory_movements"
    __table_args__ = (Index("ix_movements_product", "shop_id", "product_id", "occurred_at"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = shop_fk()
    product_id: Mapped[str] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"))
    transaction_id: Mapped[str | None] = mapped_column(ForeignKey("transactions.id", ondelete="RESTRICT"), index=True)
    quantity_change: Mapped[Decimal] = mapped_column(Quantity)
    # sale | purchase | opening | adjustment | cancellation | return | packOpen
    kind: Mapped[str] = mapped_column(String(20))
    # Change in sealed packs (not stock): +bought in packs, -sold in packs or opened. Sum = sealed packs on hand.
    pack_change: Mapped[Decimal] = mapped_column(Quantity, default=0)
    # Same for the owner's sized packs, as JSON {"বস্তা ২৫": "-1"}; '' = none. The old pack stays in pack_change.
    unit_packs: Mapped[str] = mapped_column(Text, default="")
    reason: Mapped[str] = mapped_column(String(255))
    note: Mapped[str] = mapped_column(String(500), default="")
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()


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
