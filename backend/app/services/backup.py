"""Google Drive backup and restore of one shop's records (docs/deployment/google_drive_backup.md).

The database stays the source of truth; Drive only holds encrypted copies.
- Backup: one consistent read of every shop record -> full, or incremental against the last verified backup
  (content hashes per record; a record gone since is a tombstone) -> gzip -> AES-256-GCM with the shop's backup
  key -> resumable upload -> Drive's checksum compared with ours. Only then is the run 'succeeded' and the
  checkpoint moved. Files are never overwritten: every backup is a new file.
- Restore: the chain (full + incrementals) is downloaded, checked (checksum, key, shop, schema) and applied in one
  database transaction that only adds missing records. A record that exists with different content stops the
  restore; stock and balances are recomputed and compared with the backup before commit.
"""
import base64
import gzip
import hashlib
import json
import logging
import os
import secrets
import threading
import time
from datetime import datetime, timedelta
from decimal import Decimal
from pathlib import Path

from cryptography.exceptions import InvalidTag
from sqlalchemy import DateTime, LargeBinary, Numeric, delete, func, select, text, update
from sqlalchemy.orm import Session, sessionmaker

from app.config.settings import APP_VERSION, get_settings
from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.integrations import google_drive as drive
from app.integrations.google_drive import DriveError
from app.models import (AIProcessingRecord, AuditLog, BackupConnection, BackupRecordState, BackupRun, Customer,
                        InventoryMovement, InvoiceRecord, LedgerEntry, Payment, PriceHistory, Product, Shop,
                        ShopMember, Supplier, Transaction, TransactionItem, User)
from app.services import backup_crypto as crypto
from app.services.audit import audit

log = logging.getLogger(__name__)

FORMAT = 1
ROOT_FOLDER = "HishabAI_Backups"
FULL_EVERY = timedelta(days=7)  # a fresh full backup at least weekly, so a restore never needs a long chain
MAX_ATTEMPTS = 3
STALE = timedelta(minutes=15)  # a run 'running' this long was cut off (server restart): it is tried again
FREQUENCY = {"daily": timedelta(days=1), "weekly": timedelta(days=7), "monthly": timedelta(days=30)}
# Insert order: parents before children. Every table here has an `id` primary key and a shop_id.
TABLES = [("shop_members", ShopMember), ("customers", Customer), ("suppliers", Supplier), ("products", Product),
          ("price_history", PriceHistory), ("invoice_records", InvoiceRecord), ("transactions", Transaction),
          ("transaction_items", TransactionItem), ("inventory_movements", InventoryMovement),
          ("payments", Payment), ("ledger_entries", LedgerEntry), ("ai_processing_records", AIProcessingRecord),
          ("audit_logs", AuditLog)]
# Profile only: no password hash, sessions or reset codes ever leave the server.
USER_FIELDS = ("id", "full_name", "mobile", "email", "role", "is_active", "created_at", "phone_verified_at")
SHOP_FIELDS = ("shop_name", "owner_name", "mobile", "email", "address", "district", "area", "business_type",
               "opening_time", "closing_time", "description", "currency", "opening_cash_paisa")
USER_COLUMNS = ("created_by", "user_id", "owner_user_id")


# ---------------------------------------------------------------- rows <-> JSON

def _enc(value):
    if isinstance(value, datetime):
        return as_utc(value).isoformat()
    if isinstance(value, Decimal):
        return str(value)
    if isinstance(value, bytes):
        return {"$b64": base64.b64encode(value).decode()}
    return value


def _dec(column, value):
    if value is None:
        return None
    if isinstance(column.type, DateTime):
        return datetime.fromisoformat(value)
    if isinstance(column.type, Numeric):
        return Decimal(value)
    if isinstance(column.type, LargeBinary):
        return base64.b64decode(value["$b64"])
    return value


def _row(obj, fields=None) -> dict:
    cols = obj.__table__.columns
    return {c.key: _enc(getattr(obj, c.key)) for c in cols if fields is None or c.key in fields}


def _digest(row: dict) -> str:
    return hashlib.sha256(drive.json_bytes(row)).hexdigest()


def _schema(db: Session) -> str:
    try:
        return db.scalar(text("SELECT version_num FROM alembic_version")) or ""
    except Exception:  # noqa: BLE001 - a database created without Alembic (tests)
        db.rollback()
        return ""


