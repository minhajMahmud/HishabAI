"""FR-AI-01..04 and FR-FIN-02 from the shop's own confirmed records (read-only)."""
from collections import defaultdict
from datetime import timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ai_services.business_intelligence.insights import BusinessSnapshot, InsufficientData, forecast_cash_flow, generate
from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.integrations import ai
from app.models import Customer, Shop, Supplier, Transaction
from app.services import inventory, ledger, reports
from app.services.context import Ctx


def build_snapshot(db: Session, ctx: Ctx, shop: Shop) -> BusinessSnapshot:
    now = utcnow()
    today = now.astimezone(reports.tz()).date()
    start, _ = reports.utc_range(today - timedelta(days=29), today)
    recent = reports.snapshot(db, ctx.shop_id, start)
    sales, expenses = defaultdict(int), defaultdict(int)
    window = defaultdict(int)
    for t in recent.transactions:
        day = reports.local_day(t.occurred_at)
        if t.kind in ("sale", "saleReturn"):
            sales[day] += t.total_paisa if t.kind == "sale" else -t.total_paisa
        elif t.kind == "expense":
            expenses[day] += t.total_paisa
        if t.payment_method == "CASH":
            # Refunds undo the matching cash flow: a sale refund lowers cash sales, a supplier refund lowers outflow.
            sign = -1 if t.kind.endswith("Return") else 1
            window["cash_sales" if t.kind in ("sale", "saleReturn") else "cash_expenses"] += sign * t.paid_paisa
    for p in recent.payments:
        if p.method == "CASH":
            window["customer_receipts" if p.direction == "customerReceipt" else "supplier_payments"] += p.amount_paisa
    products = inventory.list_products(db, ctx, None, False)
    customers = {c.id: c.name for c in db.scalars(select(Customer).where(Customer.shop_id == ctx.shop_id))}
    suppliers = {s.id: s.name for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id))}
    first = db.scalar(select(func.min(Transaction.occurred_at)).where(Transaction.shop_id == ctx.shop_id))
    balance, known = reports.cash_balance(shop.opening_cash_paisa, reports.snapshot(db, ctx.shop_id))
    return BusinessSnapshot(
        today=today, daily_sales=dict(sales), daily_expenses=dict(expenses),
        low_stock=[(p.id, p.name, p.stock, p.minimum_stock) for p in products if p.status in ("low", "out_of_stock")],
        dead_stock=[(p.id, p.name, p.stock) for p in products if p.status == "dead"],
        customer_dues=[(k, customers.get(k, ""), v) for k, v in ledger.balances(db, ctx.shop_id, "customer").items()],
        supplier_outstanding=[(k, suppliers.get(k, ""), v)
                              for k, v in ledger.balances(db, ctx.shop_id, "supplier").items()],
        cash_balance_paisa=balance, cash_balance_known=known,
        history_days=(now - as_utc(first)).days + 1 if first else 0, window=dict(window))


def insights(db: Session, ctx: Ctx, shop: Shop, lang: str) -> list[dict]:
    snapshot = build_snapshot(db, ctx, shop)

    def work() -> dict:
        try:
            return {"items": generate(snapshot, lang == "bn", utcnow())}
        except InsufficientData:
            return {"items": [], "insufficient": True}

    result = ai.run(db, shop_id=ctx.shop_id, kind="insights", model_name="rules-v1", input_ref=None, work=work,
                    timeout=30, unavailable_error="ERR-AI-003")
    if result.get("insufficient"):
        raise AppError("ERR-AI-002", 422)
    return result["items"]


def forecast(db: Session, ctx: Ctx, shop: Shop, days: int) -> dict:
    snapshot = build_snapshot(db, ctx, shop)
    try:
        return forecast_cash_flow(snapshot, days)
    except InsufficientData:
        raise AppError("ERR-FIN-004", 422) from None
