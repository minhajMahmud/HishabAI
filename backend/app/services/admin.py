"""Platform administration (srs_amendment_roles.md AR-ADM-01..06): accounts and shops, never shop financial data.
Every change is written to audit_logs with the admin, reason, and before/after state."""
import importlib.util
import shutil
import time
from datetime import UTC, date, datetime, time as day_start, timedelta

from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.config.settings import get_settings
from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.models import AIProcessingRecord, AuditLog, Shop, ShopMember, User, UserSession
from ai_services.models import check_all
from app.schemas.admin import (AdminShopOut, AdminSummaryOut, AdminUserOut, AuditOut, HealthOut, MonthCount,
                               ServiceHealth)
from app.services.audit import audit


def _count(db: Session, *where) -> int:
    return db.scalar(select(func.count()).select_from(User).where(*where)) or 0


def _by_month(db: Session, column) -> list[MonthCount]:
    """Rows created per UTC month: this month and the 5 before it, oldest first."""
    now = utcnow()
    months: dict[str, int] = {}
    for back in range(5, -1, -1):
        index = now.year * 12 + now.month - 1 - back
        months[f"{index // 12:04d}-{index % 12 + 1:02d}"] = 0
    for (created,) in db.execute(select(column).where(column >= now - timedelta(days=190))).all():
        key = as_utc(created).strftime("%Y-%m")
        if key in months:
            months[key] += 1
    return [MonthCount(month=m, count=c) for m, c in months.items()]


def _registered(query, column, registered_from: date | None, registered_to: date | None):
    """Inclusive date range on a creation timestamp (UTC days)."""
    if registered_from:
        query = query.where(column >= datetime.combine(registered_from, day_start.min, UTC))
    if registered_to:
        query = query.where(column < datetime.combine(registered_to + timedelta(days=1), day_start.min, UTC))
    return query


def summary(db: Session) -> AdminSummaryOut:
    now = utcnow()
    shops = dict(db.execute(select(Shop.status, func.count()).group_by(Shop.status)).all())
    return AdminSummaryOut(
        users_total=_count(db), users_active=_count(db, User.is_active.is_(True)),
        users_inactive=_count(db, User.is_active.is_(False)), owners=_count(db, User.role == "owner"),
        workers=_count(db, User.role == "worker"), customers=_count(db, User.role == "customer"),
        shops_total=sum(shops.values()), shops_active=shops.get("active", 0),
        shops_suspended=shops.get("suspended", 0),
        new_owners_30d=_count(db, User.role == "owner", User.created_at >= now - timedelta(days=30)),
        shops_by_month=_by_month(db, Shop.created_at), users_by_month=_by_month(db, User.created_at),
    )


def _user_out(db: Session, user: User) -> AdminUserOut:
    shop, shop_role = None, None
    if user.role == "owner":
        shop, shop_role = db.scalar(select(Shop).where(Shop.owner_user_id == user.id)), "owner"
    elif user.role == "worker":
        shop = db.scalar(select(Shop).join(ShopMember, ShopMember.shop_id == Shop.id)
                         .where(ShopMember.user_id == user.id))
        shop_role = "worker"
    return AdminUserOut(id=user.id, full_name=user.full_name, mobile=user.mobile, email=user.email, role=user.role,
                        is_active=user.is_active, phone_verified=user.phone_verified_at is not None,
                        created_at=user.created_at, last_login_at=user.last_login_at,
                        shop_id=shop.id if shop else None, shop_name=shop.shop_name if shop else None,
                        shop_role=shop_role if shop else None)


def list_users(db: Session, q: str | None, role: str | None, active: bool | None, limit: int,
               offset: int, registered_from: date | None = None,
               registered_to: date | None = None) -> list[AdminUserOut]:
    query = _registered(select(User), User.created_at, registered_from, registered_to)
    if q and q.strip():
        like = f"%{q.strip().lower()}%"
        query = query.where(or_(func.lower(User.full_name).like(like), User.mobile.like(like),
                                func.lower(User.email).like(like)))
    if role:
        query = query.where(User.role == role)
    if active is not None:
        query = query.where(User.is_active.is_(active))
    users = db.scalars(query.order_by(User.created_at.desc()).limit(limit).offset(offset)).all()
    return [_user_out(db, user) for user in users]


def _user(db: Session, user_id: str) -> User:
    user = db.get(User, user_id)
    if user is None:
        raise AppError("ERR-ADMIN-404", 404)
    return user


def get_user(db: Session, user_id: str) -> AdminUserOut:
    return _user_out(db, _user(db, user_id))


def _reason(reason: str) -> str:
    reason = reason.strip()
    if not reason:
        raise AppError("ERR-ADMIN-002")
    return reason[:500]


def set_user_active(db: Session, admin: User, user_id: str, active: bool, reason: str) -> AdminUserOut:
    reason = _reason(reason)
    user = _user(db, user_id)
    # Admin accounts (including the caller's own) are managed only through the provisioning CLI.
    if user.role == "admin":
        raise AppError("ERR-ADMIN-001", 403)
    before = user.is_active
    user.is_active = active
    if not active:
        db.execute(update(UserSession).where(UserSession.user_id == user.id, UserSession.revoked_at.is_(None))
                   .values(revoked_at=utcnow()))
    audit(db, shop_id=None, user_id=admin.id, action="admin.user.activate" if active else "admin.user.suspend",
          entity_type="user", entity_id=user.id, reason=reason, before={"is_active": before},
          after={"is_active": active})
    return _user_out(db, user)