def collect(db: Session, shop_id: str) -> dict:
    """Every record of the shop, read in one transaction (a consistent snapshot), plus checks to verify a restore."""
    shop = db.get(Shop, shop_id)
    tables: dict[str, dict[str, dict]] = {}
    for name, model in TABLES:
        tables[name] = {o.id: _row(o) for o in db.scalars(select(model).where(model.shop_id == shop_id))}
    users = {shop.owner_user_id} | {r[k] for t in tables.values() for r in t.values() for k in USER_COLUMNS
                                    if r.get(k)}
    tables["users"] = {u.id: _row(u, USER_FIELDS) for u in db.scalars(select(User).where(User.id.in_(users)))}
    tables["shop"] = {shop.id: _row(shop, SHOP_FIELDS + ("id", "owner_user_id"))}
    return {"tables": tables, "invariants": invariants(db, shop_id), "schema": _schema(db)}


def invariants(db: Session, shop_id: str) -> dict:
    """Stock per product and balance per party: what a restore must reproduce exactly."""
    stock = db.execute(select(InventoryMovement.product_id, func.sum(InventoryMovement.quantity_change))
                       .where(InventoryMovement.shop_id == shop_id).group_by(InventoryMovement.product_id))
    party = db.execute(select(LedgerEntry.customer_id, LedgerEntry.supplier_id, func.sum(LedgerEntry.delta_paisa))
                       .where(LedgerEntry.shop_id == shop_id)
                       .group_by(LedgerEntry.customer_id, LedgerEntry.supplier_id))
    return {"stock": {pid: str(Decimal(str(q)).quantize(Decimal("0.001"))) for pid, q in stock},
            "balances": {(c or s): int(v) for c, s, v in party},
            "transactions_total": int(db.scalar(select(func.coalesce(func.sum(Transaction.total_paisa), 0))
                                                .where(Transaction.shop_id == shop_id)) or 0)}


def _attachment(row: dict) -> str | None:
    path = Path(row.get("storage_path") or "")
    try:
        return base64.b64encode(path.read_bytes()).decode() if path.is_file() else None
    except OSError:
        return None


# ---------------------------------------------------------------- connection and keys

def connection(db: Session, shop_id: str, create: bool = False) -> BackupConnection | None:
    conn = db.get(BackupConnection, shop_id)
    if conn is None and create:
        conn = BackupConnection(shop_id=shop_id)
        db.add(conn)
        db.flush()
    return conn


def start_connect(db: Session, ctx) -> str:
    if not drive.configured():
        raise AppError("ERR-BAK-001", 503)
    conn = connection(db, ctx.shop_id, create=True)
    state, (verifier, challenge) = secrets.token_urlsafe(32), drive.pkce()
    conn.pending_state_hash = hashlib.sha256(state.encode()).hexdigest()
    conn.pending_verifier = crypto.seal(verifier, "pkce")
    conn.pending_user_id = ctx.user_id
    conn.pending_expires_at = utcnow() + timedelta(minutes=10)
    if conn.status in ("disconnected", "revoked", "error"):
        conn.status = "pending"
    return drive.auth_url(state, challenge)


def finish_connect(db: Session, state: str, code: str) -> BackupConnection:
    """Google redirects the browser here; the state ties the answer to the owner who started it."""
    conn = db.scalar(select(BackupConnection).where(
        BackupConnection.pending_state_hash == hashlib.sha256(state.encode()).hexdigest()))
    if conn is None or conn.pending_expires_at is None or as_utc(conn.pending_expires_at) < utcnow():
        raise AppError("ERR-BAK-003", 400)
    verifier = crypto.unseal(conn.pending_verifier, "pkce").decode()
    conn.pending_state_hash = conn.pending_verifier = conn.pending_expires_at = None
    try:
        tokens = drive.exchange(code, verifier)
        if "drive.file" not in tokens.scope:
            raise AppError("ERR-BAK-003", 400)  # the user unticked Drive access on the consent screen
        account = drive.email(tokens.access_token)
    except DriveError as e:
        conn.status, conn.last_error = "error", f"connect: {e.code}"
        raise AppError("ERR-BAK-003", 400) from None
    if conn.google_email and conn.google_email != account:
        # Another Google account: its Drive has none of the earlier backups, so start afresh there.
        conn.root_folder_id = conn.shop_folder_id = ""
        db.execute(delete(BackupRecordState).where(BackupRecordState.shop_id == conn.shop_id))
    if tokens.refresh_token:
        conn.refresh_token = crypto.seal(tokens.refresh_token, "google-refresh")
    if not conn.refresh_token:
        conn.status = "error"
        raise AppError("ERR-BAK-003", 400)
    conn.access_token = crypto.seal(tokens.access_token, "google-access")
    conn.access_expires_at = utcnow() + timedelta(seconds=tokens.expires_in)
    conn.google_email, conn.status, conn.last_error = account, "connected", ""
    conn.connected_by = conn.pending_user_id
    audit(db, shop_id=conn.shop_id, user_id=conn.pending_user_id, action="backup_connect", entity_type="shop",
          entity_id=conn.shop_id, google_email=account)
    return conn


