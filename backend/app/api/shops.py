from fastapi import APIRouter, Query

from app.api.deps import DB, CurrentOwner, CurrentPrincipal, CurrentShop, staff_access
from app.core.errors import AppError
from app.models.shop import WORKER_PERMISSIONS
from app.schemas.shop import ActivityOut, MemberIn, MemberOut, MemberUpdateIn, ShopIn, ShopOut
from app.services import shops as service

router = APIRouter(prefix="/shop", tags=["shop"])


@router.get("", response_model=ShopOut)
def get_shop(principal: CurrentPrincipal, db: DB) -> ShopOut:
    """Owner: their shop. Worker: the shop they are an active member of (read-only), with their permissions."""
    if principal.user.role not in ("owner", "worker"):
        raise AppError("ERR-SEC-002", 403)
    access = staff_access(db, principal.user)
    if access is None:
        raise AppError("ERR-SHOP-404", 404)
    shop, permissions = access
    return ShopOut.model_validate(shop).model_copy(update={"permissions": sorted(permissions)})


@router.post("", response_model=ShopOut, status_code=201)
def create_shop(data: ShopIn, principal: CurrentOwner, db: DB) -> ShopOut:
    shop = service.create(db, principal.user, data)
    db.commit()
    return ShopOut.model_validate(shop).model_copy(update={"permissions": list(WORKER_PERMISSIONS)})


@router.put("", response_model=ShopOut)
def update_shop(data: ShopIn, ctx: CurrentShop, db: DB) -> ShopOut:
    shop = service.update(db, ctx.user, data)
    db.commit()
    return ShopOut.model_validate(shop).model_copy(update={"permissions": list(WORKER_PERMISSIONS)})


# Worker management: owner of this shop only (CurrentShop). A worker cannot change anyone's access, incl. their own.
@router.get("/members", response_model=list[MemberOut])
def list_members(ctx: CurrentShop, db: DB) -> list[MemberOut]:
    return service.list_members(db, ctx.shop)


@router.get("/permissions", response_model=list[str])
def permission_catalogue(ctx: CurrentShop) -> list[str]:
    """Permissions an owner can grant, in display order. Templates (cashier etc.) are presets in the app only."""
    return list(WORKER_PERMISSIONS)


@router.get("/activity", response_model=list[ActivityOut])
def shop_activity(ctx: CurrentShop, db: DB, user_id: str | None = None, limit: int = Query(50, ge=1, le=200),
                  offset: int = Query(0, ge=0), workers_only: bool = False) -> list[ActivityOut]:
    return service.activity(db, ctx.shop, user_id, limit, offset, workers_only)


@router.post("/members", response_model=MemberOut, status_code=201)
def add_member(data: MemberIn, ctx: CurrentShop, db: DB) -> MemberOut:
    member = service.add_member(db, ctx.user, ctx.shop, data)
    db.commit()
    return member


@router.patch("/members/{user_id}", response_model=MemberOut)
def update_member(user_id: str, data: MemberUpdateIn, ctx: CurrentShop, db: DB) -> MemberOut:
    member = service.update_member(db, ctx.user, ctx.shop, user_id, data)
    db.commit()
    return member


@router.post("/members/{user_id}/invite", response_model=MemberOut)
def renew_invite(user_id: str, ctx: CurrentShop, db: DB) -> MemberOut:
    member = service.renew_invite(db, ctx.user, ctx.shop, user_id)
    db.commit()
    return member


@router.delete("/members/{user_id}", status_code=204)
def remove_member(user_id: str, ctx: CurrentShop, db: DB) -> None:
    service.remove_member(db, ctx.user, ctx.shop, user_id)
    db.commit()
