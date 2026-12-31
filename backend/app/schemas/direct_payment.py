from datetime import datetime

from pydantic import BaseModel, Field


class PaymentMethodIn(BaseModel):
    method: str
    enabled: bool = True
    account_number: str = ""
    account_type: str = "personal"
    holder_name: str = ""
    instructions: str = ""


class PaymentMethodsIn(BaseModel):
    methods: list[PaymentMethodIn] = Field(max_length=2)


class PaymentMethodOut(BaseModel):
    method: str
    enabled: bool
    account_number: str
    account_type: str
    holder_name: str
    instructions: str


class PaymentRequestIn(BaseModel):
    method: str
    amount_paisa: int
    external_txn_id: str = Field(max_length=40)
    sender_number: str = ""
    paid_at: datetime | None = None
    note: str = Field("", max_length=300)


class PaymentRequestOut(BaseModel):
    id: str
    shop_id: str
    shop_name: str
    customer_id: str
    customer_name: str
    customer_phone: str
    method: str
    to_number: str
    amount_paisa: int
    external_txn_id: str
    sender_number: str
    paid_at: datetime
    note: str
    status: str
    rejection_reason: str
    created_at: datetime
    decided_at: datetime | None


class RejectIn(BaseModel):
    reason: str = Field(max_length=300)