def disconnect(db: Session, ctx) -> None:
    conn = connection(db, ctx.shop_id)
    if conn is None:
        return
    for sealed, purpose in ((conn.refresh_token, "google-refresh"), (conn.access_token, "google-access")):
        if sealed:
            try:
                drive.revoke(crypto.unseal(sealed, purpose).decode())
            except InvalidTag:
                pass
    # The backups stay in the owner's Drive; only this server's access ends.
    conn.refresh_token = conn.access_token = conn.access_expires_at = None
    conn.status, conn.auto_enabled, conn.next_due_at = "disconnected", False, None
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="backup_disconnect", entity_type="shop",
          entity_id=ctx.shop_id)


def set_password(db: Session, ctx, password: str, current: str | None) -> None:
    """A new password starts a new key: the next backup is full. Old backups keep needing the old password."""
    if len(password) < 8:
        raise AppError("ERR-BAK-004")
    conn = connection(db, ctx.shop_id, create=True)
    if conn.key_check and (current is None or crypto.key_check(
            crypto.derive_key(current, bytes.fromhex(conn.key_salt))) != conn.key_check):
        raise AppError("ERR-BAK-005", 403)
    _adopt_key(conn, password, os.urandom(16))
    db.execute(delete(BackupRecordState).where(BackupRecordState.shop_id == ctx.shop_id))
    audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="backup_password", entity_type="shop",
          entity_id=ctx.shop_id)


def _adopt_key(conn: BackupConnection, password: str, salt: bytes) -> None:
    key = crypto.derive_key(password, salt)
    conn.key_salt, conn.key_check = salt.hex(), crypto.key_check(key)
    conn.sealed_key = crypto.seal(key, f"backup-key:{conn.shop_id}")


def _token(db: Session, conn: BackupConnection) -> str:
    if conn.status != "connected" or not conn.refresh_token:
        raise AppError("ERR-BAK-002", 409)
    if conn.access_token and conn.access_expires_at and as_utc(conn.access_expires_at) > utcnow() + timedelta(
            seconds=60):
        return crypto.unseal(conn.access_token, "google-access").decode()
    try:
        tokens = drive.refresh(crypto.unseal(conn.refresh_token, "google-refresh").decode())
    except DriveError as e:
        if e.code == "revoked":
            conn.status, conn.last_error = "revoked", "Google access was revoked"
            db.commit()
            raise AppError("ERR-BAK-003", 409) from None
        raise
    conn.access_token = crypto.seal(tokens.access_token, "google-access")
    conn.access_expires_at = utcnow() + timedelta(seconds=tokens.expires_in)
    if tokens.refresh_token:  # Google may rotate it
        conn.refresh_token = crypto.seal(tokens.refresh_token, "google-refresh")
    db.commit()
    return tokens.access_token


def _folder(db: Session, conn: BackupConnection, token: str, shop_name: str) -> str:
    if not conn.root_folder_id:
        conn.root_folder_id = drive.ensure_folder(token, ROOT_FOLDER)
    if not conn.shop_folder_id:
        conn.shop_folder_id = drive.ensure_folder(token, f"{shop_name[:60]} ({conn.shop_id})", conn.root_folder_id)
    db.commit()
    return conn.shop_folder_id


# ---------------------------------------------------------------- settings and status

def settings_update(db: Session, ctx, auto_enabled: bool, frequency: str) -> BackupConnection:
    if frequency not in FREQUENCY:
        raise AppError("ERR-API-422", 422)
    conn = connection(db, ctx.shop_id, create=True)
    if auto_enabled and not conn.key_check:
        raise AppError("ERR-BAK-004")
    conn.auto_enabled, conn.frequency = auto_enabled, frequency
    conn.next_due_at = _next_due(conn) if auto_enabled else None
    return conn


def _next_due(conn: BackupConnection) -> datetime:
    base = as_utc(conn.last_success_at) if conn.last_success_at else utcnow()
    return max(base + FREQUENCY[conn.frequency], utcnow() + timedelta(minutes=1)) if conn.last_success_at \
        else utcnow() + timedelta(minutes=1)


