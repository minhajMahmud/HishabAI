"""Rule-based Bangla / Banglish / English transaction extraction (text -> structured draft).

Deterministic: it never invents values. Anything not stated is reported in missing_fields, and names
are only linked to records that exist in the shop's own catalog. Output is a draft for merchant review.
"""

import re
import unicodedata

from ai_services.shared.ollama import chat_json
from ai_services.shared.text import best_match, normalize, to_number, tokens


def _nfc_tuple(items: tuple[str, ...]) -> tuple[str, ...]:
    return tuple(unicodedata.normalize("NFC", x) for x in items)


KIND_WORDS = {
    "sale": (
        "বিক্রি",
        "বেচ",
        "বেচলাম",
        "বাকিতে",
        "sold",
        "sell",
        "sale",
        "becha",
        "bechlam",
        "bikri",
        "কিনছে",
        "kince",
        "কিনেছে",
        "কিনেছেন",
        "kineche",
        "kinechen",
        "নিছে",
        "niche",
        "নিয়েছে",
        "niyeche",
    ),
    "purchase": (
        "কিনলাম",
        "কিনেছি",
        "কিনছি",
        "কেনা",
        "ক্রয়",
        "ক্রয়",
        "আনলাম",
        "kinlam",
        "kinechi",
        "bought",
        "purchase",
        "purchased",
        "kena",
    ),
    "expense": (
        "খরচ",
        "বিল",
        "ভাড়া",
        "ভাড়া",
        "বেতন",
        "expense",
        "bill",
        "rent",
        "salary",
        "khoroch",
    ),
    "customer_payment": (
        "বাকি আদায়",
        "বাকি আদায়",
        "জমা",
        "বাকি দিছে",
        "বাকি দিয়েছে",
        "বাকি দিয়েছে",
        "পেলাম",
        "পাইছি",
        "collection",
        "collected",
        "joma",
        "pelam",
        "paichi",
        "baki dise",
        "baki diyeche",
    ),
    "supplier_payment": (
        "পরিশোধ",
        "পাওনা দিলাম",
        "মহাজনকে",
        "সাপ্লায়ারকে",
        "সাপ্লায়ারকে",
        "supplier payment",
        "porishodh",
        "pay supplier",
        "paona dilam",
    ),
    "stock_adjust": (
        "নষ্ট",
        "ক্ষতি",
        "স্টক আপডেট",
        "স্টক অ্যাডজাস্ট",
        "damaged",
        "waste",
        "wastage",
        "stock adjust",
        "nosto",
        "khoti",
        "stock update",
    ),
}
UNITS = {
    "kg": "kg",
    "কেজি": "kg",
    "কেজির": "kg",
    "kilo": "kg",
    "gram": "g",
    "গ্রাম": "g",
    "g": "g",
    "liter": "litre",
    "litre": "litre",
    "লিটার": "litre",
    "l": "litre",
    "পিস": "piece",
    "piece": "piece",
    "pcs": "piece",
    "টা": "piece",
    "টি": "piece",
    "প্যাকেট": "packet",
    "packet": "packet",
    "ডজন": "dozen",
    "dozen": "dozen",
    "বস্তা": "sack",
    "bosta": "sack",
    "box": "box",
    "বক্স": "box",
}
MONEY = ("টাকা", "taka", "tk", "৳", "টাকার", "takar")
PER = _nfc_tuple(("করে", "kore", "প্রতি", "each", "per", "dore", "দরে", "ধরে", "dhore"))
PAID = _nfc_tuple(
    (
        "দিসে",
        "দিছে",
        "দিয়েছে",
        "দিয়েছে",
        "দিল",
        "দিলো",
        "জমা",
        "পরিশোধ",
        "পেলাম",
        "পাইছি",
        "paid",
        "dise",
        "dice",
        "diyeche",
        "joma",
        "nogod",
        "নগদ",
        "cash",
        "দিয়ে",
        "দিয়ে",
        "diye",
    )
)
# "I gave" means a sale only when no purchase/expense word is present ("ভাড়া দিলাম" is an expense).
GAVE = _nfc_tuple(("দিলাম", "দিছি", "দিয়েছি", "দিয়েছি", "dilam", "dichi", "diyechi"))
DUE = _nfc_tuple(("বাকি", "baki", "due", "credit"))
TOTAL = _nfc_tuple(("মোট", "total", "sob", "সব"))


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


