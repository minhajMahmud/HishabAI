"""FR-OCR-01..03: upload -> OCR (unverified) -> merchant correction -> explicit confirmation -> purchase, or a sale
when the paper is the shop's own memo to a customer (docs/architecture/customer_memo_sale_flow.md)."""
import hashlib
import os
import re
from datetime import date, datetime
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.orm import Session

from ai_services.ocr.classify import POSTABLE_AS_PURCHASE, POSTABLE_AS_SALE, classify
from ai_services.ocr.image import ocr_image
from ai_services.ocr.pdf import PdfRejected, page_count, read_pdf_lines
from ai_services.ocr.tesseract import OcrUnavailable, extract_fields_with_llm
from ai_services.ocr.vision import model_name as vision_model
from ai_services.ocr.vision import transcribe_image
from ai_services.shared.text import normalize, tokens
from ai_services.transaction_parser.document_voice import link
from ai_services.transaction_parser.parser import _resolve as resolve_product
from app.config.settings import Settings
from app.core.errors import AppError
from app.core.time import utcnow
from app.core.validators import sniff_image
from app.integrations import ai
from app.models import InvoiceRecord, Product, Shop, Supplier, Transaction
from app.models.common import new_id
from app.schemas.ai import InvoiceConfirmIn, InvoiceLineOut, InvoiceOut
from app.services import transactions, voice
from app.services.audit import audit
from app.services.context import Ctx


def to_out(record: InvoiceRecord) -> InvoiceOut:
    data = record.extraction or {}
    raw_date = data.get("invoice_date")
    return InvoiceOut(id=record.id, status=record.status, supplier_name=data.get("supplier_name", ""),
                      invoice_number=data.get("invoice_number", ""),
                      invoice_date=date.fromisoformat(raw_date) if raw_date else None,
                      total_paisa=data.get("total_paisa"),
                      lines=[InvoiceLineOut(**line) for line in data.get("lines", [])],
                      confidence=record.confidence, verified=record.status == "CONFIRMED",
                      transaction_id=record.transaction_id, subtotal_paisa=data.get("subtotal_paisa"),
                      paid_paisa=data.get("paid_paisa"), due_paisa=data.get("due_paisa"),
                      warnings=data.get("warnings", []), duplicate_of=data.get("duplicate_of"),
                      document_type=data.get("document_type", "UNKNOWN"),
                      document_type_candidates=(data.get("classification") or {}).get("candidates", []),
                      reader=data.get("reader"), image_width=(data.get("image") or {}).get("width"),
                      image_height=(data.get("image") or {}).get("height"), regions=data.get("regions") or {},
                      voice=data.get("voice"), **{key: data.get(key) for key in DETAIL_FIELDS})


# Extra memo fields, passed through as extracted (null = not printed).
DETAIL_FIELDS = ("customer_name", "customer_phone", "previous_due_paisa", "discount_paisa", "tax_paisa", "charges_paisa", "payment_method",
                 "payment_reference", "invoice_time", "notes", "currency", "field_confidence", "review_fields",
                 "suggested_transaction")
LOW_FIELD_CONFIDENCE = 0.60  # a value Tesseract read with less than this must be checked by the merchant
# What each paper would be in the books; only PURCHASE and SALE can be posted from here, the rest are for the merchant.
SUGGESTED_TRANSACTION = {"PURCHASE_INVOICE": "PURCHASE", "SALES_INVOICE": "SALE", "EXPENSE_RECEIPT": "EXPENSE",
                         "PAYMENT_RECEIPT": "PAYMENT", "CREDIT_NOTE": "RETURN", "DEBIT_NOTE": "RETURN",
                         "RETURN_DOCUMENT": "RETURN", "DELIVERY_CHALLAN": "STOCK_IN"}


