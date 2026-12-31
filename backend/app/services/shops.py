"""FR-SHOP-01..02 and worker management (srs_amendment_roles.md AR-WORK-01..05)."""
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import func, select
from sqlalchemy import update as sql_update
from sqlalchemy.orm import Session

from app.config.settings import get_settings
from app.core import security
from app.core.errors import AppError
from app.core.time import utcnow
from app.core.validators import TIME, is_business_name, is_email, is_mobile, is_person_name
from app.models import AuditLog, PasswordReset, Shop, ShopMember, User, UserSession
from app.models.shop import WORKER_PERMISSIONS
from app.schemas.shop import ActivityOut, MemberIn, MemberOut, MemberUpdateIn, ShopIn
from app.services.audit import audit

# Proposed seed list (GAP-05), same as the Flutter Shop.businessTypes.
BUSINESS_TYPES = {"grocery", "pharmacy", "clothing", "electronics", "hardware", "stationery", "restaurant", "other"}


def _validate(data: ShopIn) -> ShopIn:
    name = data.shop_name.strip()
    if not name:
        raise AppError("ERR-SHOP-001")
    if len(name) > 100:
        raise AppError("ERR-SHOP-003")
    if not is_business_name(name):
        raise AppError("ERR-SHOP-002")
    if not data.owner_name.strip() or not is_person_name(data.owner_name.strip()):
        raise AppError("ERR-SHOP-004")
    if not is_mobile(data.mobile.strip()):
        raise AppError("ERR-SHOP-005")
    email = (data.email or "").strip().lower() or None
    if email and not is_email(email):
        raise AppError("ERR-SHOP-006")
    if not data.address.strip():
        raise AppError("ERR-SHOP-007")
    if len(data.address.strip()) > 255:
        raise AppError("ERR-SHOP-008")
    if data.business_type not in BUSINESS_TYPES:
        raise AppError("ERR-SHOP-009")
    if not TIME.match(data.opening_time):
        raise AppError("ERR-SHOP-012")
    if not TIME.match(data.closing_time):
        raise AppError("ERR-SHOP-013")
    if data.closing_time <= data.opening_time:
        raise AppError("ERR-SHOP-014")
    description = (data.description or "").strip() or None
    if description and len(description) > 500:
        raise AppError("ERR-SHOP-015")
    if data.opening_cash_paisa < 0:
        raise AppError("ERR-API-422")
    return data.model_copy(update={"shop_name": name, "owner_name": data.owner_name.strip(),
                                   "mobile": data.mobile.strip(), "email": email,
                                   "address": data.address.strip(), "description": description,
                                   "district": (data.district or "").strip() or None,
                                   "area": (data.area or "").strip() or None})


def get_for_owner(db: Session, user: User) -> Shop | None:
    return db.scalar(select(Shop).where(Shop.owner_user_id == user.id))


def create(db: Session, user: User, data: ShopIn) -> Shop:
    data = _validate(data)
    if get_for_owner(db, user) is not None:
        raise AppError("ERR-SHOP-409", 409)
    shop = Shop(owner_user_id=user.id, **data.model_dump(exclude={"books_closed_until"}))  # a new shop is open
    db.add(shop)
    db.flush()
    audit(db, shop_id=shop.id, user_id=user.id, action="create", entity_type="shop", entity_id=shop.id)
    return shop


def update(db: Session, user: User, data: ShopIn) -> Shop:
    data = _validate(data)
    shop = get_for_owner(db, user)
    if shop is None:
        raise AppError("ERR-SHOP-404", 404)
    values = data.model_dump()
    # An app that does not know this field must not reopen the books by saving the profile.
    if "books_closed_until" not in data.model_fields_set:
        values.pop("books_closed_until")
    elif values["books_closed_until"] is not None and values["books_closed_until"] >= datetime.now(
            ZoneInfo(get_settings().shop_timezone)).date():
        raise AppError("ERR-BOOK-002")  # closing today or later would block today's sales
    closed_before = shop.books_closed_until
    for key, value in values.items():
        setattr(shop, key, value)
    audit(db, shop_id=shop.id, user_id=user.id, action="update", entity_type="shop", entity_id=shop.id)
    if shop.books_closed_until != closed_before:
        audit(db, shop_id=shop.id, user_id=user.id, action="books.close", entity_type="shop", entity_id=shop.id,
              after={"books_closed_until": str(shop.books_closed_until)})
    return shop