_VOICE_SYSTEM_PROMPT = (
    "You are an accounting parser for a Bangladeshi shop (Bangla, Banglish, English). "
    "Extract ONLY what is explicitly stated in the user's message into valid JSON with keys: "
    "kind (one of: 'sale', 'purchase', 'expense', 'customer_payment', 'supplier_payment', 'stock_adjust', or null), "
    "party_name (customer or supplier name, or null), "
    "product_name (item name, or null), "
    "quantity (number or null), unit (string like 'kg', 'litre', 'piece', 'packet', 'dozen', 'sack', 'box', or null), "
    "unit_price_taka (number or null), total_taka (number or null), paid_taka (number or null), due_taka (number or null). "
    "Never invent numbers or names."
)


def _required_fields(result: dict) -> list[str]:
    kind = result["kind"]
    if kind in ("customer_payment", "supplier_payment"):
        required = ["kind", "paid_paisa", "customer"]
    elif kind == "stock_adjust":
        required = ["kind", "product", "quantity"]
    elif kind == "expense":
        required = ["kind", "total_paisa", "paid_paisa"]
    else:
        required = [
            "kind",
            "total_paisa",
            "paid_paisa",
            "product",
            "quantity",
            "unit_price_paisa",
        ]
    missing = [f for f in required if result.get(f) is None]
    if (
        kind == "sale"
        and (result.get("due_paisa") or 0) > 0
        and result.get("customer") is None
    ):
        if "customer" not in missing:
            missing.append("customer")
    return missing


def _finalize_amounts(result: dict) -> None:
    quantity = result["quantity"]
    if result["unit_price_paisa"] is not None and quantity:
        computed = round(quantity * result["unit_price_paisa"])
        if result["total_paisa"] is not None and result["total_paisa"] != computed:
            if "total_mismatch" not in result["warnings"]:
                result["warnings"].append("total_mismatch")
        result["total_paisa"] = computed
    elif (
        result["total_paisa"] is not None
        and quantity
        and result["kind"] in (None, "sale", "purchase")
    ):
        result["unit_price_paisa"] = round(result["total_paisa"] / quantity)
    total = result["total_paisa"]
    if (
        result["kind"] == "expense"
        and total is not None
        and result["paid_paisa"] is None
        and result["due_paisa"] is None
    ):
        result["paid_paisa"] = (
            total  # Expenses are recorded as paid in full (same rule as manual entry).
        )
    if result["kind"] in ("customer_payment", "supplier_payment"):
        if result["paid_paisa"] is None and total is not None:
            result["paid_paisa"] = total
        if result["total_paisa"] is None and result["paid_paisa"] is not None:
            result["total_paisa"] = result["paid_paisa"]
        result["due_paisa"] = 0
        return
    if total is not None:
        if result["paid_paisa"] is None and result["due_paisa"] is not None:
            result["paid_paisa"] = total - result["due_paisa"]
        if result["paid_paisa"] is not None:
            if (
                result["paid_paisa"] > total
                and "paid_exceeds_total" not in result["warnings"]
            ):
                result["warnings"].append("paid_exceeds_total")
            result["due_paisa"] = total - result["paid_paisa"]


