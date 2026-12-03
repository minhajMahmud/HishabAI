"""Audit, AI processing, invoices, notifications and sync logs."""
from datetime import datetime

from sqlalchemy import JSON, DateTime, Float, ForeignKey, Index, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.database.session import Base
from app.models.common import created_column, id_column


class AuditLog(Base):
    __tablename__ = "audit_logs"
    __table_args__ = (Index("ix_audit_shop_time", "shop_id", "created_at"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str | None] = mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"))
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    action: Mapped[str] = mapped_column(String(50))
    entity_type: Mapped[str] = mapped_column(String(30))
    entity_id: Mapped[str | None] = mapped_column(String(36))
    details: Mapped[dict] = mapped_column(JSON, default=dict)
    created_at: Mapped[datetime] = created_column()


class InvoiceRecord(Base):
    """Uploaded invoice image + unverified OCR output. Purchases are created only by explicit confirmation."""

    __tablename__ = "invoice_records"
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"), index=True)
    storage_path: Mapped[str] = mapped_column(String(255))
    content_type: Mapped[str] = mapped_column(String(30))
    size_bytes: Mapped[int] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64))
    # UPLOADED | EXTRACTED | FAILED | CONFIRMED | REJECTED
    status: Mapped[str] = mapped_column(String(10))
    extraction: Mapped[dict | None] = mapped_column(JSON)
    confidence: Mapped[float | None] = mapped_column(Float)
    error_id: Mapped[str | None] = mapped_column(String(20))
    transaction_id: Mapped[str | None] = mapped_column(String(36))
    created_by: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"))
    created_at: Mapped[datetime] = created_column()
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class AIProcessingRecord(Base):
    __tablename__ = "ai_processing_records"
    __table_args__ = (Index("ix_ai_shop_time", "shop_id", "created_at"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"))
    kind: Mapped[str] = mapped_column(String(20))  # transcription | voice_parse | ocr | insights | forecast
    status: Mapped[str] = mapped_column(String(10))  # SUCCEEDED | FAILED
    model_name: Mapped[str] = mapped_column(String(60))
    input_ref: Mapped[str | None] = mapped_column(String(64))
    output: Mapped[dict | None] = mapped_column(JSON)
    error_id: Mapped[str | None] = mapped_column(String(20))
    duration_ms: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = created_column()


class Notification(Base):
    __tablename__ = "notifications"
    __table_args__ = (Index("ix_notifications_shop", "shop_id", "type", "target_id"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"))
    type: Mapped[str] = mapped_column(String(30))  # low_stock | customer_due | supplier_outstanding | cash_flow
    target_id: Mapped[str] = mapped_column(String(36))
    target_name: Mapped[str] = mapped_column(String(100))
    amount_paisa: Mapped[int | None] = mapped_column()
    created_at: Mapped[datetime] = created_column()
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class SyncOperation(Base):
    """Log of uploaded offline operations; APPLIED rows make replays idempotent (FR-SYNC-04)."""

    __tablename__ = "sync_operations"
    __table_args__ = (Index("uq_sync_shop_op", "shop_id", "op_id", unique=True),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="RESTRICT"))
    op_id: Mapped[str] = mapped_column(String(36))
    op_type: Mapped[str] = mapped_column(String(30))
    payload_hash: Mapped[str] = mapped_column(String(64))
    status: Mapped[str] = mapped_column(String(10))  # APPLIED | FAILED
    error_id: Mapped[str | None] = mapped_column(String(20))
    attempts: Mapped[int] = mapped_column(Integer, default=1)
    client_created_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_attempt_at: Mapped[datetime] = created_column()
    applied_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
