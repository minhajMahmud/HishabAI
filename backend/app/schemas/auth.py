from typing import Literal

from pydantic import BaseModel


class RegisterIn(BaseModel):
    full_name: str
    mobile: str
    email: str | None = None
    password: str
    # Public registration: a merchant (becomes the owner of the shop they create) or a customer. Workers join by an
    # owner's invitation and admins are provisioned by app.cli, never here.
    role: Literal["owner", "customer"] = "owner"


class LoginIn(BaseModel):
    identifier: str
    password: str


class RefreshIn(BaseModel):
    refresh_token: str


class ResetRequestIn(BaseModel):
    identifier: str


class ResetConfirmIn(BaseModel):
    identifier: str
    code: str
    new_password: str


class InviteAcceptIn(BaseModel):
    mobile: str
    code: str
    password: str


class UserOut(BaseModel):
    id: str
    full_name: str
    mobile: str
    email: str | None
    role: str
    phone_verified: bool


class PhoneCodeIn(BaseModel):
    code: str


class SessionOut(BaseModel):
    user: UserOut
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
