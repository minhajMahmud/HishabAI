"""Business insights and cash-flow estimates computed from the shop's own records (FR-AI-01..04, FR-FIN-02).

Historical figures are facts; anything forward-looking is flagged is_estimate=True. No external model is
called and nothing here writes data: the backend passes in a read-only snapshot."""
from dataclasses import dataclass, field
from datetime import date, datetime


class InsufficientData(ValueError):
    pass


@dataclass
class BusinessSnapshot:
    today: date
    daily_sales: dict[date, int]  # last 28 local days, paisa
    daily_expenses: dict[date, int]
    low_stock: list[tuple[str, str, float, float]]  # (id, name, stock, minimum)
    dead_stock: list[tuple[str, str, float]]  # (id, name, stock)
    customer_dues: list[tuple[str, str, int]]  # (id, name, due)
    supplier_outstanding: list[tuple[str, str, int]]
    cash_balance_paisa: int
    cash_balance_known: bool
    history_days: int
    window: dict = field(default_factory=dict)  # 30-day totals for the forecast


def _taka(paisa: int) -> str:
    return f"৳{paisa / 100:,.2f}"


T = {
    "sales_up": ("বিক্রি বেড়েছে", "Sales are up"),
    "sales_down": ("বিক্রি কমেছে", "Sales are down"),
    "sales_desc": ("গত ৭ দিনে বিক্রি {now}, আগের ৭ দিনে {before} ({pct:+.0f}%)।",
                   "Sales in the last 7 days were {now} vs {before} in the previous 7 days ({pct:+.0f}%)."),
    "sales_rec_up": ("চাহিদা বেশি থাকা পণ্যের মজুদ ঠিক রাখুন।", "Keep fast-moving products in stock."),
    "sales_rec_down": ("কোন পণ্যের বিক্রি কমেছে তা রিপোর্টে দেখুন।",
                       "Check the sales report to see which products slowed down."),
    "sales_why": ("শুধু নিশ্চিত (বাতিল নয়) বিক্রির হিসাব থেকে তুলনা করা হয়েছে।",
                  "Compared using confirmed (not cancelled) sales only."),
    "expense_title": ("খরচ বেড়েছে", "Expenses increased"),
    "expense_desc": ("গত ৭ দিনে খরচ {now}, আগের ৭ দিনে {before}।",
                     "Expenses in the last 7 days were {now} vs {before} in the previous 7 days."),
    "expense_rec": ("খরচের খাতগুলো পর্যালোচনা করুন।", "Review your expense categories."),
    "expense_why": ("খরচ ২০% এর বেশি বেড়েছে।", "Expenses rose by more than 20%."),
    "low_title": ("{n}টি পণ্যের মজুদ কম", "{n} products are low on stock"),
    "low_desc": ("{names}", "{names}"),
    "low_rec": ("পরবর্তী ক্রয়ে এগুলো অর্ডার করুন।", "Reorder these in your next purchase."),
    "low_why": ("মজুদ সর্বনিম্ন সীমার সমান বা কম।", "Stock is at or below the minimum level you set."),
    "dead_title": ("{n}টি পণ্য ২১ দিনে বিক্রি হয়নি", "{n} products have not sold in 21 days"),
    "dead_rec": ("ছাড় বা প্রদর্শনের জায়গা বদলানোর কথা ভাবুন।", "Consider a discount or better shelf placement."),
    "dead_why": ("মজুদ আছে কিন্তু ২১ দিনে কোনো বিক্রি নেই।", "In stock but no sale recorded for 21 days."),
    "due_title": ("গ্রাহকদের মোট বাকি {total}", "Customers owe {total}"),
    "due_desc": ("সবচেয়ে বেশি বাকি: {names}", "Largest dues: {names}"),
    "due_rec": ("বড় বাকিগুলো আদায়ে যোগাযোগ করুন।", "Follow up on the largest dues."),
    "due_why": ("গ্রাহক খাতার বর্তমান ব্যালেন্স থেকে।", "From current customer ledger balances."),
    "sup_title": ("সরবরাহকারীদের পাওনা {total}", "You owe suppliers {total}"),
    "sup_rec": ("নগদ প্রবাহ অনুযায়ী পরিশোধের পরিকল্পনা করুন।", "Plan payments around your cash flow."),
    "sup_why": ("সরবরাহকারী খাতার বর্তমান ব্যালেন্স থেকে।", "From current supplier ledger balances."),
    "cash_title": ("আগামী ৭ দিনে নগদ ঘাটতির সম্ভাবনা", "Possible cash shortfall in the next 7 days"),
    "cash_desc": ("আনুমানিক ঘাটতি {gap}।", "Estimated shortfall {gap}."),
    "cash_rec": ("বাকি আদায় বাড়ান বা অপ্রয়োজনীয় খরচ পিছিয়ে দিন।",
                 "Collect dues or postpone non-essential spending."),
    "cash_why": ("গত ৩০ দিনের গড় আয়-ব্যয় থেকে অনুমান; এটি নিশ্চিত নয়।",
                 "Estimated from 30-day average inflows and outflows; not certain."),
    "last7": ("গত ৭ দিন", "Last 7 days"),
    "now": ("বর্তমান", "Current"),
    "next7": ("আগামী ৭ দিন", "Next 7 days"),
}


def _t(key: str, bn: bool, **kw) -> str:
    return T[key][0 if bn else 1].format(**kw)


def _sum_days(series: dict[date, int], today: date, start_offset: int, days: int) -> int:
    return sum(v for d, v in series.items() if start_offset <= (today - d).days < start_offset + days)


