from typing import Literal

from pydantic import BaseModel


class RegisterIn(BaseModel):
    full_name: str
    mobile: str
    email: str | None = None
    password: str
    # Public registration: a shop keeper (owner of the shop they create), a customer, or a merchant (a supplier who
    # sees the shops that buy from them). Workers join by an owner's invitation; admins come from app.cli, never here.
    role: Literal["owner", "customer", "merchant"] = "owner"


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
