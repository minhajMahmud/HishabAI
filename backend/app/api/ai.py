from pathlib import Path
from typing import Literal

from fastapi import APIRouter, File, Form, Query, UploadFile

from app.api.deps import DB, Config, CurrentStaffShop, staff_with
from app.core.errors import AppError
from app.core.rate_limit import ai_limiter
from app.schemas.ai import (
    ForecastOut,
    InsightOut,
    InvoiceConfirmIn,
    InvoiceOut,
    NotificationOut,
    SyncBatchIn,
    SyncResultOut,
    SyncStatusOut,
    VoiceDraftOut,
    VoiceParseIn,
)
from app.schemas.business import TransactionOut
from app.services import insights, invoices, notifications, snapshot, sync, transactions, voice

router = APIRouter()
# AI drafts are only proposals; saving one still needs the sales/purchases permission (checked on confirm).
CanVoice = staff_with("voice")
CanInvoices = staff_with("invoices")  # owner, or a worker granted invoice scan
CanNotifications = staff_with("notifications")
CanInsights = staff_with("insights")
CanFinance = staff_with("finance")


def _read_limited(upload: UploadFile, limit: int, too_large: str) -> bytes:
    # Sync on purpose: the endpoints below are plain `def` so FastAPI runs them (Whisper/OCR, many seconds)
    # in its thread pool instead of blocking the event loop for every other request.
    data = upload.file.read(limit + 1)
    if len(data) > limit:
        raise AppError(too_large, 413)
    return data


@router.post("/voice/transcriptions", response_model=VoiceDraftOut, tags=["voice"])
def voice_from_audio(ctx: CanVoice, db: DB, settings: Config, audio: UploadFile = File(...)):
    ai_limiter.check(f"ai:{ctx.shop_id}")
    data = _read_limited(audio, settings.max_audio_bytes, "ERR-API-413")
    try:
        draft = voice.draft_from_audio(db, ctx, data, Path(audio.filename or "").suffix.lower(), settings)
    finally:
        db.commit()  # Keep the AI processing record even when processing fails.
    return draft


@router.post("/voice/parse", response_model=VoiceDraftOut, tags=["voice"])
def voice_from_text(data: VoiceParseIn, ctx: CanVoice, db: DB):
    draft = voice.draft_from_text(db, ctx, data.text)
    db.commit()
    return draft


@router.post("/invoices/{invoice_id}/voice", response_model=InvoiceOut, tags=["invoices"])
def explain_invoice(invoice_id: str, ctx: CanInvoices, db: DB, settings: Config,
                          audio: UploadFile | None = File(None), text: str | None = Form(None)):
    """Voice (or typed words) about an uploaded document; returned conflicts must be settled before saving."""
    if audio:
        ai_limiter.check(f"ai:{ctx.shop_id}")
    data = _read_limited(audio, settings.max_audio_bytes, "ERR-API-413") if audio else None
    try:
        record = invoices.explain(db, ctx, invoice_id, settings, text=text, audio=data,
                                  suffix=Path(audio.filename or "").suffix.lower() if audio else "")
    finally:
        db.commit()  # keep the transcription's AI record even if linking fails
    return invoices.to_out(record)


@router.post("/invoices", response_model=InvoiceOut, status_code=201, tags=["invoices"])
def upload_invoice(ctx: CanInvoices, db: DB, settings: Config, image: UploadFile = File(...)):
    ai_limiter.check(f"ai:{ctx.shop_id}")
    data = _read_limited(image, settings.max_invoice_bytes, "ERR-OCR-003")
    record = invoices.upload(db, ctx, data, settings)
    db.commit()
    if record.status == "FAILED":
        raise AppError(record.error_id or "ERR-OCR-004", 503 if record.error_id == "ERR-OCR-005" else 422,
                       details={"invoice_id": record.id})
    return invoices.to_out(record)


@router.get("/invoices/{invoice_id}", response_model=InvoiceOut, tags=["invoices"])
def get_invoice(invoice_id: str, ctx: CanInvoices, db: DB):
    return invoices.to_out(invoices.get(db, ctx, invoice_id))


@router.post("/invoices/{invoice_id}/confirm", response_model=TransactionOut, status_code=201, tags=["invoices"])
def confirm_invoice(invoice_id: str, data: InvoiceConfirmIn, ctx: CanInvoices, db: DB):
    ctx.require("sales" if data.transaction.kind == "sale" else "purchases")
    transaction = invoices.confirm(db, ctx, invoice_id, data)
    db.commit()
    return transactions.to_out(transaction)


@router.post("/invoices/{invoice_id}/reject", response_model=InvoiceOut, tags=["invoices"])
def reject_invoice(invoice_id: str, ctx: CanInvoices, db: DB):
    record = invoices.reject(db, ctx, invoice_id)
    db.commit()
    return invoices.to_out(record)


@router.get("/insights", response_model=list[InsightOut], tags=["insights"])
def get_insights(ctx: CanInsights, db: DB, lang: Literal["bn", "en"] = "bn"):
    try:
        return insights.insights(db, ctx, ctx.shop, lang)
    finally:
        db.commit()


@router.get("/finance/cash-flow-forecast", response_model=ForecastOut, tags=["finance"])
def cash_flow_forecast(ctx: CanFinance, db: DB, days: int = Query(7, ge=1, le=90)):
    return insights.forecast(db, ctx, ctx.shop, days)


@router.get("/notifications", response_model=list[NotificationOut], tags=["notifications"])
def list_notifications(ctx: CanNotifications, db: DB, refresh: bool = True):
    if refresh:
        notifications.refresh(db, ctx, ctx.shop)
        db.commit()
    return notifications.list_notifications(db, ctx)


@router.post("/notifications/{notification_id}/read", response_model=NotificationOut, tags=["notifications"])
def read_notification(notification_id: str, ctx: CanNotifications, db: DB):
    row = notifications.mark_read(db, ctx, notification_id)
    db.commit()
    return row


@router.post("/sync/operations", response_model=list[SyncResultOut], tags=["sync"])
def upload_operations(data: SyncBatchIn, ctx: CurrentStaffShop, db: DB):
    return sync.apply_batch(db, ctx, data.operations, is_owner=ctx.user.role == "owner",
                            permissions=ctx.permissions)


@router.get("/sync/snapshot", tags=["sync"])
def sync_snapshot(ctx: CurrentStaffShop, db: DB, days: int = Query(90, ge=1, le=365)) -> dict:
    # The app pulls this after every sync but never lists notifications, so keep the stored reminders current here.
    notifications.refresh(db, ctx, ctx.shop)
    db.commit()
    # shortcut: full lists every call, history limited to `days`; add `updated_since` deltas when shops grow large.
    return snapshot.snapshot(db, ctx.shop_id, days)


@router.get("/sync/status", response_model=SyncStatusOut, tags=["sync"])
def sync_status(ctx: CurrentStaffShop, db: DB):
    return sync.status(db, ctx)
