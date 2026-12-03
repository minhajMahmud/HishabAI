"""Rule-based Bangla / Banglish / English transaction extraction (text -> structured draft).

Deterministic: it never invents values. Anything not stated is reported in missing_fields, and names
are only linked to records that exist in the shop's own catalog. Output is a draft for merchant review."""
import re

from ai_services.shared.text import best_match, normalize, to_number, tokens

KIND_WORDS = {
    "sale": ("বিক্রি", "বেচ", "বেচলাম", "বাকিতে", "sold", "sell", "sale", "becha", "bechlam", "bikri"),
    "purchase": ("কিনলাম", "কিনেছি", "কিনছি", "কেনা", "ক্রয়", "ক্রয়", "আনলাম", "kinlam", "kinechi", "bought",
                 "purchase", "purchased", "kena"),
    "expense": ("খরচ", "বিল", "ভাড়া", "ভাড়া", "বেতন", "expense", "bill", "rent", "salary", "khoroch"),
}
UNITS = {
    "kg": "kg", "কেজি": "kg", "কেজির": "kg", "kilo": "kg", "gram": "g", "গ্রাম": "g", "g": "g",
    "liter": "litre", "litre": "litre", "লিটার": "litre", "l": "litre", "পিস": "piece", "piece": "piece",
    "pcs": "piece", "টা": "piece", "টি": "piece", "প্যাকেট": "packet", "packet": "packet", "ডজন": "dozen",
    "dozen": "dozen", "বস্তা": "sack", "bosta": "sack", "box": "box", "বক্স": "box",
}
MONEY = ("টাকা", "taka", "tk", "৳", "টাকার", "takar")
PER = ("করে", "kore", "প্রতি", "each", "per", "dore", "দরে")
PAID = ("দিসে", "দিছে", "দিয়েছে", "দিয়েছে", "দিল", "দিলো", "জমা", "পরিশোধ", "পেলাম", "পাইছি", "paid", "dise",
        "dice", "diyeche", "joma", "nogod", "নগদ", "cash")
# "I gave" means a sale only when no purchase/expense word is present ("ভাড়া দিলাম" is an expense).
GAVE = ("দিলাম", "দিছি", "দিয়েছি", "দিয়েছি", "dilam", "dichi", "diyechi")
DUE = ("বাকি", "baki", "due", "credit")
TOTAL = ("মোট", "total", "sob", "সব")


def _money_mentions(words: list[str]) -> list[tuple[int, float]]:
    found = []
    for i, word in enumerate(words):
        value = to_number(word)
        if value is None:
            continue
        before = words[i - 1] if i > 0 else ""
        after = words[i + 1] if i + 1 < len(words) else ""
        if after in MONEY or before == "৳":
            found.append((i, value))
    return found


def parse(text: str, customers: list[tuple[str, str]], products: list[tuple[str, str]]) -> dict:
    words = tokens(normalize(text))
    result: dict = {"kind": None, "customer": None, "product": None, "quantity": None, "unit": None,
                    "unit_price_paisa": None, "total_paisa": None, "paid_paisa": None, "due_paisa": None,
                    "missing_fields": [], "warnings": []}
    joined = " ".join(words)
    kinds = [k for k, keys in KIND_WORDS.items() if any(re.search(rf"(^|\s){re.escape(w)}", joined) for w in keys)]
    if not kinds and any(w in GAVE for w in words):
        kinds = ["sale"]
    if len(kinds) == 1:
        result["kind"] = kinds[0]
    elif len(kinds) > 1:
        result["warnings"].append("ambiguous_kind")

    money = _money_mentions(words)
    money_index = {i for i, _ in money}
    for i, word in enumerate(words):
        value = to_number(word)
        if value is None or i in money_index or i + 1 >= len(words):
            continue
        unit = UNITS.get(words[i + 1])
        if unit and result["quantity"] is None:
            result["quantity"], result["unit"] = value, unit

    unassigned = []
    for i, value in money:
        after = words[i + 2] if i + 2 < len(words) else ""
        before = words[i - 1] if i > 0 else ""
        paisa = round(value * 100)
        # The word right after "<n> টাকা" decides first; the word before only for "প্রতি <n>" / "মোট <n>".
        if after in PER or before in PER:
            result["unit_price_paisa"] = paisa
        elif after in PAID:
            result["paid_paisa"] = paisa
        elif after in DUE:
            result["due_paisa"] = paisa
        elif before in TOTAL:
            result["total_paisa"] = paisa
        else:
            unassigned.append(paisa)
    if unassigned and result["total_paisa"] is None and result["unit_price_paisa"] is None:
        result["total_paisa"] = unassigned.pop(0)
    if unassigned:
        result["warnings"].append("unassigned_amounts")

    quantity = result["quantity"]
    if result["unit_price_paisa"] is not None and quantity:
        computed = round(quantity * result["unit_price_paisa"])
        if result["total_paisa"] is not None and result["total_paisa"] != computed:
            result["warnings"].append("total_mismatch")
        result["total_paisa"] = computed
    elif result["total_paisa"] is not None and quantity:
        result["unit_price_paisa"] = round(result["total_paisa"] / quantity)
    total = result["total_paisa"]
    if result["kind"] == "expense" and total is not None and result["paid_paisa"] is None and result["due_paisa"] is None:
        result["paid_paisa"] = total  # Expenses are recorded as paid in full (same rule as manual entry).
    if total is not None:
        if result["paid_paisa"] is None and result["due_paisa"] is not None:
            result["paid_paisa"] = total - result["due_paisa"]
        if result["paid_paisa"] is not None:
            if result["paid_paisa"] > total:
                result["warnings"].append("paid_exceeds_total")
            result["due_paisa"] = total - result["paid_paisa"]

    customer = best_match(words, customers)
    result["customer"] = ({"id": customer[0], "name": customer[1], "score": customer[2]} if customer else None)
    product = best_match(words, products)
    result["product"] = ({"id": product[0], "name": product[1], "score": product[2]} if product else None)

    required = ["kind", "total_paisa", "paid_paisa"]
    if result["kind"] in (None, "sale", "purchase"):
        required += ["product", "quantity", "unit_price_paisa"]
    result["missing_fields"] = [f for f in required if result[f] is None]
    if result["kind"] == "sale" and (result["due_paisa"] or 0) > 0 and result["customer"] is None:
        result["missing_fields"].append("customer")
    if any(w for w in words if len(w) > 2) and product is None and result["kind"] in ("sale", "purchase"):
        result["warnings"].append("product_not_matched")
    # Share of required fields that were found; low values must be clarified before confirmation.
    result["confidence"] = round(1 - len(result["missing_fields"]) / max(len(required), 1), 3)
    return result