INVITE_HOURS = 72


def _member_out(user: User, member: ShopMember, invite_code: str | None = None,
                last_active_at=None) -> MemberOut:
    return MemberOut(user_id=user.id, full_name=user.full_name, mobile=user.mobile, status=member.status,
                     permissions=list(member.permissions or []), created_at=member.created_at,
                     email=user.email, designation=member.designation, employee_code=member.employee_code,
                     last_active_at=last_active_at, invite_code=invite_code)


def _text(value: str | None) -> str | None:
    return (value or "").strip() or None


def _worked_in(db: Session, shop: Shop, user_id: str) -> bool:
    """True once the worker has recorded anything in this shop (accepting the invitation does not count)."""
    return db.scalar(select(AuditLog.id).where(AuditLog.shop_id == shop.id, AuditLog.user_id == user_id,
                                               AuditLog.action != "member.accept").limit(1)) is not None


def _permissions(values: list[str]) -> list[str]:
    if any(value not in WORKER_PERMISSIONS for value in values):
        raise AppError("ERR-MEMBER-005")
    return [p for p in WORKER_PERMISSIONS if p in values]


def _new_invite(db: Session, user: User) -> str:
    """One-time code the owner hands to the worker, who uses it to set their own password (owner never sees it)."""
    db.execute(sql_update(PasswordReset).where(PasswordReset.user_id == user.id, PasswordReset.used_at.is_(None))
               .values(used_at=utcnow()))
    code = security.new_invite_code()
    db.add(PasswordReset(user_id=user.id, code_hash=security.token_hash(code),
                         expires_at=utcnow() + timedelta(hours=INVITE_HOURS)))
    return code


def list_members(db: Session, shop: Shop) -> list[MemberOut]:
    last = (select(AuditLog.user_id, func.max(AuditLog.created_at).label("at"))
            .where(AuditLog.shop_id == shop.id).group_by(AuditLog.user_id).subquery())
    rows = db.execute(select(User, ShopMember, last.c.at).join(ShopMember, ShopMember.user_id == User.id)
                      .outerjoin(last, last.c.user_id == User.id)
                      .where(ShopMember.shop_id == shop.id).order_by(ShopMember.created_at)).all()
    return [_member_out(user, member, last_active_at=at) for user, member, at in rows]


def activity(db: Session, shop: Shop, user_id: str | None, limit: int, offset: int,
             workers_only: bool = False) -> list[ActivityOut]:
    """Audited actions of this shop only, newest first; optionally one worker's (who must belong to the shop)
    or every worker's (the owner's own actions left out)."""
    query = (select(AuditLog, User.full_name).outerjoin(User, User.id == AuditLog.user_id)
             .where(AuditLog.shop_id == shop.id))
    if workers_only:
        query = query.where(AuditLog.user_id != shop.owner_user_id)
    if user_id is not None:
        _member(db, shop, user_id)
        query = query.where(AuditLog.user_id == user_id)
    rows = db.execute(query.order_by(AuditLog.created_at.desc(), AuditLog.id).limit(limit).offset(offset)).all()
    return [ActivityOut(id=row.id, user_id=row.user_id, actor_name=name, action=row.action,
                        entity_type=row.entity_type, entity_id=row.entity_id, details=row.details or {},
                        created_at=row.created_at) for row, name in rows]


