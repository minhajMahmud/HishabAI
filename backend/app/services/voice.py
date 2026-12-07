"""FR-TRANS-01, FR-TRANS-06: audio -> transcript -> structured draft. Nothing is saved as a transaction here;
the merchant confirms the reviewed draft through POST /transactions (or offline sync)."""
import hashlib
import os
import tempfile

from sqlalchemy import select
from sqlalchemy.orm import Session

from ai_services.transaction_parser.parser import parse
from ai_services.transcription.whisper import TranscriptionUnavailable, transcribe
from app.config.settings import Settings
from app.core.errors import AppError
from app.integrations import ai
from app.models import Customer, Product, Supplier
from app.schemas.ai import MatchOut, VoiceDraftOut, VoiceExtraction, VoiceValidation
from app.services.context import Ctx

MIN_TRANSCRIPT_CONFIDENCE = 0.15
MIN_EXTRACTION_CONFIDENCE = 1.0  # every required field must be present before confirmation


def draft_from_text(db: Session, ctx: Ctx, text: str, transcript_confidence: float | None = None,
                    processing_id: str | None = None) -> VoiceDraftOut:
    text = text.strip()
    if not text:
        raise AppError("ERR-VOICE-001")
    customers = [(c.id, c.name) for c in db.scalars(select(Customer).where(Customer.shop_id == ctx.shop_id,
                                                                           Customer.active.is_(True)))]
    products = [(p.id, p.name) for p in db.scalars(select(Product).where(Product.shop_id == ctx.shop_id,
                                                                         Product.active.is_(True)))]
    suppliers = [(s.id, s.name) for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id,
                                                                           Supplier.active.is_(True)))]
    digest = hashlib.sha256(text.encode()).hexdigest()
    parsed = ai.run(db, shop_id=ctx.shop_id, kind="voice_parse", model_name="ollama-qwen2.5+rules", input_ref=digest,
                    work=lambda: parse(text, customers, products, suppliers), timeout=20,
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

    def match(found: dict | None) -> MatchOut | None:
        return MatchOut(id=found["id"], name=found["name"], matched=True) if found else None

    return VoiceDraftOut(
        status="requires_confirmation" if not errors else "requires_clarification",
        processing_id=processing_id or digest[:16], transcription=text, transcription_confidence=transcript_confidence,
        extraction_confidence=parsed["confidence"],
        extracted_data=VoiceExtraction(kind=parsed["kind"], customer=match(parsed["customer"]),
                                       product=match(parsed["product"]), quantity=parsed["quantity"],
                                       unit=parsed["unit"], unit_price_paisa=parsed["unit_price_paisa"],
                                       total_paisa=parsed["total_paisa"], paid_paisa=parsed["paid_paisa"],
                                       due_paisa=parsed["due_paisa"]),
        validation=VoiceValidation(is_valid=not errors, requires_clarification=bool(errors),
                                   missing_fields=parsed["missing_fields"], warnings=parsed["warnings"],
                                   error_ids=sorted(set(errors))))


def draft_from_audio(db: Session, ctx: Ctx, audio: bytes, suffix: str, settings: Settings) -> VoiceDraftOut:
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
        result = ai.run(db, shop_id=ctx.shop_id, kind="transcription", model_name=f"faster-whisper/{settings.whisper_model}",
                        input_ref=digest, work=lambda: transcribe(path, settings.whisper_model, settings.whisper_device),
                        timeout=settings.ai_timeout_seconds, unavailable_error="ERR-VOICE-003",
                        unavailable=(TranscriptionUnavailable,))
    finally:
        os.unlink(path)
    if not result["text"] or result["confidence"] < MIN_TRANSCRIPT_CONFIDENCE:
        raise AppError("ERR-VOICE-002", 422, details={"transcription": result["text"],
                                                      "confidence": result["confidence"]})
    return draft_from_text(db, ctx, result["text"], result["confidence"], digest[:16])