def status(db: Session, ctx) -> dict:
    conn = connection(db, ctx.shop_id)
    last = db.scalar(select(BackupRun).where(BackupRun.shop_id == ctx.shop_id)
                     .order_by(BackupRun.created_at.desc()).limit(1))
    return {
        "configured": drive.configured(),
        "status": conn.status if conn else "disconnected",
        "google_email": conn.google_email if conn else "",
        "password_set": bool(conn and conn.key_check),
        "auto_enabled": bool(conn and conn.auto_enabled),
        "frequency": conn.frequency if conn else "daily",
        "last_success_at": conn.last_success_at if conn else None,
        "next_due_at": conn.next_due_at if conn and conn.auto_enabled else None,
        "last_error": conn.last_error if conn else "",
        "last_run": run_out(last) if last else None,
    }


def run_out(run: BackupRun) -> dict:
    return {"id": run.id, "kind": run.kind, "trigger": run.trigger, "status": run.status, "stage": run.stage,
            "attempts": run.attempts, "error": run.error, "record_counts": run.record_counts,
            "size_bytes": run.size_bytes, "created_at": run.created_at, "finished_at": run.finished_at}


def history(db: Session, ctx, limit: int = 50) -> list[dict]:
    return [run_out(r) for r in db.scalars(select(BackupRun).where(BackupRun.shop_id == ctx.shop_id)
                                           .order_by(BackupRun.created_at.desc()).limit(limit))]


def storage(db: Session, ctx) -> dict:
    conn = connection(db, ctx.shop_id)
    if conn is None:
        raise AppError("ERR-BAK-002", 409)
    try:
        return drive.storage(_token(db, conn))
    except DriveError:
        raise AppError("ERR-BAK-012", 503) from None


# ---------------------------------------------------------------- backup

def request(db: Session, shop_id: str, user_id: str | None, trigger: str = "manual") -> BackupRun:
    """Queue a backup; a backup already queued or running is returned instead of starting a second one."""
    conn = connection(db, shop_id)
    if conn is None or conn.status != "connected":
        raise AppError("ERR-BAK-002", 409)
    if not conn.key_check:
        raise AppError("ERR-BAK-004")
    busy = db.scalar(select(BackupRun).where(BackupRun.shop_id == shop_id,
                                             BackupRun.status.in_(("queued", "running"))))
    if busy is not None:
        return busy
    run = BackupRun(shop_id=shop_id, trigger=trigger, created_by=user_id)
    db.add(run)
    db.flush()
    return run


def _claim(db: Session, run_id: str) -> bool:
    """Atomic: of two workers only one turns queued into running."""
    claimed = db.execute(update(BackupRun).where(BackupRun.id == run_id, BackupRun.status == "queued")
                         .values(status="running", started_at=utcnow(), attempts=BackupRun.attempts + 1)).rowcount
    db.commit()
    return claimed == 1


def process(factory: sessionmaker, run_id: str) -> None:
    with factory() as db:
        if not _claim(db, run_id):
            return
        run = db.get(BackupRun, run_id)
        conn = connection(db, run.shop_id)

        def stage(name: str) -> None:
            run.stage = name
            db.commit()

        try:
            _backup(db, factory, run, conn, stage)
        except (DriveError, AppError, InvalidTag, OSError) as e:
            db.rollback()
            run, conn = db.get(BackupRun, run_id), connection(db, run.shop_id)
            code = e.code if isinstance(e, DriveError) else getattr(e, "error_id", type(e).__name__)
            retry = isinstance(e, DriveError) and e.code == "network" and run.attempts < MAX_ATTEMPTS
            run.status, run.error = ("queued" if retry else "failed"), str(code)[:255]
            run.finished_at = None if retry else utcnow()
            if not retry:
                conn.last_error = {"quota": "Google Drive is full", "revoked": "Google access was revoked",
                                   "network": "Google Drive could not be reached"}.get(code, f"Backup failed: {code}")
                if isinstance(e, DriveError) and e.code == "revoked":
                    conn.status = "revoked"
            log.warning("backup %s for shop %s: %s (retry=%s)", run_id, run.shop_id, code, retry)
            db.commit()
        except Exception:
            db.rollback()
            log.exception("backup %s crashed", run_id)
            run = db.get(BackupRun, run_id)
            run.status, run.error, run.finished_at = "failed", "internal error", utcnow()
            connection(db, run.shop_id).last_error = "Backup failed: internal error"
            db.commit()