def _shop_out(db: Session, shop: Shop) -> AdminShopOut:
    owner = db.get(User, shop.owner_user_id)
    workers = db.scalar(select(func.count()).select_from(ShopMember).where(ShopMember.shop_id == shop.id)) or 0
    return AdminShopOut(id=shop.id, shop_name=shop.shop_name, business_type=shop.business_type, mobile=shop.mobile,
                        address=shop.address, status=shop.status, owner_user_id=shop.owner_user_id,
                        owner_name=owner.full_name if owner else "", owner_mobile=owner.mobile if owner else "",
                        worker_count=workers, created_at=shop.created_at)


def list_shops(db: Session, q: str | None, status: str | None, limit: int, offset: int,
               business_type: str | None = None, registered_from: date | None = None,
               registered_to: date | None = None) -> list[AdminShopOut]:
    query = _registered(select(Shop), Shop.created_at, registered_from, registered_to)
    if business_type:
        query = query.where(Shop.business_type == business_type)
    if q and q.strip():
        like = f"%{q.strip().lower()}%"
        query = query.where(or_(func.lower(Shop.shop_name).like(like), Shop.mobile.like(like)))
    if status:
        query = query.where(Shop.status == status)
    shops = db.scalars(query.order_by(Shop.created_at.desc()).limit(limit).offset(offset)).all()
    return [_shop_out(db, shop) for shop in shops]


def _shop(db: Session, shop_id: str) -> Shop:
    shop = db.get(Shop, shop_id)
    if shop is None:
        raise AppError("ERR-ADMIN-404", 404)
    return shop


def get_shop(db: Session, shop_id: str) -> AdminShopOut:
    return _shop_out(db, _shop(db, shop_id))


def set_shop_active(db: Session, admin: User, shop_id: str, active: bool, reason: str) -> AdminShopOut:
    reason = _reason(reason)
    shop = _shop(db, shop_id)
    before, shop.status = shop.status, "active" if active else "suspended"
    audit(db, shop_id=shop.id, user_id=admin.id, action="admin.shop.activate" if active else "admin.shop.suspend",
          entity_type="shop", entity_id=shop.id, reason=reason, before={"status": before},
          after={"status": shop.status})
    return _shop_out(db, shop)


def _audit_out(rows) -> list[AuditOut]:
    return [AuditOut(id=log.id, created_at=log.created_at, user_id=log.user_id, actor_name=name, action=log.action,
                     entity_type=log.entity_type, entity_id=log.entity_id, shop_id=log.shop_id,
                     details=log.details or {}) for log, name in rows]


def admin_audit(db: Session, limit: int, offset: int) -> list[AuditOut]:
    rows = db.execute(select(AuditLog, User.full_name).outerjoin(User, User.id == AuditLog.user_id)
                      .where(AuditLog.action.like("admin.%"))
                      .order_by(AuditLog.created_at.desc()).limit(limit).offset(offset)).all()
    return _audit_out(rows)


def shop_activity(db: Session, shop_id: str, limit: int) -> list[AuditOut]:
    """Events on the shop record itself (create, profile update, admin status changes), no business records."""
    _shop(db, shop_id)
    rows = db.execute(select(AuditLog, User.full_name).outerjoin(User, User.id == AuditLog.user_id)
                      .where(AuditLog.entity_type == "shop", AuditLog.entity_id == shop_id)
                      .order_by(AuditLog.created_at.desc()).limit(limit)).all()
    return _audit_out(rows)


def _last_success(db: Session, kind: str) -> datetime | None:
    return db.scalar(select(func.max(AIProcessingRecord.created_at))
                     .where(AIProcessingRecord.kind == kind, AIProcessingRecord.status == "SUCCEEDED"))


def health(db: Session) -> HealthOut:
    """Live checks only. Failed AI calls are not counted: their records roll back with the failed request."""
    services = []
    started = time.monotonic()
    try:
        db.execute(select(1))
        services.append(ServiceHealth(name="database", status="ok",
                                      detail=f"{int((time.monotonic() - started) * 1000)} ms"))
    except Exception as exc:  # report the failure type only, never connection strings
        db.rollback()
        services.append(ServiceHealth(name="database", status="down", detail=type(exc).__name__))
        return HealthOut(checked_at=utcnow(), services=services)
    settings = get_settings()
    missing_ocr = [] if shutil.which(settings.tesseract_cmd) else ["tesseract"]
    missing_voice = [name for name, ok in (("ffmpeg", shutil.which("ffmpeg")),
                                           ("faster-whisper", importlib.util.find_spec("faster_whisper"))) if not ok]
    for name, kind, missing in (("ocr", "ocr", missing_ocr), ("voice", "transcription", missing_voice)):
        services.append(ServiceHealth(name=name, status="unavailable" if missing else "available",
                                      detail=", ".join(missing) or None, last_success_at=_last_success(db, kind)))
    for name in ("voice_parse", "insights"):  # in-process rules: present wherever the API runs
        services.append(ServiceHealth(name=name, status="available", last_success_at=_last_success(db, name)))
    for model in check_all():  # pinned AI models on this server (ai_services/models.py)
        services.append(ServiceHealth(name=f"model:{model['id']}", detail=f"{model['name']}: {model['detail']}",
                                      status="available" if model["status"] in ("ready", "unpinned") else "unavailable"))
    return HealthOut(checked_at=utcnow(), services=services)


def account_activity(db: Session, user_id: str, limit: int) -> list[AuditOut]:
    """Account events only (register, login, password reset, membership, admin actions), no business records."""
    _user(db, user_id)
    rows = db.execute(select(AuditLog, User.full_name).outerjoin(User, User.id == AuditLog.user_id)
                      .where(AuditLog.entity_type == "user", AuditLog.entity_id == user_id)
                      .order_by(AuditLog.created_at.desc()).limit(limit)).all()
    return _audit_out(rows)