def _field_confidence(regions: dict) -> tuple[dict, list[str]]:
    """Per-field confidence from the OCR line each value was read from; None when no engine score exists."""
    scores = {field: r.get("confidence") for field, r in regions.items() if isinstance(r, dict)}
    scores["lines"] = [r.get("confidence") for r in regions.get("lines", [])]
    low = [field for field, c in scores.items() if isinstance(c, float) and c < LOW_FIELD_CONFIDENCE]
    low += [f"lines.{i}" for i, c in enumerate(scores["lines"]) if isinstance(c, float) and c < LOW_FIELD_CONFIDENCE]
    return scores, low


def _key(invoice_number: str) -> str:
    return re.sub(r"[\s/-]", "", invoice_number).casefold()


def _confirmed_with_number(db: Session, shop_id: str, invoice_number: str, exclude: str):
    """Confirmed, still-valid invoices of this shop with the same invoice number, as (record, supplier_id, kind)."""
    if not _key(invoice_number):
        return []
    # shortcut: scans the shop's confirmed invoices in Python (number lives in JSON); index a column if this grows.
    rows = db.execute(select(InvoiceRecord, Transaction.supplier_id, Transaction.kind)
                      .join(Transaction, Transaction.id == InvoiceRecord.transaction_id)
                      .where(InvoiceRecord.shop_id == shop_id, InvoiceRecord.status == "CONFIRMED",
                             InvoiceRecord.id != exclude, Transaction.status != "CANCELLED"))
    return [(r, sid, kind) for r, sid, kind in rows
            if _key(((r.extraction or {}).get("verified") or {}).get("invoice_number", "")) == _key(invoice_number)]


OTHER_FORMATS = ((b"%PDF-", ("application/pdf", ".pdf")), (b"II*\x00", ("image/tiff", ".tif")),
                 (b"MM\x00*", ("image/tiff", ".tif")), (b"BM", ("image/bmp", ".bmp")))
VISION_BELOW = 0.55  # Tesseract mean confidence under this (or almost no text): ask the local vision model
QUALITY_ERRORS = {"blurry": "ERR-OCR-017", "too_small": "ERR-OCR-018", "too_dark": "ERR-OCR-019",
                  "low_contrast": "ERR-OCR-019", "blank": "ERR-OCR-019"}


