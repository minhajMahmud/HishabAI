from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from app.schemas.business import Money


class ShopIn(BaseModel):
    shop_name: str
    owner_name: str
    mobile: str
    email: str | None = None
    address: str
    district: str | None = Field(None, max_length=60)
    area: str | None = Field(None, max_length=60)
    business_type: str | None = None
    opening_time: str = "08:00"
    closing_time: str = "22:00"
    description: str | None = None
    opening_cash_paisa: Money = 0
    # Books closed up to and including this day: entries dated on or before it are refused. Only changed when sent.
    books_closed_until: date | None = None


class ShopOut(ShopIn):
    model_config = ConfigDict(from_attributes=True)
    id: str
    owner_user_id: str
    currency: str
    status: str = "active"
    # The caller's own permissions in this shop (owner: all). For hiding UI only; the server checks every request.
    permissions: list[str] = []


class MemberIn(BaseModel):
    mobile: str
    # Needed when the mobile has no account yet: the server creates an invited worker account.
    full_name: str | None = None
    permissions: list[str] = ["sales", "customers", "payments"]
    designation: str | None = Field(None, max_length=40)
    employee_code: str | None = Field(None, max_length=20)


class MemberUpdateIn(BaseModel):
    permissions: list[str] | None = None
    active: bool | None = None
    # Sent fields replace the stored value; an empty string clears it.
    designation: str | None = Field(None, max_length=40)
    employee_code: str | None = Field(None, max_length=20)


class MemberOut(BaseModel):
    user_id: str
    full_name: str
    mobile: str
    status: str
    permissions: list[str]
    created_at: datetime
    email: str | None = None
    designation: str | None = None
    employee_code: str | None = None
    # Time of the worker's latest recorded action in this shop (audit log); null if none yet.
    last_active_at: datetime | None = None
    # Returned once, to the owner, when an invitation is created or renewed; only its hash is stored.
    invite_code: str | None = None


class ActivityOut(BaseModel):
    """One audited action in the shop. Details hold record IDs, amounts and before/after access, never secrets."""
    id: str
    user_id: str | None
    actor_name: str | None
    action: str
    entity_type: str
    entity_id: str | None
    details: dict
    created_at: datetime
