"""FR-FIN-01, FR-FIN-03, FR-REPORT-01..06. One set of formulas for dashboard, P&L and reports,
matching the Flutter calculators (cancelled records excluded; cash figures use CASH-method amounts only)."""
from bisect import bisect_right
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app.config.settings import get_settings
from app.core.errors import AppError
from app.core.time import as_utc, utcnow
from app.models import Customer, InventoryMovement, Payment, PriceHistory, Product, Supplier, Transaction
from app.services import inventory, ledger
from app.services.context import Ctx


def tz() -> ZoneInfo:
    return ZoneInfo(get_settings().shop_timezone)


def period_bounds(period: str, start: date | None, end: date | None, today: date | None = None) -> tuple[date, date]:
    """Inclusive local dates for daily / weekly / monthly / custom periods."""
    today = today or utcnow().astimezone(tz()).date()
    if period == "daily":
        return today, today
    if period == "weekly":
        return today - timedelta(days=6), today
    if period == "monthly":
        return today.replace(day=1), today
    if start is None:
        raise AppError("ERR-REPORT-001")
    if end is None:
        raise AppError("ERR-REPORT-002")
    if end < start:
        raise AppError("ERR-REPORT-003")
    return start, end


def utc_range(start: date, end: date) -> tuple[datetime, datetime]:
    zone = tz()
    return (datetime.combine(start, time.min, zone).astimezone(ZoneInfo("UTC")),
            datetime.combine(end + timedelta(days=1), time.min, zone).astimezone(ZoneInfo("UTC")))


def local_day(value: datetime) -> date:
    return as_utc(value).astimezone(tz()).date()


@dataclass
class Snapshot:
    transactions: list[Transaction]
    payments: list[Payment]


def snapshot(db: Session, shop_id: str, start: datetime | None = None, end: datetime | None = None) -> Snapshot:
    tq = select(Transaction).where(Transaction.shop_id == shop_id, Transaction.status == "CONFIRMED")
    pq = select(Payment).where(Payment.shop_id == shop_id)
    if start:
        tq, pq = tq.where(Transaction.occurred_at >= start), pq.where(Payment.occurred_at >= start)
    if end:
        tq, pq = tq.where(Transaction.occurred_at < end), pq.where(Payment.occurred_at < end)
    return Snapshot(list(db.scalars(tq)), list(db.scalars(pq)))


def cash_balance(opening: int, snap: Snapshot) -> tuple[int, bool]:
    balance, known = opening, True
    for t in snap.transactions:
        if t.payment_method == "UNKNOWN" and t.paid_paisa > 0:
            known = False
        elif t.payment_method == "CASH":
            balance += t.paid_paisa if t.kind == "sale" else -t.paid_paisa
    for p in snap.payments:
        if p.method == "CASH":
            balance += p.amount_paisa if p.direction == "customerReceipt" else -p.amount_paisa
    return balance, known


def dashboard(db: Session, ctx: Ctx, opening_cash: int) -> dict:
    today = utcnow().astimezone(tz()).date()
    start, end = utc_range(today, today)
    everything = snapshot(db, ctx.shop_id)
    balance, balance_known = cash_balance(opening_cash, everything)
    todays = [t for t in everything.transactions if start <= as_utc(t.occurred_at) < end]
    sales = [t for t in todays if t.kind == "sale"]
    received_known = not any(t.payment_method == "UNKNOWN" and t.paid_paisa > 0 for t in sales)
    received = sum(t.paid_paisa for t in sales if t.payment_method == "CASH") + sum(
        p.amount_paisa for p in everything.payments
        if p.method == "CASH" and p.direction == "customerReceipt" and start <= as_utc(p.occurred_at) < end)
    return {
        "date": today.isoformat(),
        "today_sales_paisa": sum(t.total_paisa for t in sales),
        "today_expenses_paisa": sum(t.total_paisa for t in todays if t.kind == "expense"),
        "cash_received_today_paisa": received,
        "credit_sales_today_paisa": sum(t.due_paisa for t in sales),
        "customer_dues_paisa": sum(v for v in ledger.balances(db, ctx.shop_id, "customer").values()),
        "supplier_outstanding_paisa": sum(v for v in ledger.balances(db, ctx.shop_id, "supplier").values()),
        "cash_balance_paisa": balance,
        "cash_received_known": received_known,
        "cash_balance_known": balance_known,
    }


def _cost_lookup(db: Session, shop_id: str):
    """Purchase price effective at a given time, from price history (same rule as the Flutter P&L)."""
    history: dict[str, list[tuple[datetime, int]]] = defaultdict(list)
    for row in db.scalars(select(PriceHistory).where(PriceHistory.shop_id == shop_id)
                          .order_by(PriceHistory.effective_at)):
        history[row.product_id].append((as_utc(row.effective_at), row.purchase_price_paisa))
    fallback = {p.id: p.purchase_price_paisa for p in db.scalars(select(Product).where(Product.shop_id == shop_id))}

    def cost(product_id: str, at: datetime) -> int:
        entries = history.get(product_id, [])
        index = bisect_right([e[0] for e in entries], as_utc(at)) - 1
        return entries[index][1] if index >= 0 else (entries[0][1] if entries else fallback.get(product_id, 0))

    return cost


