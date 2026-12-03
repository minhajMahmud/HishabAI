"""FR-AUTH-01..04 and NFR-04.4. Sessions are server-side so logout and idle expiry take effect immediately."""
import logging
from datetime import timedelta

from sqlalchemy import or_, select, update
from sqlalchemy.orm import Session

from app.config.settings import Settings
from app.core import security
from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.core.validators import check_password, is_email, is_mobile, is_person_name
from app.models import PasswordReset, PhoneVerification, ShopMember, User, UserSession
from app.schemas.auth import RegisterIn, SessionOut, UserOut
from app.services.audit import audit

log = logging.getLogger("hishabai.auth")
MAX_RESET_ATTEMPTS = 5


def user_out(user: User) -> UserOut:
    return UserOut(id=user.id, full_name=user.full_name, mobile=user.mobile, email=user.email, role=user.role,
                   phone_verified=user.phone_verified_at is not None)


def _find(db: Session, identifier: str) -> User | None:
    key = identifier.strip().lower()
    return db.scalar(select(User).where(or_(User.mobile == key, User.email == key)))


def _open_session(db: Session, user: User, settings: Settings) -> SessionOut:
    refresh = security.new_token()
    now = utcnow()
    session = UserSession(user_id=user.id, refresh_token_hash=security.token_hash(refresh), last_seen_at=now,
                          expires_at=now + timedelta(days=settings.refresh_expire_days))
    db.add(session)
    db.flush()
    access = security.create_access_token(user.id, session.id, settings.jwt_secret, settings.jwt_expire_minutes)
    return SessionOut(user=user_out(user), access_token=access, refresh_token=refresh,
                      expires_in=settings.jwt_expire_minutes * 60)


def register(db: Session, data: RegisterIn, settings: Settings) -> SessionOut:
    name, mobile = data.full_name.strip(), data.mobile.strip()
    email = (data.email or "").strip().lower() or None
    if not name:
        raise AppError("ERR-AUTH-001")
    if not is_person_name(name):
        raise AppError("ERR-AUTH-002")
    if not mobile:
        raise AppError("ERR-AUTH-003")
    if not is_mobile(mobile):
        raise AppError("ERR-AUTH-004")
    if email and not is_email(email):
        raise AppError("ERR-AUTH-006")
    check_password(data.password)
    if db.scalar(select(User.id).where(User.mobile == mobile)):
        raise AppError("ERR-AUTH-005", 409)
    if email and db.scalar(select(User.id).where(User.email == email)):
        raise AppError("ERR-AUTH-007", 409)
    user = User(full_name=name, mobile=mobile, email=email, password_hash=security.hash_password(data.password),
                last_login_at=utcnow(), role=data.role)
    db.add(user)
    db.flush()
    audit(db, shop_id=None, user_id=user.id, action="register", entity_type="user", entity_id=user.id)
    return _open_session(db, user, settings)


def login(db: Session, identifier: str, password: str, settings: Settings) -> SessionOut:
    user = _find(db, identifier)
    # Same error and similar timing for unknown account and wrong password (AMB-28).
    valid = security.verify_password(password, user.password_hash if user else security.DUMMY_HASH)
    if not user or not valid or not user.is_active:
        raise AppError("ERR-AUTH-012", 401)
    user.last_login_at = utcnow()
    audit(db, shop_id=None, user_id=user.id, action="login", entity_type="user", entity_id=user.id)
    return _open_session(db, user, settings)


def active_session(db: Session, session_id: str, settings: Settings) -> UserSession:
    session = db.get(UserSession, session_id)
    now = utcnow()
    if session is None or session.revoked_at is not None or as_utc(session.expires_at) < now:
        raise AppError("ERR-SEC-001", 401)
    if now - as_utc(session.last_seen_at) > timedelta(minutes=settings.session_idle_minutes):
        session.revoked_at = now
        db.commit()
        raise AppError("ERR-SEC-001", 401)
    if now - as_utc(session.last_seen_at) > timedelta(seconds=60):
        session.last_seen_at = now
        db.commit()
    return session


def refresh(db: Session, refresh_token: str, settings: Settings) -> SessionOut:
    session = db.scalar(select(UserSession).where(UserSession.refresh_token_hash == security.token_hash(refresh_token)))
    if session is None:
        raise AppError("ERR-SEC-001", 401)
    active_session(db, session.id, settings)
    user = db.get(User, session.user_id)
    if user is None or not user.is_active:
        raise AppError("ERR-SEC-001", 401)
    # Rotate: the presented refresh token stops working.
    new_refresh = security.new_token()
    session.refresh_token_hash = security.token_hash(new_refresh)
    session.last_seen_at = utcnow()
    access = security.create_access_token(user.id, session.id, settings.jwt_secret, settings.jwt_expire_minutes)
    return SessionOut(user=user_out(user), access_token=access, refresh_token=new_refresh,
                      expires_in=settings.jwt_expire_minutes * 60)


def logout(db: Session, session: UserSession) -> None:
    session.revoked_at = utcnow()
    audit(db, shop_id=None, user_id=session.user_id, action="logout", entity_type="user", entity_id=session.user_id)


