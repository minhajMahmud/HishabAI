from fastapi import APIRouter, Request

from app.api.deps import DB, Config, CurrentPrincipal
from app.core.rate_limit import login_limiter, reset_limiter
from app.schemas.auth import (
    InviteAcceptIn,
    LoginIn,
    PhoneCodeIn,
    RefreshIn,
    RegisterIn,
    ResetConfirmIn,
    ResetRequestIn,
    SessionOut,
    UserOut,
)
from app.services import auth as service

router = APIRouter(prefix="/auth", tags=["auth"])


def _client(request: Request) -> str:
    return request.client.host if request.client else "unknown"


@router.post("/register", response_model=SessionOut, status_code=201)
def register(data: RegisterIn, db: DB, settings: Config, request: Request) -> SessionOut:
    login_limiter.check(f"register:{_client(request)}")
    result = service.register(db, data, settings)
    db.commit()
    return result


@router.post("/login", response_model=SessionOut)
def login(data: LoginIn, db: DB, settings: Config, request: Request) -> SessionOut:
    login_limiter.check(f"login:{_client(request)}:{data.identifier.strip().lower()}")
    result = service.login(db, data.identifier, data.password, settings)
    db.commit()
    return result


@router.post("/invitations/accept", response_model=SessionOut)
def accept_invitation(data: InviteAcceptIn, db: DB, settings: Config, request: Request) -> SessionOut:
    reset_limiter.check(f"invite:{_client(request)}")
    result = service.accept_invitation(db, data.mobile, data.code, data.password, settings)
    db.commit()
    return result


@router.post("/refresh", response_model=SessionOut)
def refresh(data: RefreshIn, db: DB, settings: Config) -> SessionOut:
    result = service.refresh(db, data.refresh_token, settings)
    db.commit()
    return result


@router.post("/logout", status_code=204)
def logout(principal: CurrentPrincipal, db: DB) -> None:
    service.logout(db, principal.session)
    db.commit()


@router.get("/me", response_model=UserOut)
def me(principal: CurrentPrincipal) -> UserOut:
    return service.user_out(principal.user)


@router.post("/password-reset/request", status_code=202)
def request_reset(data: ResetRequestIn, db: DB, settings: Config, request: Request) -> dict:
    reset_limiter.check(f"reset:{_client(request)}:{data.identifier.strip().lower()}")
    service.request_password_reset(db, data.identifier, settings)
    db.commit()
    return {"status": "code_sent"}


@router.post("/password-reset/confirm", status_code=204)
def confirm_reset(data: ResetConfirmIn, db: DB, request: Request) -> None:
    reset_limiter.check(f"reset-confirm:{_client(request)}")
    service.reset_password(db, data.identifier, data.code, data.new_password)
    db.commit()


@router.post("/phone-verification/request", status_code=202)
def request_phone_code(principal: CurrentPrincipal, db: DB, settings: Config) -> dict:
    reset_limiter.check(f"phone:{principal.user.id}")
    service.request_phone_verification(db, principal.user, settings)
    db.commit()
    return {"status": "code_sent"}


@router.post("/phone-verification/confirm", response_model=UserOut)
def confirm_phone_code(data: PhoneCodeIn, principal: CurrentPrincipal, db: DB) -> UserOut:
    service.confirm_phone_verification(db, principal.user, data.code)
    db.commit()
    return service.user_out(principal.user)
