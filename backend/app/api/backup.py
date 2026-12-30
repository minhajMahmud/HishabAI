"""Google Drive backup (owner only): connect, settings, backup now, history, restore."""
import html
import threading
from typing import Literal

from fastapi import APIRouter
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from sqlalchemy.orm import sessionmaker

from app.api.deps import DB, CurrentShop
from app.config.settings import get_settings
from app.core.errors import AppError
from app.models import BackupRun
from app.services import backup

router = APIRouter(prefix="/backup", tags=["backup"])


class PasswordIn(BaseModel):
    password: str = Field(min_length=8, max_length=200)
    current_password: str | None = Field(default=None, max_length=200)


class SettingsIn(BaseModel):
    auto_enabled: bool
    frequency: Literal["daily", "weekly", "monthly"] = "daily"


class RestoreIn(BaseModel):
    file_id: str = Field(min_length=1, max_length=200)
    password: str = Field(min_length=1, max_length=200)
    confirm: bool = False


@router.get("/status")
def get_status(ctx: CurrentShop, db: DB):
    return backup.status(db, ctx)


@router.post("/google/connect")
def connect(ctx: CurrentShop, db: DB):
    url = backup.start_connect(db, ctx)
    db.commit()
    return {"auth_url": url}


@router.get("/google/callback", response_class=HTMLResponse, include_in_schema=False)
def callback(db: DB, state: str = "", code: str = "", error: str = ""):
    """Google sends the browser here after the consent screen. No login header: the state value is the proof."""
    ok = False
    if state and code and not error:
        try:
            backup.finish_connect(db, state, code)
            ok = True
        except AppError:
            pass
    db.commit()
    text = ("Google account connected. You can close this tab and go back to HishabAI."
            if ok else "Google account was not connected. Go back to HishabAI and try again.")
    bn = ("গুগল অ্যাকাউন্ট যুক্ত হয়েছে। এই ট্যাব বন্ধ করে হিসাব এআই-তে ফিরে যান।"
          if ok else "গুগল অ্যাকাউন্ট যুক্ত হয়নি। হিসাব এআই-তে ফিরে আবার চেষ্টা করুন।")
    return HTMLResponse(f"<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'>"
                        f"<title>HishabAI</title><body style='font-family:sans-serif;padding:32px'>"
                        f"<h2>{html.escape(bn)}</h2><p>{html.escape(text)}</p></body>",
                        status_code=200 if ok else 400)


@router.post("/google/disconnect")
def disconnect(ctx: CurrentShop, db: DB):
    backup.disconnect(db, ctx)
    db.commit()
    return backup.status(db, ctx)


@router.put("/password")
def set_password(data: PasswordIn, ctx: CurrentShop, db: DB):
    backup.set_password(db, ctx, data.password, data.current_password)
    db.commit()
    return backup.status(db, ctx)


@router.get("/settings")
def get_settings_(ctx: CurrentShop, db: DB):
    s = backup.status(db, ctx)
    return {"auto_enabled": s["auto_enabled"], "frequency": s["frequency"], "next_due_at": s["next_due_at"]}


@router.put("/settings")
def put_settings(data: SettingsIn, ctx: CurrentShop, db: DB):
    backup.settings_update(db, ctx, data.auto_enabled, data.frequency)
    db.commit()
    return backup.status(db, ctx)


@router.post("/create", status_code=202)
def create(ctx: CurrentShop, db: DB):
    run = backup.request(db, ctx.shop_id, ctx.user_id, "manual")
    db.commit()
    factory = sessionmaker(bind=db.get_bind(), expire_on_commit=False)
    settings = get_settings()
    if settings.backup_scheduler_enabled and settings.app_env != "test":
        threading.Thread(target=backup.process, args=(factory, run.id), daemon=True).start()
    else:
        backup.process(factory, run.id)  # tests and tools: run now, in this request
    db.expire_all()
    return backup.run_out(db.get(BackupRun, run.id))


@router.get("/runs/{run_id}")
def get_run(run_id: str, ctx: CurrentShop, db: DB):
    run = db.get(BackupRun, run_id)
    if run is None or run.shop_id != ctx.shop_id:
        raise AppError("ERR-API-404", 404)
    return backup.run_out(run)


@router.get("/history")
def get_history(ctx: CurrentShop, db: DB):
    return backup.history(db, ctx)


@router.get("/storage")
def get_storage(ctx: CurrentShop, db: DB):
    return backup.storage(db, ctx)


@router.get("/remote")
def remote(ctx: CurrentShop, db: DB):
    return backup.remote_backups(db, ctx)


@router.post("/restore/preview")
def restore_preview(data: RestoreIn, ctx: CurrentShop, db: DB):
    return backup.preview(db, ctx, data.file_id, data.password)


@router.post("/restore")
def restore(data: RestoreIn, ctx: CurrentShop, db: DB):
    if not data.confirm:
        raise AppError("ERR-API-422", 422)
    return backup.restore(db, ctx, data.file_id, data.password)