def _backup(db: Session, factory: sessionmaker, run: BackupRun, conn: BackupConnection, stage) -> None:
    stage("preparing")
    token = _token(db, conn)
    key = crypto.unseal(conn.sealed_key, f"backup-key:{conn.shop_id}")
    shop = db.get(Shop, run.shop_id)
    folder = _folder(db, conn, token, shop.shop_name)

    stage("collecting")
    with factory() as snap:  # its own transaction: one consistent view while sales go on
        snap.connection(execution_options={"isolation_level": "REPEATABLE READ"}
                        if snap.get_bind().dialect.name == "postgresql" else {})
        data = collect(snap, run.shop_id)
        snap.rollback()
    digests = {(t, rid): _digest(row) for t, rows in data["tables"].items() for rid, row in rows.items()}
    known = {(s.table_name, s.record_id): s.digest for s in db.scalars(
        select(BackupRecordState).where(BackupRecordState.shop_id == run.shop_id))}
    previous = db.scalar(select(BackupRun).where(BackupRun.shop_id == run.shop_id, BackupRun.status == "succeeded")
                         .order_by(BackupRun.finished_at.desc()).limit(1))
    full_base = db.scalar(select(BackupRun).where(BackupRun.shop_id == run.shop_id, BackupRun.status == "succeeded",
                                                  BackupRun.kind == "full").order_by(BackupRun.finished_at.desc())
                          .limit(1))
    full = (not known or previous is None or full_base is None or previous.drive_file_id == "" or
            as_utc(full_base.finished_at) < utcnow() - FULL_EVERY)
    if full:
        upserts = data["tables"]
        deletes: dict[str, list[str]] = {}
    else:
        upserts, deletes = {}, {}
        for (t, rid), d in digests.items():
            if known.get((t, rid)) != d:
                upserts.setdefault(t, {})[rid] = data["tables"][t][rid]
        for (t, rid) in known.keys() - digests.keys():
            deletes.setdefault(t, []).append(rid)
        if not upserts and not deletes:
            run.kind, run.status, run.stage, run.finished_at = "incremental", "skipped", "done", utcnow()
            run.record_counts = {}
            conn.last_success_at, conn.last_error = utcnow(), ""
            conn.next_due_at = _next_due(conn) if conn.auto_enabled else None
            db.commit()
            return
    run.kind = "full" if full else "incremental"
    run.base_backup_id = None if full else full_base.id
    attachments = {rid: a for rid, row in upserts.get("invoice_records", {}).items() if (a := _attachment(row))}
    package = {"format": FORMAT, "kind": run.kind, "backup_id": run.id, "shop_id": run.shop_id,
               "parent_id": None if full else previous.id, "base_id": run.base_backup_id,
               "created_at": utcnow().isoformat(), "schema_version": data["schema"], "app_version": APP_VERSION,
               "upserts": {t: list(rows.values()) for t, rows in upserts.items()}, "deletes": deletes,
               "attachments": attachments, "invariants": data["invariants"]}
    counts = {t: len(rows) for t, rows in upserts.items()} | {f"deleted_{t}": len(ids) for t, ids in deletes.items()}

    stage("encrypting")
    plain = gzip.compress(drive.json_bytes(package), mtime=0)
    blob = crypto.encrypt(key, plain, _aad(run.shop_id, run.id))
    crypto.decrypt(key, blob, _aad(run.shop_id, run.id))  # the key opens what it sealed
    sha = hashlib.sha256(blob).hexdigest()

    stage("uploading")
    stamp = utcnow().strftime("%Y%m%d-%H%M%S")
    props = {"hishabai": "1", "backup_id": run.id, "shop_id": run.shop_id, "kind": run.kind,
             "parent_id": package["parent_id"] or "", "base_id": run.base_backup_id or "", "format": str(FORMAT),
             "schema": data["schema"], "sha256": sha, "salt": conn.key_salt, "key_check": conn.key_check,
             "created_at": package["created_at"]}
    stored = drive.upload(token, f"{stamp}_{run.kind}_{run.id}.hbk", folder, blob, "application/octet-stream", props)

    stage("verifying")
    meta = drive.metadata(token, stored["id"])
    if meta.get("md5Checksum") != hashlib.md5(blob).hexdigest() or int(meta.get("size", -1)) != len(blob):  # noqa: S324
        raise DriveError("google", "uploaded file does not match")
    manifest = {"backup_id": run.id, "shop_id": run.shop_id, "kind": run.kind, "format": FORMAT,
                "schema_version": data["schema"], "app_version": APP_VERSION, "created_at": package["created_at"],
                "parent_id": package["parent_id"], "base_id": run.base_backup_id, "record_counts": counts,
                "sha256": sha, "size_bytes": len(blob), "file_id": stored["id"], "status": "complete"}
    meta_file = drive.upload(token, f"{stamp}_{run.kind}_{run.id}.json", folder, drive.json_bytes(manifest),
                             "application/json", {"hishabai_manifest": "1", "backup_id": run.id})

    # Verified: now, and only now, it counts. The checkpoint moves in the same commit.
    db.execute(delete(BackupRecordState).where(BackupRecordState.shop_id == run.shop_id))
    db.add_all(BackupRecordState(shop_id=run.shop_id, table_name=t, record_id=rid, digest=d)
               for (t, rid), d in digests.items())
    run.status, run.stage, run.finished_at = "succeeded", "done", utcnow()
    run.record_counts, run.size_bytes, run.sha256 = counts, len(blob), sha
    run.drive_file_id, run.drive_meta_id, run.schema_version = stored["id"], meta_file["id"], data["schema"]
    conn.last_success_at, conn.last_error = run.finished_at, ""
    conn.next_due_at = _next_due(conn) if conn.auto_enabled else None
    db.commit()


