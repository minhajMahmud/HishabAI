from datetime import date
from typing import Literal

from fastapi import APIRouter

from app.api.deps import DB, staff_with
from app.services import journal, reports

router = APIRouter(tags=["reports"])
Period = Literal["daily", "weekly", "monthly", "custom"]
ReportType = Literal["sales", "expenses", "purchases", "inventory", "customer_dues", "supplier_outstanding",
                     "analytics"]
# Report screens need `reports`; the finance summary and P&L need `finance` (owner holds both).
CanReports = staff_with("reports")
CanFinance = staff_with("finance")


@router.get("/finance/dashboard")
def dashboard(ctx: CanFinance, db: DB) -> dict:
    return reports.dashboard(db, ctx, ctx.shop.opening_cash_paisa)


@router.get("/finance/profit-loss")
def profit_loss(ctx: CanFinance, db: DB, period: Period = "monthly", start: date | None = None,
                end: date | None = None) -> dict:
    first, last = reports.period_bounds(period, start, end)
    return reports.profit_and_loss(db, ctx, first, last)


@router.get("/finance/journal")
def journal_report(ctx: CanFinance, db: DB, period: Period = "monthly", start: date | None = None,
                   end: date | None = None) -> dict:
    """Double-entry journal and trial balance, derived from the shop's records (nothing extra is stored)."""
    first, last = reports.period_bounds(period, start, end)
    return journal.journal(db, ctx, first, last)


@router.get("/reports/{report_type}")
def report(report_type: ReportType, ctx: CanReports, db: DB, period: Period = "daily", start: date | None = None,
           end: date | None = None) -> dict:
    first, last = reports.period_bounds(period, start, end)
    return reports.report(db, ctx, report_type, first, last)
