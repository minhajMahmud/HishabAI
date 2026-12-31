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
    shop_owner_name: str = ""
    total_paid_paisa: int = 0
    transaction_count: int = 0
    last_transaction_at: datetime | None = None
    # Confirmed sales only (cash + credit) and their unpaid (credit) part; returns and cancelled bills excluded.
    total_purchase_paisa: int = 0
    total_credit_paisa: int = 0


class PortalReminderOut(BaseModel):
    id: str
    shop_id: str
    shop_name: str
    amount_paisa: int
    created_at: datetime
    read: bool
    kind: str = "due_reminder"  # due_reminder | payment_verified | payment_rejected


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
    kind: str = "sale"  # sale | saleReturn (customer); purchase | purchaseReturn (merchant)
    shop_id: str = ""
    shop_name: str = ""


class PortalLedgerOut(BaseModel):
    id: str
    kind: str  # opening | transaction | payment | adjustment | cancellation
    delta_paisa: int
    balance_paisa: int
    occurred_at: datetime


class PortalKhataOut(PortalLedgerOut):
    """One line of the combined khata: balance_paisa is that shop's own balance, running_paisa the total
    owed across every linked shop after this line (same sign convention: + = customer owes)."""
    shop_id: str
    shop_name: str
    running_paisa: int


class PortalPaymentOut(BaseModel):
    id: str
    amount_paisa: int
    method: str
    occurred_at: datetime


class PortalSummaryOut(BaseModel):
    shop: LinkedShopOut
    recent_transactions: list[PortalTransactionOut]
    transaction_count: int