def request_password_reset(db: Session, identifier: str, settings: Settings) -> None:
    user = _find(db, identifier)
    if user is None or not user.is_active:
        # The SRS error matrix requires ERR-AUTH-014 for unknown accounts.
        raise AppError("ERR-AUTH-014", 404)
    code = security.new_reset_code()
    db.add(PasswordReset(user_id=user.id, code_hash=security.token_hash(code),
                         expires_at=utcnow() + timedelta(minutes=settings.password_reset_minutes)))
    deliver_reset_code(user, code, settings)


def deliver_reset_code(user: User, code: str, settings: Settings) -> None:
    """Delivery channel is undecided (Q-05 / AMB-03): SMS or email. No provider is integrated yet."""
    if settings.is_production:
        raise AppError("ERR-AUTH-015", 503)
    # Development only: the code goes to the server log, never to the API response.
    log.warning("DEV password reset code for user %s: %s", user.id, code)


def reset_password(db: Session, identifier: str, code: str, new_password: str) -> None:
    user = _find(db, identifier)
    if user is None:
        raise AppError("ERR-AUTH-015")
    reset = db.scalar(
        select(PasswordReset)
        .where(PasswordReset.user_id == user.id, PasswordReset.used_at.is_(None))
        .order_by(PasswordReset.created_at.desc())
    )
    if reset is None or as_utc(reset.expires_at) < utcnow() or reset.attempts >= MAX_RESET_ATTEMPTS:
        raise AppError("ERR-AUTH-015")
    if reset.code_hash != security.token_hash(code.strip()):
        reset.attempts += 1
        db.commit()
        raise AppError("ERR-AUTH-015")
    check_password(new_password)
    user.password_hash = security.hash_password(new_password)
    reset.used_at = utcnow()
    # A password change ends every existing session.
    db.execute(update(UserSession).where(UserSession.user_id == user.id, UserSession.revoked_at.is_(None))
               .values(revoked_at=utcnow()))
    audit(db, shop_id=None, user_id=user.id, action="password_reset", entity_type="user", entity_id=user.id)


def request_phone_verification(db: Session, user: User, settings: Settings) -> None:
    """Customer portal: proves the account holder controls the mobile number before any shop data is shown."""
    if user.phone_verified_at is not None:
        return
    code = security.new_reset_code()
    db.add(PhoneVerification(user_id=user.id, code_hash=security.token_hash(code),
                             expires_at=utcnow() + timedelta(minutes=settings.password_reset_minutes)))
    deliver_verification_code(user, code, settings)


def deliver_verification_code(user: User, code: str, settings: Settings) -> None:
    """SMS provider is undecided (Q-05). Development: server log only; production: unavailable."""
    if settings.is_production:
        raise AppError("ERR-PHONE-002", 503)
    log.warning("DEV phone verification code for user %s: %s", user.id, code)


def confirm_phone_verification(db: Session, user: User, code: str) -> None:
    pending = db.scalar(select(PhoneVerification)
                        .where(PhoneVerification.user_id == user.id, PhoneVerification.used_at.is_(None))
                        .order_by(PhoneVerification.created_at.desc()))
    if pending is None or as_utc(pending.expires_at) < utcnow() or pending.attempts >= MAX_RESET_ATTEMPTS:
        raise AppError("ERR-PHONE-002")
    if pending.code_hash != security.token_hash(code.strip()):
        pending.attempts += 1
        db.commit()
        raise AppError("ERR-PHONE-002")
    pending.used_at = user.phone_verified_at = utcnow()
    audit(db, shop_id=None, user_id=user.id, action="verify_phone", entity_type="user", entity_id=user.id)


def accept_invitation(db: Session, mobile: str, code: str, password: str, settings: Settings) -> SessionOut:
    """Worker sets their own password with the owner's one-time invitation code; membership becomes active."""
    user = db.scalar(select(User).where(User.mobile == mobile.strip()))
    member = db.scalar(select(ShopMember).where(ShopMember.user_id == user.id)) if user else None
    if user is None or member is None or member.status != "invited" or not user.is_active:
        raise AppError("ERR-INVITE-001")
    invite = db.scalar(select(PasswordReset)
                       .where(PasswordReset.user_id == user.id, PasswordReset.used_at.is_(None))
                       .order_by(PasswordReset.created_at.desc()))
    if invite is None or as_utc(invite.expires_at) < utcnow() or invite.attempts >= MAX_RESET_ATTEMPTS:
        raise AppError("ERR-INVITE-001")
    if invite.code_hash != security.token_hash(code.strip()):
        invite.attempts += 1
        db.commit()
        raise AppError("ERR-INVITE-001")
    check_password(password)
    user.password_hash = security.hash_password(password)
    invite.used_at = user.last_login_at = utcnow()
    member.status = "active"
    audit(db, shop_id=member.shop_id, user_id=user.id, action="member.accept", entity_type="user", entity_id=user.id)
    return _open_session(db, user, settings)
