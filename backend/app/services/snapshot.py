"""Download half of offline sync (AR-GAP-06): the shop's current records for a device to cache.

Balances and stock stay derived: entries before the window are folded into one opening row per party or
product, so a device sums the same ledger and movements the server does. Read access is open to every
active member (sales need the customer and product lists); writes stay permission-gated."""
import json
from datetime import timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.time import as_utc, utcnow
from app.models import Customer, InventoryMovement, LedgerEntry, Payment, PriceHistory, Product, Supplier, Transaction
from app.services import inventory, parties


def _iso(value) -> str:
    return as_utc(value).isoformat()


def snapshot(db: Session, shop_id: str, days: int) -> dict:
    now = utcnow()
    since = now - timedelta(days=days)
    in_shop = lambda model: select(model).where(model.shop_id == shop_id)  # noqa: E731
    opening_balances = [
        {"party_type": "customer" if customer_id else "supplier", "party_id": customer_id or supplier_id,
         "delta_paisa": int(total)}
        for customer_id, supplier_id, total in db.execute(
            select(LedgerEntry.customer_id, LedgerEntry.supplier_id, func.sum(LedgerEntry.delta_paisa))
            .where(LedgerEntry.shop_id == shop_id, LedgerEntry.occurred_at < since)
            .group_by(LedgerEntry.customer_id, LedgerEntry.supplier_id))
        if total
    ]
    # Sized packs (JSON per movement) are summed here, not in SQL.
    sized: dict[str, dict[str, float]] = {}
    for pid, raw in db.execute(select(InventoryMovement.product_id, InventoryMovement.unit_packs).where(
            InventoryMovement.shop_id == shop_id, InventoryMovement.occurred_at < since,
            InventoryMovement.unit_packs != "")):
        for name, n in json.loads(raw).items():
            sized.setdefault(pid, {})[name] = sized.get(pid, {}).get(name, 0) + float(n)
    opening_stock = [
        {"product_id": product_id, "quantity": float(total), "packs": float(packs or 0),
         "unit_packs": sized.get(product_id, {})}
        for product_id, total, packs in db.execute(
            select(InventoryMovement.product_id, func.sum(InventoryMovement.quantity_change),
                   func.sum(InventoryMovement.pack_change))
            .where(InventoryMovement.shop_id == shop_id, InventoryMovement.occurred_at < since)
            .group_by(InventoryMovement.product_id))
        if total or packs or sized.get(product_id)
    ]
    customers = list(db.scalars(in_shop(Customer)))
    names = parties.account_names(db, [c.phone for c in customers])
    return {
        "server_time": _iso(now),
        "since": _iso(since),
        "customers": [{"id": c.id, "name": c.name, "phone": c.phone, "address": c.address, "active": c.active,
                       "account_name": names.get(c.phone)} for c in customers],
        "suppliers": [{"id": s.id, "name": s.name, "contact_person": s.contact_person, "phone": s.phone,
                       "email": s.email, "address": s.address, "active": s.active}
                      for s in db.scalars(in_shop(Supplier))],
        "products": [{"id": p.id, "name": p.name, "category": p.category, "unit": p.unit,
                      "purchase_price_paisa": p.purchase_price_paisa, "selling_price_paisa": p.selling_price_paisa,
                      "minimum_stock": float(p.minimum_stock), "active": p.active, "created_at": _iso(p.created_at),
                      "supplier_id": p.supplier_id, "image_id": p.image_id, **inventory.variant_fields(p)}
                     for p in db.scalars(in_shop(Product))],
        # Whole history (one row per price change, small): the product page lists every change.
        "price_history": [{"id": h.id, "product_id": h.product_id, "purchase_price_paisa": h.purchase_price_paisa,
                           "selling_price_paisa": h.selling_price_paisa, "effective_at": _iso(h.effective_at)}
                          for h in db.scalars(in_shop(PriceHistory))],
        "opening_balances": opening_balances,
        "opening_stock": opening_stock,
        "ledger_entries": [{"id": e.id, "party_type": "customer" if e.customer_id else "supplier",
                            "party_id": e.customer_id or e.supplier_id, "description": e.description,
                            "delta_paisa": e.delta_paisa, "occurred_at": _iso(e.occurred_at)}
                           for e in db.scalars(in_shop(LedgerEntry).where(LedgerEntry.occurred_at >= since))],
        "inventory_movements": [{"id": m.id, "product_id": m.product_id, "transaction_id": m.transaction_id,
                                 "quantity_change": float(m.quantity_change), "reason": m.reason, "note": m.note,
                                 "pack_change": float(m.pack_change or 0), "unit_packs": m.unit_packs or "",
                                 "occurred_at": _iso(m.occurred_at)}
                                for m in db.scalars(in_shop(InventoryMovement)
                                                    .where(InventoryMovement.occurred_at >= since))],
        "transactions": [{"id": t.id, "kind": t.kind, "party_id": t.customer_id or t.supplier_id,
                          "party_name": t.party_name, "total_paisa": t.total_paisa, "paid_paisa": t.paid_paisa,
                          "due_paisa": t.due_paisa, "occurred_at": _iso(t.occurred_at), "note": t.note,
                          "payment_method": t.payment_method, "cancelled": t.status == "CANCELLED",
                          "returns_id": t.returns_id,
                          "items": [{"id": i.id, "product_id": i.product_id, "quantity": float(i.quantity),
                                     "unit_price_paisa": i.unit_price_paisa, "total_paisa": i.total_paisa,
                                     "entered_quantity": None if i.entered_quantity is None
                                     else float(i.entered_quantity),
                                     "entered_unit": i.entered_unit or "",
                                     "unit_factor": None if i.unit_factor is None else float(i.unit_factor),
                                     "entered_price_paisa": i.entered_price_paisa}
                                    for i in t.items]}
                         for t in db.scalars(in_shop(Transaction).where(Transaction.occurred_at >= since))],
        "payments": [{"id": p.id, "direction": p.direction, "party_id": p.customer_id or p.supplier_id,
                      "party_name": p.party_name, "amount_paisa": p.amount_paisa, "method": p.method,
                      "reference": p.reference, "note": p.note, "occurred_at": _iso(p.occurred_at)}
                     for p in db.scalars(in_shop(Payment).where(Payment.occurred_at >= since))],
    }
