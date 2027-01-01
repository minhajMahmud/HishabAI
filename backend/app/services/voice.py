"""FR-TRANS-01, FR-TRANS-06: audio -> transcript -> structured draft. Nothing is saved as a transaction here;
the merchant confirms the reviewed draft through POST /transactions (or offline sync)."""
import hashlib
import os
import tempfile
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.orm import Session

from ai_services.transaction_parser.parser import parse
from ai_services.transcription.whisper import AudioRejected, TranscriptionUnavailable, transcribe
from app.config.settings import Settings
from app.core.errors import AppError
from app.integrations import ai
from app.models import Customer, Product, Supplier
from app.schemas.ai import MatchOut, VoiceDraftOut, VoiceExtraction, VoiceItemOut, VoiceValidation
from app.services.context import Ctx

MIN_TRANSCRIPT_CONFIDENCE = 0.15
MIN_EXTRACTION_CONFIDENCE = 1.0  # every required field must be present before confirmation
BUSINESS_TZ = ZoneInfo("Asia/Dhaka")  # "আজ"/"গতকাল" are shop days, not UTC days
# Parser warning -> the clarification the merchant sees.
WARNING_ERRORS = {"future_intent": "ERR-VOICE-010", "ambiguous_customer": "ERR-VOICE-011",
                  "ambiguous_product": "ERR-VOICE-011", "ambiguous_date": "ERR-VOICE-015",
                  "split_payment": "ERR-VOICE-016"}


def draft_from_text(db: Session, ctx: Ctx, text: str, transcript_confidence: float | None = None,
                    processing_id: str | None = None) -> VoiceDraftOut:
    text = text.strip()
    if not text:
        raise AppError("ERR-VOICE-001")
    customers = [(c.id, c.name) for c in db.scalars(select(Customer).where(Customer.shop_id == ctx.shop_id,
                                                                           Customer.active.is_(True)))]
    # Turned-off products are matched too, so "ডাল কিনলাম" finds the same ডাল instead of a new product.
    all_products = list(db.scalars(select(Product).where(Product.shop_id == ctx.shop_id)))
    products = [(p.id, p.name) for p in all_products]
    inactive = {p.id for p in all_products if not p.active}
    suppliers = [(s.id, s.name) for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id,
                                                                           Supplier.active.is_(True)))]
    digest = hashlib.sha256(text.encode()).hexdigest()
    parsed = ai.run(db, shop_id=ctx.shop_id, kind="voice_parse", model_name="ollama-qwen2.5+rules", input_ref=digest,
                    work=lambda: parse(text, customers, products, suppliers, today=datetime.now(BUSINESS_TZ).date()),
                    timeout=20,
                    unavailable_error="ERR-VOICE-004")
    errors = []
    if parsed["missing_fields"]:
        errors.append("ERR-VOICE-005")
    if parsed["confidence"] < MIN_EXTRACTION_CONFIDENCE or (
            transcript_confidence is not None and transcript_confidence < 0.6) or parsed["warnings"]:
        errors.append("ERR-VOICE-006")
    if parsed["kind"] in ("sale", "purchase") and parsed["product"] is None:
        errors.append("ERR-VOICE-007")
    if "customer" in parsed["missing_fields"]:
        errors.append("ERR-VOICE-008")
    if "paid_exceeds_total" in parsed["warnings"]:
        errors.append("ERR-VOICE-009")
    errors += [WARNING_ERRORS[w] for w in parsed["warnings"] if w in WARNING_ERRORS]

    def match(found: dict | None) -> MatchOut | None:
        return MatchOut(id=found["id"], name=found["name"], matched=True,
                        inactive=found["id"] in inactive) if found else None

    def candidate(found: dict) -> MatchOut:
        return MatchOut(id=found["id"], name=found["name"], matched=False, partial=found["score"] < 0.7,
                        inactive=found["id"] in inactive)

    return VoiceDraftOut(
        status="requires_confirmation" if not errors else "requires_clarification",
        processing_id=processing_id or digest[:16], transcription=text, transcription_confidence=transcript_confidence,
        extraction_confidence=parsed["confidence"],
        extracted_data=VoiceExtraction(kind=parsed["kind"], customer=match(parsed["customer"]),
                                       product=match(parsed["product"]), quantity=parsed["quantity"],
                                       unit=parsed["unit"], unit_price_paisa=parsed["unit_price_paisa"],
                                       total_paisa=parsed["total_paisa"], paid_paisa=parsed["paid_paisa"],
                                       due_paisa=parsed["due_paisa"], payment_method=parsed["payment_method"],
                                       occurred_on=parsed["occurred_on"],
                                       customer_candidates=[candidate(c) for c in parsed["customer_candidates"]],
                                       product_candidates=[candidate(c) for c in parsed["product_candidates"]],
                                       spoken_customer_name=parsed.get("spoken_party_name"),
                                       spoken_product_name=parsed.get("spoken_product_name"),
                                       price_from_total=parsed.get("price_from_total", False),
                                       total_from_paid=parsed.get("total_from_paid", False),
                                       items=[VoiceItemOut(product=match(i["product"]),
                                                           product_candidates=[candidate(c) for c in i["product_candidates"]],
                                                           spoken_product_name=i["spoken_product_name"],
                                                           quantity=i["quantity"], unit=i["unit"],
                                                           unit_price_paisa=i["unit_price_paisa"],
                                                           total_paisa=i["total_paisa"])
                                              for i in parsed.get("items", [])]),
        validation=VoiceValidation(is_valid=not errors, requires_clarification=bool(errors),
                                   missing_fields=parsed["missing_fields"], warnings=parsed["warnings"],
                                   error_ids=sorted(set(errors))))


def draft_from_audio(db: Session, ctx: Ctx, audio: bytes, suffix: str, settings: Settings) -> VoiceDraftOut:
    result = transcribe_audio(db, ctx, audio, suffix, settings)
    return draft_from_text(db, ctx, result["text"], result["confidence"], result["digest"][:16])


def transcribe_audio(db: Session, ctx: Ctx, audio: bytes, suffix: str, settings: Settings) -> dict:
    """Local Whisper transcript ({text, confidence, digest}); unclear speech is an error, never a guess."""
    if not audio:
        raise AppError("ERR-VOICE-001")
    if len(audio) > settings.max_audio_bytes:
        raise AppError("ERR-API-413", 413)
    digest = hashlib.sha256(audio).hexdigest()
    # Audio is processed from a private temp file and deleted immediately; it is not retained.
    handle, path = tempfile.mkstemp(suffix=suffix if suffix.startswith(".") and len(suffix) <= 6 else ".audio")
    try:
        with os.fdopen(handle, "wb") as out:
            out.write(audio)
        result = ai.run(db, shop_id=ctx.shop_id, kind="transcription", model_name=f"faster-whisper/{Path(settings.whisper_model).name}",
                        input_ref=digest, work=lambda: transcribe(path, settings.whisper_model, settings.whisper_device),
                        timeout=settings.ai_timeout_seconds, unavailable_error="ERR-VOICE-003",
                        unavailable=(TranscriptionUnavailable,))
    except AudioRejected as exc:
        raise AppError(exc.error_id, 422) from None
    finally:
        os.unlink(path)
    if not result["text"] or result["confidence"] < MIN_TRANSCRIPT_CONFIDENCE:
        raise AppError("ERR-VOICE-002", 422, details={"transcription": result["text"],
                                                      "confidence": result["confidence"]})
    return {**result, "digest": digest}
