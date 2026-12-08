"""FR-OCR-01..03: upload -> OCR (unverified) -> merchant correction -> explicit confirmation -> purchase."""
import hashlib
import os
from datetime import date

from sqlalchemy import select
from sqlalchemy.orm import Session

from ai_services.ocr.tesseract import OcrUnavailable, extract_fields_with_llm, read_lines
from app.config.settings import Settings
from app.core.errors import AppError
from app.core.time import utcnow
from app.integrations import ai
from app.models import InvoiceRecord, Product, Supplier, Transaction
from app.models.common import new_id
from app.schemas.ai import InvoiceConfirmIn, InvoiceLineOut, InvoiceOut
from app.services import transactions
from app.services.audit import audit
from app.services.context import Ctx


def sniff_image(data: bytes) -> tuple[str, str] | None:
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg", ".jpg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png", ".png"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp", ".webp"
    return None


def to_out(record: InvoiceRecord) -> InvoiceOut:
    data = record.extraction or {}
    raw_date = data.get("invoice_date")
    return InvoiceOut(id=record.id, status=record.status, supplier_name=data.get("supplier_name", ""),
                      invoice_number=data.get("invoice_number", ""),
                      invoice_date=date.fromisoformat(raw_date) if raw_date else None,
                      total_paisa=data.get("total_paisa"),
                      lines=[InvoiceLineOut(**line) for line in data.get("lines", [])],
                      confidence=record.confidence, verified=record.status == "CONFIRMED",
                      transaction_id=record.transaction_id)


def get(db: Session, ctx: Ctx, invoice_id: str) -> InvoiceRecord:
    record = db.get(InvoiceRecord, invoice_id)
    if record is None:
        raise AppError("ERR-API-404", 404)
    if record.shop_id != ctx.shop_id:
        raise AppError("ERR-SEC-004", 403)
    return record


def upload(db: Session, ctx: Ctx, data: bytes, settings: Settings) -> InvoiceRecord:
    if not data:
        raise AppError("ERR-OCR-001")
    if len(data) > settings.max_invoice_bytes:
        raise AppError("ERR-OCR-003", 413)
    kind = sniff_image(data)
    if kind is None:
        raise AppError("ERR-OCR-002", 415)
    content_type, extension = kind
    invoice_id = new_id()
    folder = settings.upload_dir / ctx.shop_id / "invoices"
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    path = folder / f"{invoice_id}{extension}"  # Server-chosen name: no client path reaches the filesystem.
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as out:
        out.write(data)
    record = InvoiceRecord(id=invoice_id, shop_id=ctx.shop_id, storage_path=str(path), content_type=content_type,
                           size_bytes=len(data), sha256=hashlib.sha256(data).hexdigest(), status="UPLOADED",
                           created_by=ctx.user_id)
    db.add(record)
    db.flush()

    products = [(p.id, p.name) for p in db.scalars(select(Product).where(Product.shop_id == ctx.shop_id,
                                                                         Product.active.is_(True)))]
    suppliers = [(s.id, s.name) for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id,
                                                                           Supplier.active.is_(True)))]

    def work() -> dict:
        lines, confidence = read_lines(str(path), settings.tesseract_cmd, settings.ai_timeout_seconds)
        return {**extract_fields_with_llm(lines, products=products, suppliers=suppliers),
                "confidence": confidence, "raw_lines": lines[:200]}

    try:
        result = ai.run(db, shop_id=ctx.shop_id, kind="ocr", model_name="tesseract-5/ben+eng", input_ref=record.sha256,
                        work=work, timeout=settings.ai_timeout_seconds, unavailable_error="ERR-OCR-005",
                        unavailable=(OcrUnavailable,))
    except AppError as error:
        record.status, record.error_id = "FAILED", error.error_id
        return record
    record.extraction = result
    record.confidence = result["confidence"]
    if not result.get("raw_lines") and not result["lines"] and not result["invoice_number"]:
        record.status, record.error_id = "FAILED", "ERR-OCR-004"
    else:
        record.status = "EXTRACTED"
    return record


def confirm(db: Session, ctx: Ctx, invoice_id: str, data: InvoiceConfirmIn) -> Transaction:
    record = get(db, ctx, invoice_id)
    if record.status == "CONFIRMED" and data.transaction.id == record.transaction_id:
        return transactions.get(db, ctx, record.transaction_id)  # Repeated confirmation.
    if record.status not in ("EXTRACTED", "FAILED"):
        raise AppError("ERR-TRANS-018", 409)
    if not data.invoice_number.strip():
        raise AppError("ERR-OCR-006")
    if data.invoice_date > utcnow().date():
        raise AppError("ERR-OCR-007")
    if data.transaction.kind not in (None, "purchase") or not data.transaction.items:
        raise AppError("ERR-OCR-011")
    note = f"Invoice {data.invoice_number.strip()} ({data.invoice_date.isoformat()}) {data.transaction.note}".strip()
    draft = data.transaction.model_copy(update={"kind": "purchase", "note": note})
    transaction, _ = transactions.create(db, ctx, draft, source="ocr", invoice_id=record.id)
    record.status, record.transaction_id, record.decided_at = "CONFIRMED", transaction.id, utcnow()
    record.extraction = {**(record.extraction or {}), "verified": {
        "invoice_number": data.invoice_number.strip(), "invoice_date": data.invoice_date.isoformat()}}
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="confirm", entity_type="invoice", entity_id=record.id,
          transaction_id=transaction.id)
    return transaction


def reject(db: Session, ctx: Ctx, invoice_id: str) -> InvoiceRecord:
    record = get(db, ctx, invoice_id)
    if record.status == "CONFIRMED":
        raise AppError("ERR-TRANS-018", 409)
    record.status, record.decided_at = "REJECTED", utcnow()
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="reject", entity_type="invoice", entity_id=record.id)
    return record