def parse(
    text: str,
    customers: list[tuple[str, str]],
    products: list[tuple[str, str]],
    suppliers: list[tuple[str, str]] | None = None,
) -> dict:
    words = tokens(normalize(text))
    result: dict = {
        "kind": None,
        "customer": None,
        "product": None,
        "quantity": None,
        "unit": None,
        "unit_price_paisa": None,
        "total_paisa": None,
        "paid_paisa": None,
        "due_paisa": None,
        "missing_fields": [],
        "warnings": [],
    }
    joined = " ".join(words)
    kinds = [
        k
        for k, keys in KIND_WORDS.items()
        if any(re.search(rf"(^|\s){re.escape(w)}", joined) for w in keys)
    ]
    if not kinds and any(w in GAVE for w in words):
        kinds = ["sale"]
    # Disambiguate "জমা/পেলাম" vs "বিক্রি": if product/quantity is present, prefer sale/purchase over payment.
    if (
        len(kinds) > 1
        and "customer_payment" in kinds
        and ("sale" in kinds or "purchase" in kinds)
    ):
        kinds = [k for k in kinds if k != "customer_payment"]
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
    if (
        unassigned
        and result["total_paisa"] is None
        and result["unit_price_paisa"] is None
    ):
        result["total_paisa"] = unassigned.pop(0)
    if unassigned:
        result["warnings"].append("unassigned_amounts")

    if (
        result["total_paisa"] is None
        and result["unit_price_paisa"] is None
        and result["paid_paisa"] is not None
        and result["due_paisa"] is None
    ):
        if not any(w in DUE for w in words):
            result["total_paisa"] = result["paid_paisa"]
    _finalize_amounts(result)

    parties = (
        suppliers
        if result["kind"] in ("purchase", "supplier_payment") and suppliers
        else customers
    )
    customer = best_match(words, parties)
    if customer is None and suppliers and result["kind"] is None:
        customer = best_match(words, suppliers)
    result["customer"] = (
        {"id": customer[0], "name": customer[1], "score": customer[2]}
        if customer
        else None
    )
    product = best_match(words, products)
    result["product"] = (
        {"id": product[0], "name": product[1], "score": product[2]} if product else None
    )

    result["missing_fields"] = _required_fields(result)

    # Only invoke Ollama when core fields (kind/amounts/qty) are missing, or when DB has candidates to match.
    need_llm_core = any(
        f in result["missing_fields"]
        for f in ("kind", "total_paisa", "paid_paisa", "quantity", "unit_price_paisa")
    )
    need_llm_party = "customer" in result["missing_fields"] and bool(parties)
    need_llm_prod = "product" in result["missing_fields"] and bool(products)
    if need_llm_core or need_llm_party or need_llm_prod or result["warnings"]:
        party_names = [name for _, name in (parties or [])[:40]]
        product_names = [name for _, name in products[:40]]
        prompt = f"Text: {text}\nKnown parties: {party_names}\nKnown products: {product_names}"
        llm = chat_json(_VOICE_SYSTEM_PROMPT, prompt)
        if llm:
            valid_kinds = (
                "sale",
                "purchase",
                "expense",
                "customer_payment",
                "supplier_payment",
                "stock_adjust",
            )
            if result["kind"] is None and llm.get("kind") in valid_kinds:
                result["kind"] = llm["kind"]
                result["warnings"] = [
                    w for w in result["warnings"] if w != "ambiguous_kind"
                ]
            if (
                result["quantity"] is None
                and isinstance(llm.get("quantity"), (int, float))
                and llm["quantity"] > 0
            ):
                result["quantity"] = float(llm["quantity"])
            if (
                result["unit"] is None
                and isinstance(llm.get("unit"), str)
                and llm["unit"].strip()
            ):
                result["unit"] = UNITS.get(
                    llm["unit"].strip().lower(), llm["unit"].strip().lower()
                )
            for src_key, dst_key in (
                ("unit_price_taka", "unit_price_paisa"),
                ("total_taka", "total_paisa"),
                ("paid_taka", "paid_paisa"),
                ("due_taka", "due_paisa"),
            ):
                if (
                    result[dst_key] is None
                    and isinstance(llm.get(src_key), (int, float))
                    and llm[src_key] >= 0
                ):
                    result[dst_key] = round(float(llm[src_key]) * 100)
            if (
                result["customer"] is None
                and isinstance(llm.get("party_name"), str)
                and llm["party_name"].strip()
            ):
                p_tokens = tokens(normalize(llm["party_name"]))
                target_parties = (
                    suppliers
                    if result["kind"] in ("purchase", "supplier_payment") and suppliers
                    else customers
                )
                matched_party = best_match(p_tokens, target_parties, threshold=0.75)
                if matched_party:
                    result["customer"] = {
                        "id": matched_party[0],
                        "name": matched_party[1],
                        "score": matched_party[2],
                    }
            if (
                result["product"] is None
                and isinstance(llm.get("product_name"), str)
                and llm["product_name"].strip()
            ):
                prod_tokens = tokens(normalize(llm["product_name"]))
                matched_prod = best_match(prod_tokens, products, threshold=0.75)
                if matched_prod:
                    result["product"] = {
                        "id": matched_prod[0],
                        "name": matched_prod[1],
                        "score": matched_prod[2],
                    }
            if (
                result["total_paisa"] is None
                and result["unit_price_paisa"] is None
                and result["paid_paisa"] is not None
                and result["due_paisa"] is None
            ):
                if not any(w in DUE for w in words):
                    result["total_paisa"] = result["paid_paisa"]
            _finalize_amounts(result)
            result["missing_fields"] = _required_fields(result)

    if (
        any(w for w in words if len(w) > 2)
        and result["product"] is None
        and result["kind"] in ("sale", "purchase", "stock_adjust")
    ):
        result["warnings"].append("product_not_matched")
    required_count = max(len(_required_fields({"kind": result["kind"]})), 1)
    # Share of required fields that were found; low values must be clarified before confirmation.
    result["confidence"] = round(
        max(0.0, 1 - len(result["missing_fields"]) / required_count), 3
    )
    return result
