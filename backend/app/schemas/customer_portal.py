"""Customer portal responses. Read-only views of one customer's own records; merchant-internal notes and
ledger reasons are deliberately not exposed."""
from datetime import datetime

from pydantic import BaseModel


class LinkedShopOut(BaseModel):
    shop_id: str
    shop_name: str
    shop_address: str
    shop_mobile: str
    customer_name: str
    due_paisa: int
    last_payment_at: datetime | None
    # active | suspended (by a platform admin). Records stay readable; the shop cannot record anything new.
    shop_status: str = "active"


class PortalItemOut(BaseModel):
    product_name: str
    unit: str
    quantity: float
    unit_price_paisa: int
    total_paisa: int


class PortalTransactionOut(BaseModel):
    id: str
    occurred_at: datetime
    total_paisa: int
    paid_paisa: int
    due_paisa: int
    payment_method: str
    status: str
    items: list[PortalItemOut]


class PortalLedgerOut(BaseModel):
    id: str
    kind: str  # opening | transaction | payment | adjustment | cancellation
    delta_paisa: int
    balance_paisa: int
    occurred_at: datetime


class PortalPaymentOut(BaseModel):
    id: str
    amount_paisa: int
    method: str
    occurred_at: datetime


class PortalSummaryOut(BaseModel):
    shop: LinkedShopOut
    recent_transactions: list[PortalTransactionOut]
    transaction_count: int