def _aad(shop_id: str, backup_id: str) -> bytes:
    # Binds each file to its shop and backup: a file swapped in from another shop or backup fails to decrypt.
    return f"hishabai-backup:{shop_id}:{backup_id}".encode()


# ---------------------------------------------------------------- scheduler

def tick(factory: sessionmaker) -> None:
    """One scheduler pass: retry cut-off runs, queue due backups, run what is queued."""
    with factory() as db:
        now = utcnow()
        for run in db.scalars(select(BackupRun).where(BackupRun.status == "running",
                                                      BackupRun.started_at < now - STALE)):
            # The process died mid-backup (restart, crash): nothing was marked done, so try again.
            run.status = "queued" if run.attempts < MAX_ATTEMPTS else "failed"
            run.error, run.finished_at = "interrupted", None if run.status == "queued" else now
        for conn in db.scalars(select(BackupConnection).where(
                BackupConnection.auto_enabled.is_(True), BackupConnection.status == "connected",
                BackupConnection.next_due_at <= now)):
            try:
                request(db, conn.shop_id, None, "scheduled")
            except AppError as e:
                conn.last_error = f"Scheduled backup not started: {e.error_id}"
            conn.next_due_at = now + FREQUENCY[conn.frequency]  # retried runs keep the slot; no pile-up
        db.commit()
        queued = list(db.scalars(select(BackupRun.id).where(BackupRun.status == "queued")
                                 .order_by(BackupRun.created_at)))
    for run_id in queued:
        process(factory, run_id)


def start_scheduler(factory: sessionmaker) -> threading.Thread:
    interval = get_settings().backup_scheduler_interval_seconds

    def loop() -> None:
        while True:
            try:
                tick(factory)
            except Exception:  # noqa: BLE001 - the loop must survive one bad pass
                log.exception("backup scheduler pass failed")
            time.sleep(interval)

    thread = threading.Thread(target=loop, name="backup-scheduler", daemon=True)
    thread.start()
    return thread


# ---------------------------------------------------------------- restore

def remote_backups(db: Session, ctx) -> list[dict]:
    """Every backup in the connected Drive (any shop folder of this app), newest first: restore works on a new
    server too, where this shop has no local history."""
    conn = connection(db, ctx.shop_id)
    if conn is None:
        raise AppError("ERR-BAK-002", 409)
    token = _token(db, conn)
    try:
        root = conn.root_folder_id or drive.find(token, ROOT_FOLDER, None, folder=True)
        if not root:
            return []
        result = []
        for folder in drive.list_files(token, root):
            for f in drive.list_files(token, folder["id"]):
                p = f.get("appProperties") or {}
                if p.get("hishabai") == "1":
                    result.append({"file_id": f["id"], "backup_id": p["backup_id"], "shop_id": p["shop_id"],
                                   "kind": p["kind"], "created_at": p["created_at"], "size_bytes": int(f.get("size", 0)),
                                   "same_shop": p["shop_id"] == ctx.shop_id, "folder_id": folder["id"]})
    except DriveError as e:
        raise AppError("ERR-BAK-010" if e.code == "quota" else "ERR-BAK-012", 503) from None
    return sorted(result, key=lambda r: r["created_at"], reverse=True)


