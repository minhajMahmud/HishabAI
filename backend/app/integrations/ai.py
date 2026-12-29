"""Boundary between the backend and ai_services. Runs model work with a timeout and records every call
in ai_processing_records. Failures surface as explicit errors, never as fabricated results."""
import concurrent.futures
import time
from collections.abc import Callable

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.models import AIProcessingRecord

_pool = concurrent.futures.ThreadPoolExecutor(max_workers=2, thread_name_prefix="ai")


def run(db: Session, *, shop_id: str, kind: str, model_name: str, input_ref: str | None,
        work: Callable[[], dict], timeout: int, unavailable_error: str,
        unavailable: tuple[type[Exception], ...] = ()) -> dict:
    started = time.monotonic()
    # model_name is String(60): PostgreSQL rejects longer values (SQLite only ignored it).
    record = AIProcessingRecord(shop_id=shop_id, kind=kind, model_name=model_name[:60], input_ref=input_ref,
                                status="FAILED")
    # End the open transaction first: on SQLite every transaction holds the write lock (BEGIN IMMEDIATE),
    # and a model run of many seconds would block every other request of every shop meanwhile.
    db.commit()
    try:
        output = _pool.submit(work).result(timeout=timeout)
    except concurrent.futures.TimeoutError:
        record.error_id = unavailable_error
        raise AppError(unavailable_error, 503) from None
    except unavailable as exc:
        record.error_id = unavailable_error
        raise AppError(unavailable_error, 503, details={"reason": type(exc).__name__}) from None
    finally:
        record.duration_ms = int((time.monotonic() - started) * 1000)
        db.add(record)
    record.status, record.output = "SUCCEEDED", output
    return output
