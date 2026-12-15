from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Query, Response

from app.api.deps import DB, CurrentStaffShop, staff_with
from app.schemas.business import (
    LedgerRowOut,
    MovementOut,
    PriceOut,
    ProductIn,
    ProductOut,
    StockAdjustIn,
    StockMoveIn,
    StockState,
    StockSummaryOut,
)
from app.services import inventory

router = APIRouter(prefix="/products", tags=["inventory"])
CanInventory = staff_with("inventory")


@router.get("", response_model=list[ProductOut])
def list_products(ctx: CurrentStaffShop, db: DB, q: str | None = None, include_inactive: bool = False,
                  status: Literal["out_of_stock", "low", "dead", "normal"] | None = None, category: str | None = None,
                  held: bool = False, sort: Literal["name", "stock_low", "stock_high", "value"] = "name",
                  limit: Annotated[int | None, Query(ge=1, le=500)] = None, offset: Annotated[int, Query(ge=0)] = 0):
    return inventory.list_products(db, ctx, q, include_inactive, status, category, held, sort, limit, offset)


@router.get("/categories", response_model=list[str])
def categories(ctx: CurrentStaffShop, db: DB):
    return sorted({p.category for p in inventory.list_products(db, ctx, None, True)})


@router.get("/units", response_model=list[str])
def units(ctx: CurrentStaffShop, db: DB):
    return sorted({p.unit for p in inventory.list_products(db, ctx, None, True)})


# Fixed paths stay above /{product_id}, which would otherwise capture them.
@router.get("/stock-summary", response_model=StockSummaryOut)
def stock_summary(ctx: CanInventory, db: DB):
    return inventory.summary(db, ctx)


@router.get("/stock-ledger", response_model=list[LedgerRowOut])
def stock_ledger(ctx: CanInventory, db: DB, product_id: str | None = None, category: str | None = None,
                 state: StockState | None = None, kind: str | None = None, transaction_id: str | None = None,
                 q: str | None = None, start: datetime | None = None, end: datetime | None = None,
                 limit: Annotated[int, Query(ge=1, le=200)] = 50,
                 offset: Annotated[int, Query(ge=0)] = 0):
    return inventory.stock_ledger(db, ctx, product_id=product_id, category=category, state=state, kind=kind,
                                  transaction_id=transaction_id, q=q, start=start, end=end, limit=limit, offset=offset)


@router.post("/stock-moves", response_model=ProductOut, status_code=201)
def move_stock(data: StockMoveIn, ctx: CanInventory, db: DB, response: Response):
    duplicate = inventory.move_stock(db, ctx, data)
    db.commit()
    if duplicate:
        response.status_code = 200
    return inventory.one_product(db, ctx, data.product_id)


@router.post("", response_model=ProductOut, status_code=201)
def create_product(data: ProductIn, ctx: CanInventory, db: DB):
    product = inventory.save_product(db, ctx, data)
    db.commit()
    return inventory.one_product(db, ctx, product.id)


@router.put("/{product_id}", response_model=ProductOut)
def update_product(product_id: str, data: ProductIn, ctx: CanInventory, db: DB):
    inventory.get_product(db, ctx, product_id)
    # Opening stock applies only at creation; later changes go through stock adjustments.
    inventory.save_product(db, ctx, data.model_copy(update={"id": product_id, "opening_stock": 0}))
    db.commit()
    return inventory.one_product(db, ctx, product_id)


@router.get("/{product_id}", response_model=ProductOut)
def get_product(product_id: str, ctx: CurrentStaffShop, db: DB):
    return inventory.one_product(db, ctx, product_id)


@router.get("/{product_id}/movements", response_model=list[MovementOut])
def movements(product_id: str, ctx: CurrentStaffShop, db: DB):
    return inventory.movements(db, ctx, product_id)


@router.get("/{product_id}/price-history", response_model=list[PriceOut])
def price_history(product_id: str, ctx: CurrentStaffShop, db: DB):
    return inventory.price_history(db, ctx, product_id)


@router.post("/stock-adjustments", response_model=MovementOut, status_code=201)
def adjust_stock(data: StockAdjustIn, ctx: CanInventory, db: DB):
    movement, _ = inventory.adjust_stock(db, ctx, data)
    db.commit()
    return inventory.movement_out(movement)