def profit_and_loss(db: Session, ctx: Ctx, start: date, end: date) -> dict:
    begin, finish = utc_range(start, end)
    snap = snapshot(db, ctx.shop_id, begin, finish)
    cost = _cost_lookup(db, ctx.shop_id)
    revenue = sum(t.total_paisa for t in snap.transactions if t.kind == "sale")
    cogs = 0
    for t in snap.transactions:
        if t.kind == "sale":
            cogs += sum(int((Decimal(i.quantity) * cost(i.product_id, t.occurred_at)).to_integral_value())
                        for i in t.items)
    expenses = sum(t.total_paisa for t in snap.transactions if t.kind == "expense")
    return {"start": start.isoformat(), "end": end.isoformat(), "revenue_paisa": revenue, "cogs_paisa": cogs,
            "gross_profit_paisa": revenue - cogs, "expenses_paisa": expenses,
            "net_profit_paisa": revenue - cogs - expenses,
            "purchases_paisa": sum(t.total_paisa for t in snap.transactions if t.kind == "purchase")}


def report(db: Session, ctx: Ctx, report_type: str, start: date, end: date) -> dict:
    begin, finish = utc_range(start, end)
    snap = snapshot(db, ctx.shop_id, begin, finish)
    rows: list[dict] = []
    if report_type == "sales":
        by_day: dict[str, dict] = {}
        for t in snap.transactions:
            if t.kind != "sale":
                continue
            day = by_day.setdefault(local_day(t.occurred_at).isoformat(),
                                    {"date": local_day(t.occurred_at).isoformat(), "count": 0,
                                     "total_paisa": 0, "paid_paisa": 0, "due_paisa": 0})
            day["count"] += 1
            day["total_paisa"] += t.total_paisa
            day["paid_paisa"] += t.paid_paisa
            day["due_paisa"] += t.due_paisa
        rows = sorted(by_day.values(), key=lambda r: r["date"])
    elif report_type == "expenses":
        by_category: dict[str, int] = defaultdict(int)
        for t in snap.transactions:
            if t.kind == "expense":
                by_category[t.expense_category or "other"] += t.total_paisa
        rows = [{"category": k, "total_paisa": v} for k, v in sorted(by_category.items())]
    elif report_type == "purchases":
        by_supplier: dict[str, dict] = {}
        for t in snap.transactions:
            if t.kind == "purchase":
                row = by_supplier.setdefault(t.supplier_id, {"supplier_id": t.supplier_id, "supplier_name": t.party_name,
                                                             "count": 0, "total_paisa": 0, "due_paisa": 0})
                row["count"] += 1
                row["total_paisa"] += t.total_paisa
                row["due_paisa"] += t.due_paisa
        rows = list(by_supplier.values())
    elif report_type == "inventory":
        rows = [{"product_id": p.id, "name": p.name, "category": p.category, "unit": p.unit, "stock": p.stock,
                 "minimum_stock": p.minimum_stock, "status": p.status,
                 "stock_value_paisa": int(round(p.stock * p.purchase_price_paisa))}
                for p in inventory.list_products(db, ctx, None, False)]
    elif report_type == "stock_movements":
        change = InventoryMovement.quantity_change
        rows = [{"product_id": pid, "name": name, "unit": unit, "kind": kind, "state": state, "count": count,
                 "quantity_in": float(gained), "quantity_out": float(lost)}
                for pid, name, unit, kind, state, count, gained, lost in db.execute(
                    select(Product.id, Product.name, Product.unit, InventoryMovement.kind, InventoryMovement.state,
                           func.count(), func.sum(case((change > 0, change), else_=0)),
                           func.sum(case((change < 0, -change), else_=0)))
                    .join(Product, Product.id == InventoryMovement.product_id)
                    .where(InventoryMovement.shop_id == ctx.shop_id, InventoryMovement.occurred_at >= begin,
                           InventoryMovement.occurred_at < finish)
                    .group_by(Product.id, Product.name, Product.unit, InventoryMovement.kind, InventoryMovement.state)
                    .order_by(Product.name, InventoryMovement.kind, InventoryMovement.state))]
    elif report_type == "held_stock":  # Damaged and quarantined stock now; the period does not apply.
        rows = [{"product_id": p.id, "name": p.name, "unit": p.unit, "damaged": p.damaged,
                 "quarantined": p.quarantined,
                 "held_value_paisa": int(round((p.damaged + p.quarantined) * p.purchase_price_paisa))}
                for p in inventory.list_products(db, ctx, None, True) if p.damaged or p.quarantined]
    elif report_type == "customer_dues":
        dues = ledger.balances(db, ctx.shop_id, "customer")
        names = {c.id: c.name for c in db.scalars(select(Customer).where(Customer.shop_id == ctx.shop_id))}
        rows = [{"customer_id": k, "name": names.get(k, ""), "due_paisa": v}
                for k, v in sorted(dues.items(), key=lambda kv: -kv[1]) if v > 0]
    elif report_type == "supplier_outstanding":
        outstanding = ledger.balances(db, ctx.shop_id, "supplier")
        names = {s.id: s.name for s in db.scalars(select(Supplier).where(Supplier.shop_id == ctx.shop_id))}
        rows = [{"supplier_id": k, "name": names.get(k, ""), "outstanding_paisa": v}
                for k, v in sorted(outstanding.items(), key=lambda kv: -kv[1]) if v > 0]
    elif report_type == "analytics":
        revenue: dict[str, int] = defaultdict(int)
        names = {p.id: p.name for p in db.scalars(select(Product).where(Product.shop_id == ctx.shop_id))}
        for t in snap.transactions:
            if t.kind == "sale":
                for i in t.items:
                    revenue[i.product_id] += i.total_paisa
        top = sorted(revenue.items(), key=lambda kv: -kv[1])[:10]
        pnl = profit_and_loss(db, ctx, start, end)
        return {"type": report_type, "start": start.isoformat(), "end": end.isoformat(), "profit_and_loss": pnl,
                "top_products": [{"product_id": k, "name": names.get(k, ""), "revenue_paisa": v} for k, v in top],
                "rows": []}
    else:
        raise AppError("ERR-API-404", 404)
    return {"type": report_type, "start": start.isoformat(), "end": end.isoformat(), "rows": rows}
