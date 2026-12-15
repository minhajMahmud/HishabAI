from typing import Annotated

from fastapi import APIRouter, Query, Response

from app.api.deps import DB, CurrentShop, staff_with
from app.schemas.business import CountDecisionIn, CountLinesIn, StockCountDetailOut, StockCountIn, StockCountOut
from app.services import stock_counts

router = APIRouter(prefix="/stock-counts", tags=["inventory"])
CanInventory = staff_with("inventory")


@router.post("", response_model=StockCountDetailOut, status_code=201)
def start_count(data: StockCountIn, ctx: CanInventory, db: DB, response: Response):
    count, duplicate = stock_counts.start(db, ctx, data)
    db.commit()
    if duplicate:
        response.status_code = 200
    return stock_counts.detail(db, count)


@router.get("", response_model=list[StockCountOut])
def list_counts(ctx: CanInventory, db: DB, limit: Annotated[int, Query(ge=1, le=100)] = 20,
                offset: Annotated[int, Query(ge=0)] = 0):
    return stock_counts.list_counts(db, ctx, limit, offset)


@router.get("/{count_id}", response_model=StockCountDetailOut)
def get_count(count_id: str, ctx: CanInventory, db: DB):
    return stock_counts.detail(db, stock_counts.get(db, ctx, count_id))


@router.put("/{count_id}/lines", response_model=StockCountDetailOut)
def save_lines(count_id: str, data: CountLinesIn, ctx: CanInventory, db: DB):
    count = stock_counts.save_lines(db, ctx, count_id, data.lines)
    db.commit()
    return stock_counts.detail(db, count)


@router.post("/{count_id}/submit", response_model=StockCountDetailOut)
def submit_count(count_id: str, ctx: CanInventory, db: DB):
    count = stock_counts.submit(db, ctx, count_id)
    db.commit()
    return stock_counts.detail(db, count)


# Approval changes stock and could hide losses if misused, so only the shop owner (CurrentShop) decides.
@router.post("/{count_id}/approve", response_model=StockCountDetailOut)
def approve_count(count_id: str, data: CountDecisionIn, ctx: CurrentShop, db: DB):
    count = stock_counts.approve(db, ctx, count_id, data.note)
    db.commit()
    return stock_counts.detail(db, count)


@router.post("/{count_id}/reject", response_model=StockCountDetailOut)
def reject_count(count_id: str, data: CountDecisionIn, ctx: CurrentShop, db: DB):
    count = stock_counts.reject(db, ctx, count_id, data.note)
    db.commit()
    return stock_counts.detail(db, count)
