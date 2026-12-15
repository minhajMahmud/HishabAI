"""Bookkeeping request/response models. Money is integer paisa; quantities accept up to 3 decimals.
Ids are client-generated UUIDs so a retried request maps to the same record (duplicate prevention)."""
from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

ClientId = Field(default=None, min_length=1, max_length=36)


class CustomerIn(BaseModel):
    id: str | None = ClientId
    name: str
    phone: str = ""
    address: str = ""
    active: bool = True
    opening_due_paisa: int = 0


class CustomerOut(BaseModel):
    id: str
    name: str
    phone: str
    address: str
    active: bool
    due_paisa: int


class SupplierIn(BaseModel):
    id: str | None = ClientId
    name: str
    contact_person: str = ""
    phone: str = ""
    email: str = ""
    address: str = ""
    active: bool = True


class SupplierOut(BaseModel):
    id: str
    name: str
    contact_person: str
    phone: str
    email: str
    address: str
    active: bool
    outstanding_paisa: int


class ProductIn(BaseModel):
    id: str | None = ClientId
    name: str
    category: str
    unit: str
    purchase_price_paisa: int
    selling_price_paisa: int
    minimum_stock: Decimal = Decimal("0")
    active: bool = True
    opening_stock: Decimal = Decimal("0")


class ProductOut(BaseModel):
    id: str
    name: str
    category: str
    unit: str
    purchase_price_paisa: int
    selling_price_paisa: int
    minimum_stock: float
    stock: float
    damaged: float = 0
    quarantined: float = 0
    status: Literal["out_of_stock", "low", "dead", "normal"]
    last_sold_at: datetime | None
    active: bool
    created_at: datetime


class StockAdjustIn(BaseModel):
    id: str | None = ClientId
    product_id: str
    # Either the counted stock (physical count) or a signed change; exactly one is required.
    actual_stock: Decimal | None = None
    quantity_change: Decimal | None = None
    reason: str
    note: str = ""
    occurred_at: datetime | None = None


class MovementOut(BaseModel):
    id: str
    product_id: str
    transaction_id: str | None
    quantity_change: float
    kind: str
    reason: str
    note: str
    occurred_at: datetime
    state: str = "sellable"
    before_quantity: float | None = None  # null on rows recorded before migration 0007
    after_quantity: float | None = None
    reference_type: str | None = None
    reference_id: str | None = None


class LedgerRowOut(MovementOut):
    product_name: str
    unit: str
    performed_by: str


StockState = Literal["sellable", "damaged", "quarantined"]


class StockMoveIn(BaseModel):
    id: str | None = ClientId
    product_id: str
    from_state: StockState
    to_state: StockState | None  # null = written off
    quantity: Decimal
    reason: str
    note: str = ""


class StockSummaryOut(BaseModel):
    products: int
    low: int
    out_of_stock: int
    damaged: int
    quarantined: int
    sellable_value_paisa: int
    damaged_value_paisa: int
    quarantined_value_paisa: int
    open_count_id: str | None


class StockCountIn(BaseModel):
    id: str | None = ClientId
    # Both empty = every active product.
    product_ids: list[str] = []
    category: str | None = None
    note: str = ""


class CountedIn(BaseModel):
    product_id: str
    counted_quantity: Decimal


class CountLinesIn(BaseModel):
    lines: list[CountedIn] = Field(min_length=1, max_length=500)


class CountDecisionIn(BaseModel):
    note: str = ""


class StockCountLineOut(BaseModel):
    product_id: str
    product_name: str
    unit: str
    system_quantity: float
    expected_quantity: float | None
    counted_quantity: float | None
    variance: float | None
    counted_by: str | None
    counted_at: datetime | None


class StockCountOut(BaseModel):
    id: str
    status: Literal["counting", "submitted", "approved", "rejected"]
    note: str
    created_by: str
    created_at: datetime
    submitted_at: datetime | None
    decided_by: str | None
    decided_at: datetime | None
    decision_note: str
    products: int
    counted: int
    differences: int


class StockCountDetailOut(StockCountOut):
    lines: list[StockCountLineOut]


class PriceOut(BaseModel):
    purchase_price_paisa: int
    selling_price_paisa: int
    effective_at: datetime
    source: str


class ItemIn(BaseModel):
    product_id: str
    quantity: Decimal
    unit_price_paisa: int
    # Purchases only: optional new selling price, recorded in price history.
    selling_price_paisa: int | None = None


class TransactionIn(BaseModel):
    id: str | None = ClientId
    kind: Literal["sale", "purchase", "expense"] | None = None
    customer_id: str | None = None
    supplier_id: str | None = None
    items: list[ItemIn] = []
    paid_paisa: int = 0
    payment_method: str = "CASH"
    expense_category: str = ""
    expense_amount_paisa: int = 0
    note: str = ""
    occurred_at: datetime | None = None


class ItemOut(BaseModel):
    product_id: str
    quantity: float
    unit_price_paisa: int
    total_paisa: int


class TransactionOut(BaseModel):
    id: str
    kind: str
    customer_id: str | None
    supplier_id: str | None
    party_name: str | None
    total_paisa: int
    paid_paisa: int
    due_paisa: int
    payment_method: str
    expense_category: str
    note: str
    occurred_at: datetime
    source: str
    status: str
    cancel_reason: str | None
    corrects_id: str | None
    items: list[ItemOut]
    duplicate: bool = False


class CancelIn(BaseModel):
    reason: str


class CorrectIn(BaseModel):
    reason: str
    transaction: TransactionIn


class PaymentIn(BaseModel):
    id: str | None = ClientId
    direction: Literal["customerReceipt", "supplierPayment"]
    party_id: str | None = None
    amount_paisa: int
    method: str = "CASH"
    reference: str = ""
    note: str = ""
    occurred_at: datetime | None = None


class PaymentOut(BaseModel):
    id: str
    direction: str
    party_id: str
    party_name: str
    amount_paisa: int
    method: str
    reference: str
    note: str
    occurred_at: datetime
    balance_after_paisa: int
    duplicate: bool = False


class DueAdjustIn(BaseModel):
    id: str | None = ClientId
    party_type: Literal["customer", "supplier"] = "customer"
    party_id: str
    delta_paisa: int
    reason: str
    occurred_at: datetime | None = None


class LedgerOut(BaseModel):
    id: str
    source_type: str
    source_id: str | None
    description: str
    delta_paisa: int
    balance_paisa: int
    occurred_at: datetime
