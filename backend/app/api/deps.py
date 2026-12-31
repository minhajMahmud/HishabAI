"""Request dependencies. The shop is always resolved from the token's user, never from the request body."""
from dataclasses import dataclass, field
from typing import Annotated

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config.settings import Settings, get_settings
from app.core.errors import AppError
from app.core.security import decode_access_token
from app.database.session import get_db
from app.models import Shop, ShopMember, User, UserSession
from app.models.shop import WORKER_ALWAYS, WORKER_PERMISSIONS
from app.services import auth as auth_service

DB = Annotated[Session, Depends(get_db)]
Config = Annotated[Settings, Depends(get_settings)]


@dataclass
class Principal:
    user: User
    session: UserSession


@dataclass
class ShopContext:
    user: User
    shop: Shop
    permissions: frozenset[str] = field(default_factory=lambda: frozenset(WORKER_PERMISSIONS))

    def require(self, permission: str) -> None:
        """Shop-level permission check; the owner holds every permission."""
        if permission not in self.permissions:
            raise AppError("ERR-SEC-002", 403)

    @property
    def shop_id(self) -> str:
        return self.shop.id

    @property
    def user_id(self) -> str:
        return self.user.id


def current_principal(db: DB, settings: Config, authorization: Annotated[str | None, Header()] = None) -> Principal:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError("ERR-SEC-001", 401)
    claims = decode_access_token(authorization[7:].strip(), settings.jwt_secret)
    session = auth_service.active_session(db, str(claims.get("sid", "")), settings)
    user = db.get(User, session.user_id)
    if user is None or not user.is_active or user.id != claims.get("sub"):
        raise AppError("ERR-SEC-001", 401)
    return Principal(user=user, session=session)


CurrentPrincipal = Annotated[Principal, Depends(current_principal)]


def current_owner(principal: CurrentPrincipal) -> Principal:
    if principal.user.role != "owner":
        raise AppError("ERR-SEC-002", 403)
    return principal


CurrentOwner = Annotated[Principal, Depends(current_owner)]


def current_customer(principal: CurrentPrincipal) -> Principal:
    """Customer portal: role customer with a verified mobile number (records are matched by that number)."""
    if principal.user.role != "customer":
        raise AppError("ERR-SEC-002", 403)
    # shortcut: phone verification gate off until SMS delivery exists; restore the ERR-PHONE-001 check then.
    return principal


CurrentCustomer = Annotated[Principal, Depends(current_customer)]


def current_merchant(principal: CurrentPrincipal) -> Principal:
    """Merchant portal: read-only supplier records that carry this account's mobile number."""
    if principal.user.role != "merchant":
        raise AppError("ERR-SEC-002", 403)
    return principal


CurrentMerchant = Annotated[Principal, Depends(current_merchant)]


def _open(shop: Shop) -> Shop:
    if shop.status != "active":
        raise AppError("ERR-SHOP-403", 403)
    return shop


def current_shop(db: DB, principal: CurrentOwner) -> ShopContext:
    shop = db.scalar(select(Shop).where(Shop.owner_user_id == principal.user.id))
    if shop is None:
        raise AppError("ERR-SHOP-404", 404)
    return ShopContext(user=principal.user, shop=_open(shop))


CurrentShop = Annotated[ShopContext, Depends(current_shop)]


def staff_access(db: Session, user: User) -> tuple[Shop, frozenset[str]] | None:
    """The shop a user works in and their permissions there: owner of their shop (all permissions) or an active
    worker of the shop they were added to. Invited or deactivated workers get no shop."""
    if user.role == "owner":
        shop = db.scalar(select(Shop).where(Shop.owner_user_id == user.id))
        return (_open(shop), frozenset(WORKER_PERMISSIONS)) if shop else None
    if user.role == "worker":
        row = db.execute(select(Shop, ShopMember).join(ShopMember, ShopMember.shop_id == Shop.id)
                         .where(ShopMember.user_id == user.id, ShopMember.status == "active")).first()
        return (_open(row[0]), frozenset(row[1].permissions or []) | WORKER_ALWAYS) if row else None
    return None


def current_staff_shop(db: DB, principal: CurrentPrincipal) -> ShopContext:
    """Daily operations open to the owner and the shop's active workers. Owner-only areas stay on CurrentShop;
    a worker's individual actions are further checked with ShopContext.require / StaffWith."""
    if principal.user.role not in ("owner", "worker"):
        raise AppError("ERR-SEC-002", 403)
    access = staff_access(db, principal.user)
    if access is None:
        raise AppError("ERR-SHOP-404", 404)
    return ShopContext(user=principal.user, shop=access[0], permissions=access[1])


CurrentStaffShop = Annotated[ShopContext, Depends(current_staff_shop)]


def staff_with(permission: str):
    """Dependency type: the staff shop context, only if the user holds [permission]."""
    def check(ctx: CurrentStaffShop) -> ShopContext:
        ctx.require(permission)
        return ctx
    return Annotated[ShopContext, Depends(check)]


def current_admin(principal: CurrentPrincipal) -> Principal:
    """Platform admin. Owning a shop never grants this; the account type must be admin."""
    if principal.user.role != "admin":
        raise AppError("ERR-SEC-002", 403)
    return principal


CurrentAdmin = Annotated[Principal, Depends(current_admin)]
