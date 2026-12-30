from datetime import datetime

from sqlalchemy import JSON, BigInteger, Boolean, DateTime, ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.time import utcnow
from app.database.session import Base
from app.models.common import created_column, id_column


class BackupConnection(Base):
    """A shop's Google Drive backup: the connected account, schedule and keys (all secrets encrypted at rest)."""

    __tablename__ = "backup_connections"
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), primary_key=True)
    # disconnected | pending (sign-in started) | connected | revoked (Google refused the token) | error
    status: Mapped[str] = mapped_column(String(12), default="disconnected")
    google_email: Mapped[str] = mapped_column(String(150), default="")
    refresh_token: Mapped[str | None] = mapped_column(Text)  # sealed
    access_token: Mapped[str | None] = mapped_column(Text)  # sealed
    access_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # Sign-in in progress: hash of the state value and the sealed PKCE verifier.
    pending_state_hash: Mapped[str | None] = mapped_column(String(64), index=True)
    pending_verifier: Mapped[str | None] = mapped_column(Text)
    pending_user_id: Mapped[str | None] = mapped_column(String(36))
    pending_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    root_folder_id: Mapped[str] = mapped_column(String(100), default="")
    shop_folder_id: Mapped[str] = mapped_column(String(100), default="")
    # Backup key: salt + check travel with each backup; the sealed key lets scheduled runs work unattended.
    key_salt: Mapped[str] = mapped_column(String(64), default="")
    key_check: Mapped[str] = mapped_column(String(64), default="")
    sealed_key: Mapped[str | None] = mapped_column(Text)
    auto_enabled: Mapped[bool] = mapped_column(Boolean, default=False)
    frequency: Mapped[str] = mapped_column(String(8), default="daily")  # daily | weekly | monthly
    last_success_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    next_due_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_error: Mapped[str] = mapped_column(String(255), default="")
    connected_by: Mapped[str | None] = mapped_column(String(36))
    created_at: Mapped[datetime] = created_column()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class BackupRun(Base):
    """One backup attempt. Only a run whose upload was read back and verified is ever 'succeeded'."""

    __tablename__ = "backup_runs"
    __table_args__ = (Index("ix_backup_runs_shop", "shop_id", "created_at"),)
    id: Mapped[str] = id_column()
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"))
    kind: Mapped[str] = mapped_column(String(12), default="full")  # full | incremental
    trigger: Mapped[str] = mapped_column(String(12), default="manual")  # manual | scheduled | migration
    # queued | running | succeeded | failed | skipped (nothing changed since the last backup)
    status: Mapped[str] = mapped_column(String(10), default="queued")
    # preparing | collecting | encrypting | uploading | verifying | done
    stage: Mapped[str] = mapped_column(String(12), default="preparing")
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    error: Mapped[str] = mapped_column(String(255), default="")
    base_backup_id: Mapped[str | None] = mapped_column(String(36))  # the full backup an incremental builds on
    record_counts: Mapped[dict] = mapped_column(JSON, default=dict)
    size_bytes: Mapped[int] = mapped_column(BigInteger, default=0)
    sha256: Mapped[str] = mapped_column(String(64), default="")
    drive_file_id: Mapped[str] = mapped_column(String(100), default="")
    drive_meta_id: Mapped[str] = mapped_column(String(100), default="")
    schema_version: Mapped[str] = mapped_column(String(20), default="")
    created_by: Mapped[str | None] = mapped_column(String(36))
    created_at: Mapped[datetime] = created_column()
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    finished_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class BackupRecordState(Base):
    """What the last verified backup holds, per record (content hash): the change-detection checkpoint.
    A record here but no longer in the database was deleted (tombstone in the next incremental)."""

    __tablename__ = "backup_record_states"
    shop_id: Mapped[str] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), primary_key=True)
    table_name: Mapped[str] = mapped_column(String(40), primary_key=True)
    record_id: Mapped[str] = mapped_column(String(80), primary_key=True)
    digest: Mapped[str] = mapped_column(String(64))