def forecast_cash_flow(snapshot: BusinessSnapshot, days: int) -> dict:
    if snapshot.history_days < 7:
        raise InsufficientData("at least 7 days of history are needed")
    w = snapshot.window
    span = max(min(snapshot.history_days, 30), 1)
    receivables = sum(d for *_, d in snapshot.customer_dues)
    payables = sum(d for *_, d in snapshot.supplier_outstanding)
    collections = min(receivables, round(w.get("customer_receipts", 0) / span * days))
    cash_sales = round(w.get("cash_sales", 0) / span * days)
    supplier_payments = min(payables, round(w.get("supplier_payments", 0) / span * days))
    requirement = round(w.get("cash_expenses", 0) / span * days) + supplier_payments
    available = snapshot.cash_balance_paisa
    shortfall = max(0, requirement - (available + collections + cash_sales))
    return {"days": days, "expected_collections_paisa": collections, "expected_cash_sales_paisa": cash_sales,
            "upcoming_supplier_payments_paisa": supplier_payments, "expected_requirement_paisa": requirement,
            "available_cash_paisa": available, "available_cash_known": snapshot.cash_balance_known,
            "shortfall_paisa": shortfall,
            # Heuristic: more history -> more confidence, capped; this is not a statistical interval.
            "confidence": round(min(0.85, snapshot.history_days / 60), 2), "is_estimate": True,
            "method": "30-day average of recorded cash flows"}


def generate(snapshot: BusinessSnapshot, bn: bool, now: datetime) -> list[dict]:
    recent_sales = _sum_days(snapshot.daily_sales, snapshot.today, 0, 7)
    earlier_sales = _sum_days(snapshot.daily_sales, snapshot.today, 7, 7)
    has_records = any(snapshot.daily_sales.values()) or any(snapshot.daily_expenses.values())
    if not has_records and not (snapshot.low_stock or snapshot.customer_dues or snapshot.supplier_outstanding):
        raise InsufficientData("no business records yet")
    stamp = now.isoformat()
    out: list[dict] = []

    def add(key, category, title, description, period, rec, why, priority, metric=None, estimate=False):
        out.append({"id": key, "category": category, "title": title, "description": description, "period": period,
                    "recommendation": rec, "explanation": why, "priority": priority, "generated_at": stamp,
                    "supporting_metric": metric, "is_estimate": estimate})

    if earlier_sales > 0 and recent_sales != earlier_sales:
        pct = (recent_sales - earlier_sales) / earlier_sales * 100
        up = pct > 0
        add("sales_trend", "sales", _t("sales_up" if up else "sales_down", bn),
            _t("sales_desc", bn, now=_taka(recent_sales), before=_taka(earlier_sales), pct=pct), _t("last7", bn),
            _t("sales_rec_up" if up else "sales_rec_down", bn), _t("sales_why", bn),
            "low" if up else ("high" if pct <= -30 else "medium"), f"{pct:+.0f}%")
    recent_exp = _sum_days(snapshot.daily_expenses, snapshot.today, 0, 7)
    earlier_exp = _sum_days(snapshot.daily_expenses, snapshot.today, 7, 7)
    if earlier_exp > 0 and recent_exp > earlier_exp * 1.2:
        add("expense_trend", "cashFlow", _t("expense_title", bn),
            _t("expense_desc", bn, now=_taka(recent_exp), before=_taka(earlier_exp)), _t("last7", bn),
            _t("expense_rec", bn), _t("expense_why", bn), "medium", _taka(recent_exp - earlier_exp))
    if snapshot.low_stock:
        names = ", ".join(f"{n} ({s:g}/{m:g})" for _, n, s, m in snapshot.low_stock[:5])
        add("low_stock", "inventory", _t("low_title", bn, n=len(snapshot.low_stock)), names, _t("now", bn),
            _t("low_rec", bn), _t("low_why", bn), "high", str(len(snapshot.low_stock)))
    if snapshot.dead_stock:
        names = ", ".join(n for _, n, _ in snapshot.dead_stock[:5])
        add("dead_stock", "inventory", _t("dead_title", bn, n=len(snapshot.dead_stock)), names, _t("now", bn),
            _t("dead_rec", bn), _t("dead_why", bn), "medium", str(len(snapshot.dead_stock)))
    dues = sorted((d for d in snapshot.customer_dues if d[2] > 0), key=lambda d: -d[2])
    if dues:
        total = sum(d[2] for d in dues)
        add("customer_dues", "dues", _t("due_title", bn, total=_taka(total)),
            _t("due_desc", bn, names=", ".join(f"{n} {_taka(v)}" for _, n, v in dues[:3])), _t("now", bn),
            _t("due_rec", bn), _t("due_why", bn), "high" if total > recent_sales else "medium", _taka(total))
    owed = [d for d in snapshot.supplier_outstanding if d[2] > 0]
    if owed:
        total = sum(d[2] for d in owed)
        add("supplier_outstanding", "alerts", _t("sup_title", bn, total=_taka(total)),
            ", ".join(f"{n} {_taka(v)}" for _, n, v in sorted(owed, key=lambda d: -d[2])[:3]), _t("now", bn),
            _t("sup_rec", bn), _t("sup_why", bn), "medium", _taka(total))
    try:
        forecast = forecast_cash_flow(snapshot, 7)
    except InsufficientData:
        forecast = None
    if forecast and forecast["shortfall_paisa"] > 0:
        add("cash_flow", "cashFlow", _t("cash_title", bn), _t("cash_desc", bn, gap=_taka(forecast["shortfall_paisa"])),
            _t("next7", bn), _t("cash_rec", bn), _t("cash_why", bn), "high", _taka(forecast["shortfall_paisa"]), True)
    if not out:
        raise InsufficientData("records exist but show nothing notable yet")
    return out
