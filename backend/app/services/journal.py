"""Double-entry journal derived from the records the shop already keeps (transactions, payments, due adjustments,
stock movements). Nothing is stored: every entry is rebuilt on request, so it can never drift from the books.
Cancelled transactions are left out, like every other report. Costs use the same rule as the P&L (purchase price in
effect at the sale), so COGS here equals COGS there."""
from collections import defaultdict
from datetime import date
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.time import as_utc
from app.models import InventoryMovement, LedgerEntry, Product, Transaction
from app.services.context import Ctx
from app.services.reports import _cost_lookup, snapshot, utc_range

# Account code -> (Bangla, English). Codes are stable; the app shows the labels.
ACCOUNTS = {
    "cash": ("নগদ", "Cash"),
    "bank": ("ব্যাংক / মোবাইল ব্যাংকিং", "Bank / mobile banking"),
    "receivable": ("কাস্টমারের বাকি", "Accounts receivable"),
    "payable": ("সাপ্লায়ারের পাওনা", "Accounts payable"),
    "inventory": ("মজুদ পণ্য", "Inventory"),
    "sales": ("বিক্রি আয়", "Sales revenue"),
    "vat": ("ভ্যাট দেনা", "VAT payable"),
    "cogs": ("বিক্রিত পণ্যের খরচ", "Cost of goods sold"),
    "expense": ("খরচ", "Expenses"),
    "stock_change": ("স্টক সমন্বয় লাভ/ক্ষতি", "Stock adjustment gain/loss"),
    "equity": ("মালিকের মূলধন", "Owner's equity"),
}


def _money_account(method: str) -> str:
    return "cash" if method in ("CASH", "UNKNOWN") else "bank"


def _cost(items, cost, when) -> int:
    return sum(int((Decimal(i.quantity) * cost(i.product_id, when)).to_integral_value()) for i in items)


def journal(db: Session, ctx: Ctx, start: date, end: date) -> dict:
    begin, finish = utc_range(start, end)
    snap = snapshot(db, ctx.shop_id, begin, finish)
    cost = _cost_lookup(db, ctx.shop_id)
    entries: list[dict] = []

    def post(at, ref_type, ref_id, description, *lines):
        lines = [(account, debit, credit) for account, debit, credit in lines if debit or credit]
        if lines:
            assert sum(d for _, d, _ in lines) == sum(c for _, _, c in lines), (ref_type, ref_id)
            entries.append({"occurred_at": as_utc(at).isoformat(), "ref_type": ref_type, "ref_id": ref_id,
                            "description": description,
                            "lines": [{"account": a, "debit_paisa": d, "credit_paisa": c} for a, d, c in lines]})

    for t in snap.transactions:
        money = _money_account(t.payment_method)
        party = t.party_name or ""
        if t.kind == "sale":
            tax = t.tax_paisa or 0
            post(t.occurred_at, "sale", t.id, party,
                 (money, t.paid_paisa, 0), ("receivable", t.due_paisa, 0),
                 ("sales", 0, t.total_paisa - tax), ("vat", 0, tax))
            goods = _cost(t.items, cost, t.occurred_at)
            post(t.occurred_at, "sale", t.id, "COGS", ("cogs", goods, 0), ("inventory", 0, goods))
        elif t.kind == "saleReturn":
            post(t.occurred_at, "saleReturn", t.id, party,
                 ("sales", t.total_paisa, 0), (money, 0, t.paid_paisa), ("receivable", 0, t.due_paisa))
            # Back at the cost it left with: the original sale's time (same as the P&L).
            when = db.get(Transaction, t.returns_id).occurred_at if t.returns_id else t.occurred_at
            goods = _cost(t.items, cost, when)
            post(t.occurred_at, "saleReturn", t.id, "COGS", ("inventory", goods, 0), ("cogs", 0, goods))
        elif t.kind == "purchase":
            post(t.occurred_at, "purchase", t.id, party,
                 ("inventory", t.total_paisa, 0), (money, 0, t.paid_paisa), ("payable", 0, t.due_paisa))
        elif t.kind == "purchaseReturn":
            post(t.occurred_at, "purchaseReturn", t.id, party,
                 (money, t.paid_paisa, 0), ("payable", t.due_paisa, 0), ("inventory", 0, t.total_paisa))
        elif t.kind == "expense":
            post(t.occurred_at, "expense", t.id, t.expense_category,
                 ("expense", t.total_paisa, 0), (money, 0, t.total_paisa))

    for p in snap.payments:
        money = _money_account(p.method)
        if p.direction == "customerReceipt":
            post(p.occurred_at, "payment", p.id, p.party_name, (money, p.amount_paisa, 0),
                 ("receivable", 0, p.amount_paisa))
        else:
            post(p.occurred_at, "payment", p.id, p.party_name, ("payable", p.amount_paisa, 0),
                 (money, 0, p.amount_paisa))

    # Opening dues and manual due adjustments: the other side is the owner's equity.
    for e in db.scalars(select(LedgerEntry).where(
            LedgerEntry.shop_id == ctx.shop_id, LedgerEntry.source_type.in_(("opening", "adjustment")),
            LedgerEntry.occurred_at >= begin, LedgerEntry.occurred_at < finish)):
        amount = abs(e.delta_paisa)
        party, up = ("receivable", e.delta_paisa > 0) if e.customer_id else ("payable", e.delta_paisa < 0)
        # Receivable grows on the debit side, payable on the credit side.
        debit_party = up if party == "receivable" else not up
        post(e.occurred_at, e.source_type, e.id, e.description,
             (party, amount if debit_party else 0, 0 if debit_party else amount),
             ("equity", 0 if debit_party else amount, amount if debit_party else 0))

    # Stock that came in or went out without a bill, valued at the purchase price in effect then.
    names = dict(db.execute(select(Product.id, Product.name).where(Product.shop_id == ctx.shop_id)).all())
    for m in db.scalars(select(InventoryMovement).where(
            InventoryMovement.shop_id == ctx.shop_id, InventoryMovement.kind.in_(("opening", "adjustment")),
            InventoryMovement.occurred_at >= begin, InventoryMovement.occurred_at < finish)):
        value = int((abs(Decimal(m.quantity_change)) * cost(m.product_id, m.occurred_at)).to_integral_value())
        other = "equity" if m.kind == "opening" else "stock_change"
        gained = m.quantity_change > 0
        post(m.occurred_at, m.kind, m.id, f"{names.get(m.product_id, '')}: {m.reason}",
             ("inventory", value if gained else 0, 0 if gained else value),
             (other, 0 if gained else value, value if gained else 0))

    entries.sort(key=lambda e: e["occurred_at"])
    totals: dict[str, list[int]] = defaultdict(lambda: [0, 0])
    for entry in entries:
        for line in entry["lines"]:
            totals[line["account"]][0] += line["debit_paisa"]
            totals[line["account"]][1] += line["credit_paisa"]
    trial = [{"account": a, "label_bn": ACCOUNTS[a][0], "label_en": ACCOUNTS[a][1], "debit_paisa": d,
              "credit_paisa": c, "balance_paisa": d - c} for a, (d, c) in sorted(totals.items())]
    debit = sum(r["debit_paisa"] for r in trial)
    credit = sum(r["credit_paisa"] for r in trial)
    return {"start": start.isoformat(), "end": end.isoformat(), "entries": entries, "trial_balance": trial,
            "accounts": {a: {"bn": bn, "en": en} for a, (bn, en) in ACCOUNTS.items()},
            "total_debit_paisa": debit, "total_credit_paisa": credit, "balanced": debit == credit}
