"""Bookkeeping request/response models. Money is integer paisa; quantities accept up to 3 decimals.
Ids are client-generated UUIDs so a retried request maps to the same record (duplicate prevention)."""
from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, Field

ClientId = Field(default=None, min_length=1, max_length=36)
# 100 billion taka. Larger values would overflow the database's 64-bit integers once summed or multiplied (HTTP 500).
# The range is symmetric so services still report their own error for negative amounts.
MAX_PAISA = 10**13
Money = Annotated[int, Field(ge=-MAX_PAISA, le=MAX_PAISA)]


class CustomerIn(BaseModel):
    id: str | None = ClientId
    name: str
    phone: str = ""
    address: str = ""
    active: bool = True
    opening_due_paisa: Money = 0


class CustomerOut(BaseModel):
    id: str
    name: str
    phone: str
    address: str
    active: bool
    due_paisa: int
    # Name on the customer's own verified account, when linked; "name" stays the shop's saved name.
    account_name: str | None = None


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


class UnitIn(BaseModel):
    """One owner-defined unit of a product: 1 name = factor stock units (1 হালি = 4 পিস)."""
    name: str = Field(min_length=1, max_length=20)
    name_bn: str = Field(default="", max_length=20)
    factor: Decimal
    # Shown only ("1 কার্টন = 12 ট্রে"); factor is the truth, in stock units.
    of: str = Field(default="", max_length=20)
    # Selling price of one, independent of factor (৳58 a হালি while a পিস is ৳15); 0 = calculated.
    price_paisa: Money = 0
    fractional: bool = False
    purchase: bool = True
    sale: bool = True
    active: bool = True
    # A closed package whose count is kept (বস্তা ২৫ কেজি): sold whole, opened, or broken for loose sales.
    sealed: bool = False


class UnitConfig(BaseModel):
    units: list[UnitIn] = Field(default=[], max_length=30)
    # The stock unit sells only whole (no 0.5 egg).
    whole: bool = False
    display_unit: str = Field(default="", max_length=20)
    default_sale_unit: str = Field(default="", max_length=20)
    default_purchase_unit: str = Field(default="", max_length=20)


class ProductIn(BaseModel):
    id: str | None = ClientId
    name: str
    category: str
    unit: str
    purchase_price_paisa: Money
    selling_price_paisa: Money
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
    pack_selling_price_paisa: Money = 0
    unit_config: UnitConfig | None = None
    # New products only: closed packs inside opening_stock ({"বস্তা ২৫": 4} of 113 কেজি = 100 sealed + 13 loose).
    opening_packs: dict[str, Decimal] = Field(default={}, max_length=30)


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
    pack_selling_price_paisa: int = 0
    # Unopened packs on hand; the rest of `stock` is loose. 0 when the product has no pack.
    sealed_packs: float = 0
    unit_config: dict = {}
    # Closed packs per owner pack size on hand: {"বস্তা ২৫": 4, "বস্তা ১০": 2}.
    sealed_units: dict[str, float] = {}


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
    # Optional, with quantity_change: counted in a pack ("+4 বস্তা ২৫"), so those packs stay sealed.
    entered_quantity: Decimal | None = None
    entered_unit: str = Field(default="", max_length=20)


class MovementOut(BaseModel):
    id: str
    product_id: str
    transaction_id: str | None
    quantity_change: float
    kind: str
    reason: str
    note: str
    occurred_at: datetime
    pack_change: float = 0
    unit_packs: dict[str, float] = {}
    # As typed on the bill line ("1 বস্তা"); empty when typed in the stock unit or not from a bill.
    entered_quantity: float | None = None
    entered_unit: str = ""
    stock_before: float = 0
    stock_after: float = 0
    user_name: str = ""


class PackOpenIn(BaseModel):
    id: str | None = ClientId
    product_id: str
    packs: Decimal
    # Which pack size; '' = the product's pack (pack_unit).
    unit: str = Field(default="", max_length=20)
    note: str = Field(default="", max_length=500)
    occurred_at: datetime | None = None


class PriceOut(BaseModel):
    purchase_price_paisa: int
    selling_price_paisa: int
    effective_at: datetime
    source: str


class ItemIn(BaseModel):
    product_id: str
    quantity: Decimal
    unit_price_paisa: Money
    # Purchases only: optional new selling price, recorded in price history.
    selling_price_paisa: Money | None = None
    # Optional: what was typed when not in the stock unit ("1 বস্তা", factor 25 -> quantity 25 কেজি).
    entered_quantity: Decimal | None = None
    entered_unit: str = Field(default="", max_length=20)
    unit_factor: Decimal | None = None
    entered_price_paisa: Money | None = None


class TransactionIn(BaseModel):
    id: str | None = ClientId
    kind: Literal["sale", "purchase", "expense"] | None = None
    customer_id: str | None = None
    supplier_id: str | None = None
    items: list[ItemIn] = []
    paid_paisa: Money = 0
    # Sales and purchases: total = item lines - discount + tax (VAT) + charges (delivery, labour...).
    discount_paisa: Money = 0
    tax_paisa: Money = 0
    charges_paisa: Money = 0
    payment_method: str = "CASH"
    expense_category: str = ""
    expense_amount_paisa: Money = 0
    note: str = ""
    occurred_at: datetime | None = None


class ItemOut(BaseModel):
    product_id: str
    quantity: float
    unit_price_paisa: int
    total_paisa: int
    entered_quantity: float | None = None
    entered_unit: str = ""
    unit_factor: float | None = None
    entered_price_paisa: int | None = None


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
    discount_paisa: int = 0
    tax_paisa: int = 0
    charges_paisa: int = 0
    expense_category: str
    note: str
    occurred_at: datetime
    source: str
    status: str
    cancel_reason: str | None
    corrects_id: str | None
    returns_id: str | None = None
    items: list[ItemOut]
    duplicate: bool = False


class CancelIn(BaseModel):
    reason: str


class ReturnItemIn(BaseModel):
    product_id: str
    quantity: Decimal


class ReturnIn(BaseModel):
    """Give back part or all of a confirmed sale or purchase. Prices come from the original, never the client."""
    id: str | None = ClientId
    items: list[ReturnItemIn]
    # Money handed back now; the rest of the return's value comes off the party's due.
    refund_paisa: Money = 0
    payment_method: str = "CASH"
    reason: str
    occurred_at: datetime | None = None


class CorrectIn(BaseModel):
    reason: str
    transaction: TransactionIn


class PaymentIn(BaseModel):
    id: str | None = ClientId
    direction: Literal["customerReceipt", "supplierPayment"]
    party_id: str | None = None
    amount_paisa: Money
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
    delta_paisa: Money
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