def add_member(db: Session, owner: User, shop: Shop, data: MemberIn) -> MemberOut:
    """New mobile: create an invited worker account and return its one-time code. Existing worker account that
    is in no shop: attach it as active. Any other account (owner, customer, admin) cannot become a worker."""
    mobile = data.mobile.strip()
    if not is_mobile(mobile):
        raise AppError("ERR-AUTH-004")
    permissions = _permissions(data.permissions)
    user = db.scalar(select(User).where(User.mobile == mobile))
    code = None
    if user is None:
        name = (data.full_name or "").strip()
        if not name or not is_person_name(name):
            raise AppError("ERR-MEMBER-003")
        # Unusable password until the worker accepts the invitation and sets one.
        user = User(full_name=name, mobile=mobile, role="worker",
                    password_hash=security.hash_password(security.new_token()))
        db.add(user)
        db.flush()
        code = _new_invite(db, user)
        status = "invited"
    elif user.role != "worker" or not user.is_active:
        raise AppError("ERR-MEMBER-001")
    else:
        status = "active"
    if db.scalar(select(ShopMember).where(ShopMember.user_id == user.id)) is not None:
        raise AppError("ERR-MEMBER-002", 409)
    member = ShopMember(shop_id=shop.id, user_id=user.id, status=status, permissions=permissions,
                        designation=_text(data.designation), employee_code=_text(data.employee_code))
    db.add(member)
    db.flush()
    audit(db, shop_id=shop.id, user_id=owner.id, action="member.add", entity_type="user", entity_id=user.id,
          status=status, permissions=permissions, designation=member.designation)
    return _member_out(user, member, code)


def _member(db: Session, shop: Shop, user_id: str) -> tuple[User, ShopMember]:
    row = db.execute(select(User, ShopMember).join(ShopMember, ShopMember.user_id == User.id)
                     .where(ShopMember.shop_id == shop.id, ShopMember.user_id == user_id)).first()
    if row is None:
        raise AppError("ERR-MEMBER-404", 404)
    return row[0], row[1]


def update_member(db: Session, owner: User, shop: Shop, user_id: str, data: MemberUpdateIn) -> MemberOut:
    user, member = _member(db, shop, user_id)
    before = {"status": member.status, "permissions": list(member.permissions or []),
              "designation": member.designation, "employee_code": member.employee_code}
    if data.designation is not None:
        member.designation = _text(data.designation)
    if data.employee_code is not None:
        member.employee_code = _text(data.employee_code)
    if data.permissions is not None:
        member.permissions = _permissions(data.permissions)
    if data.active is not None:
        if member.status == "invited":
            raise AppError("ERR-MEMBER-006")
        member.status = "active" if data.active else "inactive"
        if not data.active:
            # Turning access off ends the worker's sessions immediately.
            db.execute(sql_update(UserSession).where(UserSession.user_id == user.id, UserSession.revoked_at.is_(None))
                       .values(revoked_at=utcnow()))
    audit(db, shop_id=shop.id, user_id=owner.id, action="member.update", entity_type="user", entity_id=user.id,
          before=before, after={"status": member.status, "permissions": list(member.permissions),
                                "designation": member.designation, "employee_code": member.employee_code})
    return _member_out(user, member)


def renew_invite(db: Session, owner: User, shop: Shop, user_id: str) -> MemberOut:
    user, member = _member(db, shop, user_id)
    if member.status != "invited":
        raise AppError("ERR-MEMBER-006")
    code = _new_invite(db, user)
    audit(db, shop_id=shop.id, user_id=owner.id, action="member.invite", entity_type="user", entity_id=user.id)
    return _member_out(user, member, code)


def remove_member(db: Session, owner: User, shop: Shop, user_id: str) -> None:
    user, member = _member(db, shop, user_id)
    if _worked_in(db, shop, user_id):
        # Keep the membership so their records stay attributable; the owner turns access off instead.
        raise AppError("ERR-MEMBER-007", 409)
    db.delete(member)
    db.execute(sql_update(UserSession).where(UserSession.user_id == user.id, UserSession.revoked_at.is_(None))
               .values(revoked_at=utcnow()))
    audit(db, shop_id=shop.id, user_id=owner.id, action="member.remove", entity_type="user", entity_id=user_id)