def _regions(fields: dict, lines: list[str], boxes: list[dict | None]) -> dict:
    """Where each value was read: line text, page and (for OCR) the pixel box. Only real reader output."""
    def region(i: int) -> dict:
        found = (boxes[i] if i < len(boxes) else None) or {}
        return {"line": i, "text": lines[i], "page": found.get("page", 1), "box": found.get("box"),
                "confidence": found.get("confidence")}
    out = {field: region(i) for field, i in fields.get("sources", {}).items() if field != "lines"}
    out["lines"] = [region(i) for i in fields.get("sources", {}).get("lines", [])]
    out["uncertain"] = [{**region(u["line"]), "options": u["options"]} for u in fields.get("uncertain", [])]
    return out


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
    kind = sniff_image(data) or next((k for magic, k in OTHER_FORMATS if data.startswith(magic)), None)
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
    is_pdf = content_type == "application/pdf"
    if is_pdf:
        try:  # page count and password check before anything is recorded
            if page_count(str(path)) > settings.max_invoice_pages:
                raise PdfRejected("ERR-OCR-015")
        except (PdfRejected, OcrUnavailable) as exc:
            path.unlink(missing_ok=True)
            if isinstance(exc, OcrUnavailable):
                raise AppError("ERR-OCR-005", 503) from None
            raise AppError(exc.error_id, 422) from None
    sha256 = hashlib.sha256(data).hexdigest()
    same_file = db.scalar(select(InvoiceRecord.id).where(InvoiceRecord.shop_id == ctx.shop_id,
                                                         InvoiceRecord.sha256 == sha256,
                                                         InvoiceRecord.status != "REJECTED").limit(1))
    record = InvoiceRecord(id=invoice_id, shop_id=ctx.shop_id, storage_path=str(path), content_type=content_type,
                           size_bytes=len(data), sha256=sha256, status="UPLOADED",
                           created_by=ctx.user_id)
    db.add(record)
    db.flush()

    products = [(p.id, p.name) for p in db.scalars(select(Product).where(Product.shop_id == ctx.shop_id,
                                                                         Product.active.is_(True)))]
    suppliers = [(s.id, s.name) for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id,
                                                                           Supplier.active.is_(True)))]

    shop = db.get(Shop, ctx.shop_id)

    def work() -> dict:
        pages = image = preprocessing = None
        reader, warnings = "tesseract", []
        if is_pdf:
            lines, confidence, pages, boxes = read_pdf_lines(str(path), settings.tesseract_cmd,
                                                             settings.ai_timeout_seconds, settings.max_invoice_pages)
            reader = "pdf-text" if all(p["source"] == "text" for p in pages) else "pdf+tesseract"
        else:
            read = ocr_image(str(path), settings.tesseract_cmd, settings.ai_timeout_seconds)
            lines, confidence, boxes = read["lines"], read["confidence"], read["boxes"]
            image, preprocessing = {"width": read["width"], "height": read["height"]}, read["preprocessing"]
            warnings += [f"image_{issue}" for issue in preprocessing["quality"]["issues"]]
            if confidence < VISION_BELOW or len(lines) < 3:
                # Tesseract could not read it (handwriting, poor photo): the local vision model transcribes.
                # Its lines carry no boxes and every value it yields must be reviewed.
                seen = transcribe_image(str(path), timeout=max(30, settings.ai_timeout_seconds - 60))
                if seen:
                    (lines, read_warnings), boxes, confidence = seen, [], None
                    reader = f"vision/{vision_model()}"
                    warnings += ["read_by_vision_ai", *read_warnings]
        fields = extract_fields_with_llm(lines, products=products, suppliers=suppliers)
        for line in fields["lines"]:
            # Same matcher as voice (Bangla, Banglish, spelling); never a new product, never a guess between two.
            match, candidates = resolve_product(tokens(normalize(line["product_name"])), products)
            line["matched_product_id"] = match["id"] if match else None
            line["candidates"] = candidates
        document = classify(lines, shop.shop_name if shop else "", item_rows=len(fields["lines"]))
        regions = _regions(fields, lines, boxes)
        scores, low = _field_confidence(regions)
        if low:
            warnings.append("low_confidence_field")
        return {**fields, "warnings": sorted({*fields["warnings"], *warnings}), "confidence": confidence,
                "raw_lines": lines[:200], "pages": pages, "image": image, "preprocessing": preprocessing,
                "reader": reader, "document_type": document["type"], "classification": document,
                "regions": regions, "field_confidence": scores, "review_fields": low,
                "suggested_transaction": SUGGESTED_TRANSACTION.get(document["type"])}

    try:
        result = ai.run(db, shop_id=ctx.shop_id, kind="ocr",
                        model_name="poppler+tesseract-5/ben+eng" if is_pdf else "tesseract-5/ben+eng (+vision)",
                        input_ref=record.sha256, work=work, timeout=settings.ai_timeout_seconds,
                        unavailable_error="ERR-OCR-005", unavailable=(OcrUnavailable,))
    except AppError as error:
        record.status, record.error_id = "FAILED", error.error_id
        return record
    except PdfRejected as exc:
        record.status, record.error_id = "FAILED", exc.error_id
        return record
    # Flag, never block, at upload: the merchant decides whether a repeat is a duplicate.
    warnings = set(result.get("warnings", []))
    earlier = _confirmed_with_number(db, ctx.shop_id, result.get("invoice_number", ""), record.id)
    if same_file:
        warnings.add("duplicate_file")
    reference = result.get("payment_reference")
    # shortcut: scans this shop's records in Python; index payment_reference in a column if records grow large.
    if reference and any((r.extraction or {}).get("payment_reference") == reference
                         for r in db.scalars(select(InvoiceRecord).where(InvoiceRecord.shop_id == ctx.shop_id,
                                                                         InvoiceRecord.id != record.id,
                                                                         InvoiceRecord.status != "REJECTED"))):
        warnings.add("duplicate_payment_reference")
    if earlier:
        warnings.add("duplicate_invoice_number")
    result = {**result, "warnings": sorted(warnings),
              "duplicate_of": same_file or (earlier[0][0].id if earlier else None)}
    record.extraction = result
    record.confidence = result["confidence"]
    if not result.get("raw_lines") and not result["lines"] and not result["invoice_number"]:
        # Unreadable: name the photo problem when one was measured, so the merchant knows how to retake it.
        issues = ((result.get("preprocessing") or {}).get("quality") or {}).get("issues", [])
        record.status = "FAILED"
        record.error_id = next((QUALITY_ERRORS[i] for i in issues if i in QUALITY_ERRORS), "ERR-OCR-004")
    else:
        record.status = "EXTRACTED"
    return record


