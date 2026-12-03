from datetime import datetime

from pydantic import BaseModel


class StatusIn(BaseModel):
    active: bool
    reason: str


class AdminUserOut(BaseModel):
    id: str
    full_name: str
    mobile: str
    email: str | None
    role: str
    is_active: bool
    phone_verified: bool
    created_at: datetime
    last_login_at: datetime | None
    # Shop-level association, if any: "owner" of a shop or "worker" in one.
    shop_id: str | None = None
    shop_name: str | None = None
    shop_role: str | None = None


class AdminShopOut(BaseModel):
    """Profile and account state only: no transactions, balances or other financial records."""

    id: str
    shop_name: str
    business_type: str
    mobile: str
    address: str
    status: str
    owner_user_id: str
    owner_name: str
    owner_mobile: str
    worker_count: int
    created_at: datetime


class MonthCount(BaseModel):
    month: str
    count: int


class AdminSummaryOut(BaseModel):
    users_total: int
    users_active: int
    users_inactive: int
    owners: int
    workers: int
    customers: int
    shops_total: int
    shops_active: int
    shops_suspended: int
    new_owners_30d: int
    shops_by_month: list[MonthCount]
    users_by_month: list[MonthCount]


class AuditOut(BaseModel):
    id: str
    created_at: datetime
    user_id: str | None
    actor_name: str | None
    action: str
    entity_type: str
    entity_id: str | None
    shop_id: str | None
    details: dict


class ServiceHealth(BaseModel):
    """One service, from a live check made for this request; never an assumed status."""

    name: str
    # ok / down: live probe result. available / unavailable: required binary or package present on this server.
    status: str
    detail: str | None = None
    last_success_at: datetime | None = None


class HealthOut(BaseModel):
    checked_at: datetime
    services: list[ServiceHealth]
