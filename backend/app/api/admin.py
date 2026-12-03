"""Admin Portal API: platform admins only (CurrentAdmin). Shop owners and workers get 403."""
from datetime import date
from typing import Literal

from fastapi import APIRouter, Query

from app.api.deps import DB, CurrentAdmin
from app.schemas.admin import AdminShopOut, AdminSummaryOut, AdminUserOut, AuditOut, HealthOut, StatusIn
from app.services import admin as service

router = APIRouter(prefix="/admin", tags=["admin"])
Limit = Query(50, ge=1, le=200)


@router.get("/summary", response_model=AdminSummaryOut)
def summary(principal: CurrentAdmin, db: DB) -> AdminSummaryOut:
    return service.summary(db)


@router.get("/users", response_model=list[AdminUserOut])
def list_users(principal: CurrentAdmin, db: DB, q: str | None = None,
               role: Literal["owner", "worker", "customer", "admin"] | None = None, active: bool | None = None,
               limit: int = Limit, offset: int = Query(0, ge=0), registered_from: date | None = None,
               registered_to: date | None = None) -> list[AdminUserOut]:
    return service.list_users(db, q, role, active, limit, offset, registered_from, registered_to)


@router.get("/users/{user_id}", response_model=AdminUserOut)
def get_user(user_id: str, principal: CurrentAdmin, db: DB) -> AdminUserOut:
    return service.get_user(db, user_id)


@router.get("/users/{user_id}/activity", response_model=list[AuditOut])
def user_activity(user_id: str, principal: CurrentAdmin, db: DB, limit: int = Limit) -> list[AuditOut]:
    return service.account_activity(db, user_id, limit)


@router.post("/users/{user_id}/status", response_model=AdminUserOut)
def set_user_status(user_id: str, data: StatusIn, principal: CurrentAdmin, db: DB) -> AdminUserOut:
    result = service.set_user_active(db, principal.user, user_id, data.active, data.reason)
    db.commit()
    return result


@router.get("/shops", response_model=list[AdminShopOut])
def list_shops(principal: CurrentAdmin, db: DB, q: str | None = None,
               status: Literal["active", "suspended"] | None = None, limit: int = Limit,
               offset: int = Query(0, ge=0), business_type: str | None = Query(None, max_length=30),
               registered_from: date | None = None, registered_to: date | None = None) -> list[AdminShopOut]:
    return service.list_shops(db, q, status, limit, offset, business_type, registered_from, registered_to)


@router.get("/shops/{shop_id}", response_model=AdminShopOut)
def get_shop(shop_id: str, principal: CurrentAdmin, db: DB) -> AdminShopOut:
    return service.get_shop(db, shop_id)


@router.get("/shops/{shop_id}/activity", response_model=list[AuditOut])
def shop_activity(shop_id: str, principal: CurrentAdmin, db: DB, limit: int = Limit) -> list[AuditOut]:
    return service.shop_activity(db, shop_id, limit)


@router.post("/shops/{shop_id}/status", response_model=AdminShopOut)
def set_shop_status(shop_id: str, data: StatusIn, principal: CurrentAdmin, db: DB) -> AdminShopOut:
    result = service.set_shop_active(db, principal.user, shop_id, data.active, data.reason)
    db.commit()
    return result


@router.get("/audit", response_model=list[AuditOut])
def admin_audit(principal: CurrentAdmin, db: DB, limit: int = Limit, offset: int = Query(0, ge=0)) -> list[AuditOut]:
    return service.admin_audit(db, limit, offset)


@router.get("/health", response_model=HealthOut)
def health(principal: CurrentAdmin, db: DB) -> HealthOut:
    return service.health(db)
