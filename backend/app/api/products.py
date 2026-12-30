import json
from typing import Literal

from fastapi import APIRouter

from app.api.deps import DB, CurrentStaffShop, staff_with
from app.schemas.business import (MovementOut, PackOpenIn, PriceOut, ProductImageOut, ProductIn, ProductOut,
                                  StockAdjustIn)
from app.services import inventory

router = APIRouter(prefix="/products", tags=["inventory"])
CanInventory = staff_with("inventory")


@router.get("", response_model=list[ProductOut])
def list_products(ctx: CurrentStaffShop, db: DB, q: str | None = None, include_inactive: bool = False,
                  status: Literal["out_of_stock", "low", "dead", "normal"] | None = None):
    return inventory.list_products(db, ctx, q, include_inactive, status)


@router.get("/categories", response_model=list[str])
def categories(ctx: CurrentStaffShop, db: DB):
    return sorted({p.category for p in inventory.list_products(db, ctx, None, True)})


@router.get("/units", response_model=list[str])
def units(ctx: CurrentStaffShop, db: DB):
    return sorted({p.unit for p in inventory.list_products(db, ctx, None, True)})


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


@router.get("/{product_id}/image", response_model=ProductImageOut)
def product_image(product_id: str, ctx: CurrentStaffShop, db: DB):
    return inventory.product_image(db, ctx, product_id)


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
    return MovementOut(id=movement.id, product_id=movement.product_id, transaction_id=None,
                       quantity_change=float(movement.quantity_change), kind=movement.kind, reason=movement.reason,
                       note=movement.note, occurred_at=movement.occurred_at,
                       pack_change=float(movement.pack_change or 0), unit_packs=_unit_packs(movement))


@router.post("/open-pack", response_model=MovementOut, status_code=201)
def open_pack(data: PackOpenIn, ctx: CanInventory, db: DB):
    """Open whole packs into loose stock (1 বস্তা -> 25 কেজি loose). Total stock stays the same."""
    movement, _ = inventory.open_pack(db, ctx, data)
    db.commit()
    return MovementOut(id=movement.id, product_id=movement.product_id, transaction_id=None,
                       quantity_change=0, kind=movement.kind, reason=movement.reason, note=movement.note,
                       occurred_at=movement.occurred_at, pack_change=float(movement.pack_change),
                       unit_packs=_unit_packs(movement))


def _unit_packs(movement) -> dict[str, float]:
    return {k: float(v) for k, v in json.loads(movement.unit_packs).items()} if movement.unit_packs else {}