def explain(db: Session, ctx: Ctx, invoice_id: str, settings: Settings, *, text: str | None = None,
            audio: bytes | None = None, suffix: str = "") -> InvoiceRecord:
    """The merchant's voice (or typed words) about this document, compared with it. Changes no amounts:
    the result is stored next to the extraction and returned for review."""
    record = get(db, ctx, invoice_id)
    if record.status not in ("EXTRACTED", "FAILED"):
        raise AppError("ERR-TRANS-018", 409)
    if audio:
        text = voice.transcribe_audio(db, ctx, audio, suffix, settings)["text"]
    if not (text or "").strip():
        raise AppError("ERR-VOICE-001")
    suppliers = [(s.id, s.name) for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id,
                                                                           Supplier.active.is_(True)))]
    extraction = record.extraction or {}
    today = datetime.now(ZoneInfo(settings.shop_timezone)).date()
    record.extraction = {**extraction, "voice": link(text.strip(), extraction, suppliers, today)}
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="explain", entity_type="invoice", entity_id=record.id)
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
    kind = data.transaction.kind or "purchase"
    if kind not in ("purchase", "sale") or not data.transaction.items:
        raise AppError("ERR-OCR-011")
    # A quotation, order, statement or unrecognised paper is never posted unless the merchant says what it is;
    # a supplier's invoice only as a purchase, the shop's own memo to a customer only as a sale.
    detected = (record.extraction or {}).get("document_type", "UNKNOWN")
    if (data.document_type or detected) not in (POSTABLE_AS_SALE if kind == "sale" else POSTABLE_AS_PURCHASE):
        raise AppError("ERR-OCR-016", 422, details={"document_type": detected})
    # Same invoice number already booked: posting it again would double the stock and the balance. A supplier's
    # number is unique per supplier; the shop's own memo numbers are unique in the shop.
    earlier = _confirmed_with_number(db, ctx.shop_id, data.invoice_number, record.id)
    if any((k == "sale") if kind == "sale" else (k == "purchase" and sid == data.transaction.supplier_id)
           for _, sid, k in earlier):
        raise AppError("ERR-OCR-013", 409)
    label = "Memo" if kind == "sale" else "Invoice"
    note = f"{label} {data.invoice_number.strip()} ({data.invoice_date.isoformat()}) {data.transaction.note}".strip()
    draft = data.transaction.model_copy(update={"kind": kind, "note": note})
    transaction, _ = transactions.create(db, ctx, draft, source="ocr", invoice_id=record.id)
    record.status, record.transaction_id, record.decided_at = "CONFIRMED", transaction.id, utcnow()
    record.extraction = {**(record.extraction or {}), "verified": {
        "invoice_number": data.invoice_number.strip(), "invoice_date": data.invoice_date.isoformat()}}
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="confirm", entity_type="invoice", entity_id=record.id,
          transaction_id=transaction.id, detected_type=detected,
          chosen_type=data.document_type if data.document_type and data.document_type != detected else None)
    return transaction


def reject(db: Session, ctx: Ctx, invoice_id: str) -> InvoiceRecord:
    record = get(db, ctx, invoice_id)
    if record.status == "CONFIRMED":
        raise AppError("ERR-TRANS-018", 409)
    record.status, record.decided_at = "REJECTED", utcnow()
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="reject", entity_type="invoice", entity_id=record.id)
    return record