def _chain(token: str, file_id: str, password: str) -> tuple[list[dict], bytes, str]:
    """Download the backup and every backup it builds on, oldest first, each checked and decrypted."""
    parts, key, salt = [], None, None
    meta = drive.metadata(token, file_id)
    while True:
        p = meta.get("appProperties") or {}
        if p.get("hishabai") != "1":
            raise AppError("ERR-BAK-006", 400)
        if int(p.get("format", 0)) > FORMAT:
            raise AppError("ERR-BAK-007", 409)
        if key is None:
            salt = p["salt"]
            key = crypto.derive_key(password, bytes.fromhex(salt))
            if crypto.key_check(key) != p["key_check"]:
                raise AppError("ERR-BAK-005", 403)
        elif p["salt"] != salt:
            raise AppError("ERR-BAK-006", 400)  # a chain never mixes keys
        blob = drive.download(token, meta["id"])
        if hashlib.sha256(blob).hexdigest() != p["sha256"]:
            raise AppError("ERR-BAK-006", 400)
        try:
            package = json.loads(gzip.decompress(crypto.decrypt(key, blob, _aad(p["shop_id"], p["backup_id"]))))
        except (InvalidTag, OSError, ValueError):
            raise AppError("ERR-BAK-006", 400) from None
        if package["backup_id"] != p["backup_id"] or package["shop_id"] != p["shop_id"]:
            raise AppError("ERR-BAK-006", 400)
        parts.insert(0, package)
        if package["kind"] == "full":
            return parts, key, salt
        found = _find_backup(token, package["parent_id"])
        if found is None:
            raise AppError("ERR-BAK-008", 409)
        meta = drive.metadata(token, found["id"])


def _find_backup(token: str, backup_id: str) -> dict | None:
    r = drive._send("GET", f"{drive.DRIVE}/files", headers=drive._auth(token),  # noqa: SLF001
                    params={"q": f"appProperties has {{ key='backup_id' and value='{backup_id}' }} and "
                                 "appProperties has { key='hishabai' and value='1' } and trashed = false",
                            "fields": "files(id)", "spaces": "drive"})
    drive._check(r, "find-backup")  # noqa: SLF001
    files = r.json().get("files", [])
    return files[0] if files else None


def _merge(parts: list[dict]) -> tuple[dict[str, dict[str, dict]], dict, dict, str]:
    """Apply the incrementals over the full backup: the shop as it was at the chosen backup."""
    tables: dict[str, dict[str, dict]] = {}
    attachments: dict[str, str] = {}
    for part in parts:
        for t, rows in part["upserts"].items():
            tables.setdefault(t, {}).update({r["id"]: r for r in rows})
        for t, ids in part["deletes"].items():
            for rid in ids:
                tables.get(t, {}).pop(rid, None)
        attachments.update(part.get("attachments", {}))
    return tables, attachments, parts[-1]["invariants"], parts[-1]["schema_version"]


def _plan(db: Session, ctx, file_id: str, password: str) -> dict:
    conn = connection(db, ctx.shop_id)
    if conn is None:
        raise AppError("ERR-BAK-002", 409)
    token = _token(db, conn)
    try:
        parts, key, salt = _chain(token, file_id, password)
    except DriveError as e:
        raise AppError("ERR-BAK-012" if e.code == "network" else "ERR-BAK-006", 503 if e.code == "network" else 400) \
            from None
    tables, attachments, checks, schema = _merge(parts)
    here = _schema(db)
    if schema and here and schema > here:
        raise AppError("ERR-BAK-007", 409)
    source_shop = parts[-1]["shop_id"]
    shop = db.get(Shop, ctx.shop_id)
    fresh = not any(db.scalar(select(func.count()).select_from(m).where(m.shop_id == ctx.shop_id))
                    for m in (Customer, Supplier, Product, Transaction, Payment, LedgerEntry, InventoryMovement))
    if source_shop != ctx.shop_id and not fresh:
        raise AppError("ERR-BAK-009", 409)
    # Ids from the backup that become ours here: its shop -> this shop, its owner -> this owner.
    old_owner = next(iter(tables.get("shop", {}).values()), {}).get("owner_user_id")
    users = {old_owner: shop.owner_user_id} if old_owner else {}
    for uid, u in tables.get("users", {}).items():
        if uid in users:
            continue
        same = db.get(User, uid) or db.scalar(select(User).where(User.mobile == u["mobile"]))
        users[uid] = same.id if same else uid
    summary, conflicts = {}, []
    for name, model in TABLES:
        new = same = differ = 0
        for rid, row in tables.get(name, {}).items():
            existing = db.get(model, rid)
            if existing is None:
                new += 1
            elif existing.shop_id != ctx.shop_id or _same_fields(_row(existing), _remap(
                    row, {source_shop: ctx.shop_id}, users)):
                differ += 1
                conflicts.append({"table": name, "id": rid})
            else:
                same += 1
        summary[name] = {"new": new, "identical": same, "conflict": differ}
    return {"parts": len(parts), "backup_id": parts[-1]["backup_id"], "source_shop_id": source_shop,
            "created_at": parts[-1]["created_at"], "schema_version": schema, "fresh_shop": fresh,
            "restores_shop_profile": fresh, "summary": summary, "conflicts": conflicts[:50],
            "conflict_count": len(conflicts), "checksums_ok": True,
            "_tables": tables, "_attachments": attachments, "_checks": checks, "_users": users, "_salt": salt,
            "_key": key}


