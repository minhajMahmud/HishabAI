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
    # Left out = unchanged; null = removed. Older clients send neither.
    supplier_id: str | None = None
    image: str | None = None  # base64 JPEG/PNG/WEBP
    image_id: str | None = ClientId
    # Left out = unchanged (older clients send none of these).
    base_name: str = Field(default="", max_length=100)
    variant: str = Field(default="", max_length=100)
    brand: str = Field(default="", max_length=60)
    pack_unit: str = Field(default="", max_length=20)
    pack_quantity: Decimal = Decimal("0")


class ProductOut(BaseModel):
    id: str
    name: str
    category: str
    unit: str
    purchase_price_paisa: int
    selling_price_paisa: int
    minimum_stock: float
    stock: float
    status: Literal["out_of_stock", "low", "dead", "normal"]
    last_sold_at: datetime | None
    active: bool
    created_at: datetime
    supplier_id: str | None = None
    image_id: str | None = None
    base_name: str = ""
    variant: str = ""
    brand: str = ""
    pack_unit: str = ""
    pack_quantity: float = 0


class ProductImageOut(BaseModel):
    image_id: str
    image: str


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