def _same_fields(here: dict, theirs: dict) -> bool:
    """True when they differ. Compared on the backup's own fields, so an older backup (fewer columns) still matches."""
    return _digest({k: here.get(k) for k in theirs}) != _digest(theirs)


def _remap(row: dict, shops: dict, users: dict) -> dict:
    out = dict(row)
    if out.get("shop_id") in shops:
        out["shop_id"] = shops[out["shop_id"]]
    for k in USER_COLUMNS:
        if out.get(k) in users:
            out[k] = users[out[k]]
    return out


def preview(db: Session, ctx, file_id: str, password: str) -> dict:
    return {k: v for k, v in _plan(db, ctx, file_id, password).items() if not k.startswith("_")}


def restore(db: Session, ctx, file_id: str, password: str) -> dict:
    """Adds what is missing, in one transaction; never changes or deletes a record that is already here."""
    plan = _plan(db, ctx, file_id, password)
    if plan["conflict_count"]:
        raise AppError("ERR-BAK-013", 409)
    tables, users, source = plan["_tables"], plan["_users"], plan["source_shop_id"]
    shops = {source: ctx.shop_id}
    try:
        for uid, u in tables.get("users", {}).items():
            if users.get(uid) == uid and db.get(User, uid) is None:
                # A worker of the old shop: restored without a password; they set one with "forgot password".
                values = {k: _dec(User.__table__.columns[k], v) for k, v in u.items()}
                db.add(User(**values | {"password_hash": "!", "is_active": False}))
        db.flush()
        if plan["fresh_shop"]:
            shop = db.get(Shop, ctx.shop_id)
            for k, v in next(iter(tables.get("shop", {}).values()), {}).items():
                if k in SHOP_FIELDS:
                    setattr(shop, k, _dec(Shop.__table__.columns[k], v))
        upload_dir = get_settings().upload_dir / ctx.shop_id / "invoices"
        for name, model in TABLES:
            rows = [_remap(r, shops, users) for r in tables.get(name, {}).values()]
            if name == "transactions":
                rows = _parents_first(rows)
            for row in rows:
                if db.get(model, row["id"]) is not None:
                    continue
                if name == "shop_members" and db.scalar(select(ShopMember).where(ShopMember.user_id == row["user_id"])):
                    continue  # that person already works in a shop here
                if name == "invoice_records" and row["id"] in plan["_attachments"]:
                    upload_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
                    path = upload_dir / Path(row["storage_path"]).name
                    path.write_bytes(base64.b64decode(plan["_attachments"][row["id"]]))
                    row["storage_path"] = str(path)
                cols = model.__table__.columns
                db.add(model(**{k: _dec(cols[k], v) for k, v in row.items() if k in cols}))
            db.flush()
        # Product and party ids are kept as they were, so the checks compare as stored.
        if plan["fresh_shop"] and invariants(db, ctx.shop_id) != plan["_checks"]:
            raise AppError("ERR-BAK-014", 409)
        conn = connection(db, ctx.shop_id)
        if not conn.key_check:
            # Same password from now on; the restored backups and the next ones open with it.
            _adopt_key(conn, password, bytes.fromhex(plan["_salt"]))
        audit(db, shop_id=ctx.shop_id, user_id=ctx.user_id, action="backup_restore", entity_type="shop",
              entity_id=ctx.shop_id, backup_id=plan["backup_id"], source_shop_id=source)
        db.commit()
    except Exception:
        db.rollback()
        raise
    return {k: v for k, v in plan.items() if not k.startswith("_")} | {"restored": True}


def _parents_first(rows: list[dict]) -> list[dict]:
    """A return or correction points at its original: insert the original first."""
    ids, done, out, pending = {r["id"] for r in rows}, set(), [], list(rows)
    while pending:
        later = []
        for r in pending:
            refs = {r.get("returns_id"), r.get("corrects_id")} & ids
            (out.append(r) or done.add(r["id"])) if refs <= done else later.append(r)
        if len(later) == len(pending):  # a loop cannot happen with real data; keep going rather than hang
            out += later
            break
        pending = later
    return out
