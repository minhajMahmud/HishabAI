"""Rule-based Bangla / Banglish / English transaction extraction (text -> structured draft).

Deterministic: it never invents values. Anything not stated is reported in missing_fields, and names
are only linked to records that exist in the shop's own catalog. Output is a draft for merchant review."""
import re
import unicodedata
from datetime import date, timedelta
from decimal import Decimal

from ai_services.shared.ollama import chat_json
from ai_services.shared.text import match_candidates, merge_numbers, name_variants, normalize, skeleton, to_number, tokens


def _nfc_tuple(items: tuple[str, ...]) -> tuple[str, ...]:
    return tuple(unicodedata.normalize("NFC", x) for x in items)

KIND_WORDS = {
    "sale": ("বিক্রি", "বেচ", "বেচলাম", "বাকিতে", "sold", "sell", "sale", "becha", "bechlam", "bikri",
             "কিনছে", "kince", "কিনেছে", "কিনেছেন", "kineche", "kinechen", "নিছে", "niche", "নিয়েছে", "niyeche"),
    "purchase": ("কিনলাম", "কিনেছি", "কিনছি", "কেনা", "ক্রয়", "ক্রয়", "আনলাম", "kinlam", "kinechi", "bought",
                 "purchase", "purchased", "kena"),
    "expense": ("খরচ", "বিল", "ভাড়া", "ভাড়া", "বেতন", "expense", "bill", "rent", "salary", "khoroch"),
    "customer_payment": ("বাকি আদায়", "বাকি আদায়", "জমা", "বাকি দিছে", "বাকি দিয়েছে", "বাকি দিয়েছে", "পেলাম", "পাইছি",
                         "collection", "collected", "joma", "pelam", "paichi", "baki dise", "baki diyeche"),
    "supplier_payment": ("পরিশোধ", "পাওনা দিলাম", "মহাজনকে", "সাপ্লায়ারকে", "সাপ্লায়ারকে", "supplier payment",
                         "porishodh", "pay supplier", "paona dilam"),
    "stock_adjust": ("নষ্ট", "ক্ষতি", "স্টক আপডেট", "স্টক অ্যাডজাস্ট", "damaged", "waste", "wastage", "stock adjust",
                     "nosto", "khoti", "stock update"),
}
# Third person "took/bought" means the customer did: a sale. Whole words only, since "নিল"/"কিনল"
# begin "নিলাম"/"কিনলাম" (the shop buying).
SALE_WORDS_EXACT = _nfc_tuple(("নিল", "নিলো", "নিলেন", "nilo", "কিনল", "কিনলো", "কিনলেন", "kinlo"))
UNITS = {
    "kg": "kg", "কেজি": "kg", "কেজির": "kg", "kilo": "kg", "gram": "g", "গ্রাম": "g", "g": "g",
    "liter": "litre", "litre": "litre", "লিটার": "litre", "l": "litre", "পিস": "piece", "piece": "piece",
    "pcs": "piece", "টা": "piece", "টি": "piece", "প্যাকেট": "packet", "packet": "packet", "ডজন": "dozen",
    "dozen": "dozen", "বস্তা": "sack", "bosta": "sack", "box": "box", "বক্স": "box",
    "বোতল": "bottle", "bottle": "bottle", "botol": "bottle", "ক্যান": "can", "can": "can", "জার": "jar", "jar": "jar",
    "মিলি": "ml", "ml": "ml", "হালি": "hali", "hali": "hali", "পিচ": "piece", "পিছ": "piece", "pis": "piece",
}
UNITS = {unicodedata.normalize("NFC", k): v for k, v in UNITS.items()}
# "৫ পিস ২০ টাকার শ্যাম্পু": "<n> টাকার" right after a quantity is the price of one unit.
EACH_OF = _nfc_tuple(("টাকার", "takar"))
# Joins two items said in one breath ("... এবং ৫ পিস সানসিল্ক ...").
AND = _nfc_tuple(("এবং", "আর", "ও", "and", "abong", "ar"))
MONEY = _nfc_tuple(("টাকা", "taka", "tk", "৳", "টাকার", "takar", "টাকায়", "takay"))
PER = _nfc_tuple(("করে", "kore", "প্রতি", "each", "per", "dore", "দরে", "ধরে", "dhore"))
PAID = _nfc_tuple(("দিসে", "দিছে", "দিয়েছে", "দিয়েছে", "দিল", "দিলো", "জমা", "পরিশোধ", "পেলাম", "পাইছি", "paid", "dise",
        "dice", "দিলেন", "দিয়েছেন", "দিয়েছেন", "dilo", "dilen", "diyeche", "joma", "nogod", "নগদ", "cash", "দিয়ে", "দিয়ে", "diye"))
# "I gave" means a sale only when no purchase/expense word is present ("ভাড়া দিলাম" is an expense).
GAVE = _nfc_tuple(("দিলাম", "দিছি", "দিয়েছি", "দিয়েছি", "dilam", "dichi", "diyechi"))
DUE = _nfc_tuple(("বাকি", "baki", "due", "credit"))
TOTAL = _nfc_tuple(("মোট", "total", "sob", "সব"))
# First-person future: a promise ("দেবো", "পাবো", "korbo"), not a completed transaction. Third person
# ("দিবে" = the customer will pay later) is normal on credit sales and is not listed.
FUTURE = _nfc_tuple(("দেবো", "দিবো", "দেব", "দিব", "পাবো", "পাব", "করবো", "করব", "কিনবো", "কিনব", "বেচবো",
                     "নেবো", "নিবো", "আনবো", "debo", "dibo", "pabo", "korbo", "kinbo", "nibo", "anbo"))
# Payment-method stems; Bangla "নগদ" is cash, Latin "nagad" is the mobile wallet.
METHODS = {
    "CASH": _nfc_tuple(("নগদ", "ক্যাশ", "cash", "nogod", "hate hate")),
    "MOBILE_BANKING": _nfc_tuple(("বিকাশ", "রকেট", "bkash", "bikash", "rocket", "nagad", "upay")),
    "BANK": _nfc_tuple(("ব্যাংক", "ব্যাঙ্ক", "bank", "চেক", "cheque")),
}
DAYS = {unicodedata.normalize("NFC", k): v for k, v in {
    "আজ": 0, "আজকে": 0, "aj": 0, "ajke": 0, "today": 0, "গতকাল": -1, "gotokal": -1, "yesterday": -1}.items()}
# Also mean "tomorrow" / "day after tomorrow"; read as past only when nothing suggests the future.
DAYS_TWO_WAY = {unicodedata.normalize("NFC", k): v for k, v in {"কাল": -1, "kal": -1, "পরশু": -2, "porshu": -2}.items()}
FUTURE_HINTS = _nfc_tuple(("আগামীকাল", "আগামী", "agamikal", "tomorrow", "দিবে", "দেবে", "দিবেন", "দেবেন", "dibe", "debe"))
WEEKDAYS = {unicodedata.normalize("NFC", k): v for k, v in {
    "সোমবার": 0, "মঙ্গলবার": 1, "বুধবার": 2, "বৃহস্পতিবার": 3, "শুক্রবার": 4, "শনিবার": 5, "রবিবার": 6, "রোববার": 6,
    "monday": 0, "tuesday": 1, "wednesday": 2, "thursday": 3, "friday": 4, "saturday": 5, "sunday": 6}.items()}
LAST = _nfc_tuple(("গত", "last", "goto"))
AMBIGUITY_GAP = 0.1  # a runner-up this close to the best match means "ask", not "pick"


def _resolve(words: list[str], candidates: list[tuple[str, str]], threshold: float = 0.82):
    """(match, []) when one record clearly fits; (None, candidates) when several could; (None, []) when none."""
    found = match_candidates(words, candidates, threshold)
    as_dict = [{"id": cid, "name": name, "score": score} for cid, name, score in found[:5]]
    if found and found[0][2] >= threshold and (len(found) == 1 or found[1][2] < found[0][2] - AMBIGUITY_GAP):
        return as_dict[0], []
    # Both "ডাল" and "মুগ ডাল" fit "মুগ ডাল": the name that uses more of the spoken words is the one meant.
    close = [m for m in as_dict if m["score"] >= threshold and m["score"] >= found[0][2] - AMBIGUITY_GAP] if found else []
    if len(close) > 1:
        # Compared by sound, so "ডাল" is part of "Mug Dal" as much as of "মুগ ডাল".
        def sounds(m: dict) -> list[str]:
            return [skeleton(w) for w in normalize(m["name"]).split()]
        longest = max(len(sounds(m)) for m in close)
        widest = [m for m in close if len(sounds(m)) == longest]
        # Only when each shorter name is part of the longer one; "7up" vs "7 Up" stays a question.
        if len(widest) == 1 and all(set(sounds(m)) <= set(sounds(widest[0])) for m in close):
            return widest[0], []
    return None, as_dict


_NOT_NAMES = _nfc_tuple(("আমা", "তোমা", "আপনা", "তা", "তাদে", "ওনা", "উনা", "এদে", "ওদে"))


def _addressed_name(words: list[str]) -> str | None:
    """Rules-only fallback for a new customer's name: the person a sale is addressed to ("রহিমকে")."""
    for word in words:
        stem = word[:-2] if word.endswith("কে") else ""
        if len(stem) >= 3 and stem not in _NOT_NAMES and to_number(stem) is None and re.fullmatch(r"[\u0980-\u09ff]+", stem):
            return stem
    return None


_PRONOUNS = _nfc_tuple(("আমি", "আমরা", "তুমি", "সে", "উনি", "তিনি", "ami", "amra", "i", "we"))
_FROM = _nfc_tuple(("থেকে", "theke", "from"))
_STOP = {*PER, *AND, *SALE_WORDS_EXACT, *EACH_OF, *PAID, *GAVE, *DUE, *TOTAL, *FUTURE, *MONEY, *UNITS, *_PRONOUNS, *_FROM, *DAYS, *DAYS_TWO_WAY,
         *WEEKDAYS, *LAST, *(w for keys in KIND_WORDS.values() for w in keys), *(w for ws in METHODS.values() for w in ws)}


def _plain(word: str) -> bool:
    """A word that can be part of a name: not a number, unit, amount or command word."""
    return len(word) >= 2 and word not in _STOP and to_number(word) is None and bool(re.fullmatch(r"[\u0980-\u09ffa-z]+", word))


def _spoken_product(words: list[str]) -> str | None:
    """Rules-only: the words after "<qty> <unit>" name the product ("২ কেজি মিনিকেট চাল ১৫০ টাকায়")."""
    for i in range(len(words) - 1):
        if to_number(words[i]) is not None and words[i + 1] in UNITS:
            start = i + 2
            if start + 1 < len(words) and to_number(words[start]) is not None and words[start + 1] in (*MONEY, *EACH_OF):
                start += 2  # "৫ পিস ২০ টাকার ডাব শ্যাম্পু": skip the price
            name = []
            for word in words[start : start + 2]:
                if not _plain(word):
                    break
                name.append(word)
            if name:
                return " ".join(name)
    # "একটি ক্যাটফুড": a count straight before the product word.
    for i in range(len(words) - 1):
        if to_number(words[i]) is not None and _plain(words[i + 1]) and words[i + 1] not in (*MONEY, *_NOT_COUNTED):
            return words[i + 1]
    return None


def _subject_name(words: list[str], kind: str | None) -> str | None:
    """Rules-only: "করিম থেকে ... কিনলাম" (the supplier) or "বিকি ১ কেজি চাল কিনেছে" (the customer who bought)."""
    for i, word in enumerate(words):
        if word in _FROM:
            j = i - 1
            while j > 0 and words[j] in ("কাছ", "কাছে", "এর", "kach", "er"):
                j -= 1
            if j >= 0 and _plain(words[j]):
                return words[j]
    # "রহিমের কাছে ... বিক্রি": the possessive before কাছে names the party; Whisper may split
    # a name ("মুন তাহার"), so a second word is taken only when it starts the sentence.
    for i, word in enumerate(words):
        if word in ("কাছে", "kache") and i > 0 and _plain(words[i - 1]):
            last = words[i - 1]
            stem = last[:-2] if last.endswith("ের") else last[:-1] if last.endswith("র") else last
            if len(stem) < 2:
                continue
            return f"{words[0]} {stem}" if i == 2 and _plain(words[0]) else stem
    # The one who paid leads a payment too: "জামাল ৫০০ টাকা জমা দিল".
    if kind in ("sale", "customer_payment", "supplier_payment") and len(words) > 1 and _plain(words[0]) and to_number(words[1]) is not None:
        return words[0]
    # A name Whisper split in two ("মুন তাহা দুই কেজি চাল নিল").
    if (kind in ("sale", "customer_payment", "supplier_payment") and len(words) > 2 and _plain(words[0]) and _plain(words[1])
            and to_number(words[2]) is not None):
        return f"{words[0]} {words[1]}"
    return None


# Counted things that are not goods ("২ দিন পরে", "৩ বার").
_NOT_COUNTED = _nfc_tuple(("দিন", "দিনের", "বার", "মাস", "সপ্তাহ", "বছর", "ঘণ্টা", "din", "bar", "mash"))


def _items(words: list[str], products: list[tuple[str, str]]) -> list[dict]:
    """Several products in one sentence: one line each, or [] when fewer than two. A line starts at each
    "<qty> <unit>" or "<count> <product>" ("এক পিস ক্যাটফুট নিল এক কেজি চাল নিল"), and at "এবং/আর/and"."""
    def starts_line(i: int) -> bool:
        if to_number(words[i]) is None or i + 1 >= len(words):
            return False
        nxt = words[i + 1]
        return nxt in UNITS or (_plain(nxt) and nxt not in MONEY and nxt not in _NOT_COUNTED)

    segments, current, has_qty = [], [], False
    for i, word in enumerate(words):
        if word in AND or (starts_line(i) and has_qty):
            segments.append(current)
            current, has_qty = [], False
        if word not in AND:
            current.append(word)
            has_qty = has_qty or starts_line(i)
    segments.append(current)
    items = []
    for seg in segments:
        qty = next(((to_number(w), UNITS[seg[i + 1]]) for i, w in enumerate(seg[:-1])
                    if to_number(w) is not None and seg[i + 1] in UNITS), None)
        if qty is None:
            # "একটি ক্যাটফুড": a count with no unit before a product word is that many pieces.
            qty = next(((to_number(w), "piece") for i, w in enumerate(seg[:-1])
                        if to_number(w) is not None and _plain(seg[i + 1]) and seg[i + 1] not in MONEY), None)
        if qty is None:
            continue
        unit_price = total = None
        for i, value in _money_mentions(seg):
            after = seg[i + 2] if i + 2 < len(seg) else ""
            before = seg[i - 1] if i > 0 else ""
            if after in PAID or after in DUE or after == "দিন":
                continue  # "... দুইশ টাকা দিল": money handed over for the whole bill, not this line's price
            if after in PER or before in PER or after in UNITS or (seg[i + 1] in EACH_OF and before in UNITS):
                unit_price = round(value * 100)
            elif total is None:
                total = round(value * 100)
        if unit_price is None and total is not None and qty[0]:
            unit_price = round(total / qty[0])
        product, candidates = _resolve(seg, products)
        if product is None and not candidates and not _spoken_product(seg) and qty[1] == "piece":
            continue  # "২ দিন পরে" style count with no product: not a line
        items.append({"product": product, "product_candidates": candidates,
                      "spoken_product_name": None if product else _spoken_product(seg),
                      "quantity": qty[0], "unit": qty[1], "unit_price_paisa": unit_price,
                      "total_paisa": round(qty[0] * unit_price) if unit_price is not None else None})
    return items if len(items) > 1 else []


def _payment_method(joined: str, words: list[str]) -> tuple[str | None, bool]:
    """(method, split): split=True when two different methods are named (engine records one per transaction)."""
    hits = {m for m, stems in METHODS.items()
            if any(w.startswith(stem) for w in words for stem in stems if " " not in stem)
            or any(stem in joined for stem in stems if " " in stem)}
    return (hits.pop() if len(hits) == 1 else None), len(hits) > 1


def _occurred_on(words: list[str], today: date) -> tuple[date | None, bool]:
    """(date, ambiguous). Only past dates; anything pointing at the future or naming two days is ambiguous."""
    found, two_way = set(), False
    for i, word in enumerate(words):
        last = i > 0 and words[i - 1] in LAST
        for variant in name_variants(word) | {word[:-1] if word.endswith("ে") else word}:
            if variant in DAYS:
                found.add(today + timedelta(days=DAYS[variant]))
            elif variant in DAYS_TWO_WAY:
                found.add(today + timedelta(days=DAYS_TWO_WAY[variant]))
                two_way = two_way or not last
            elif variant in WEEKDAYS:
                back = (today.weekday() - WEEKDAYS[variant]) % 7
                found.add(today - timedelta(days=back or (7 if last else 0)))
    future = any(w in FUTURE_HINTS for w in words)
    if len(found) > 1 or (found and future and two_way) or (not found and "আগামীকাল" in words):
        return None, True
    return (found.pop() if found else None), False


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
        required = ["kind", "total_paisa", "paid_paisa", "product", "quantity", "unit_price_paisa"]
    missing = [f for f in required if result.get(f) is None]
    if kind == "sale" and (result.get("due_paisa") or 0) > 0 and result.get("customer") is None:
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
    elif result["total_paisa"] is not None and quantity and result["kind"] in (None, "sale", "purchase"):
        result["unit_price_paisa"] = round(result["total_paisa"] / quantity)
        # "৫ কেজি ডাল ১০০ টাকায়" may mean 100 in all or 100 a kg; the app compares with the product's price.
        result["price_from_total"] = True
    total = result["total_paisa"]
    if result["kind"] == "expense" and total is not None and result["paid_paisa"] is None and result["due_paisa"] is None:
        result["paid_paisa"] = total  # Expenses are recorded as paid in full (same rule as manual entry).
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
            if result["paid_paisa"] > total and "paid_exceeds_total" not in result["warnings"]:
                result["warnings"].append("paid_exceeds_total")
            result["due_paisa"] = total - result["paid_paisa"]


def parse(text: str, customers: list[tuple[str, str]], products: list[tuple[str, str]],
          suppliers: list[tuple[str, str]] | None = None, today: date | None = None) -> dict:
    words = merge_numbers(tokens(normalize(text)))
    result: dict = {"kind": None, "customer": None, "product": None, "quantity": None, "unit": None,
                    "unit_price_paisa": None, "total_paisa": None, "paid_paisa": None, "due_paisa": None,
                    "payment_method": None, "occurred_on": None, "customer_candidates": [],
                    "product_candidates": [], "spoken_party_name": None, "spoken_product_name": None,
                    "price_from_total": False, "items": [], "missing_fields": [], "warnings": []}
    joined = " ".join(words)
    future = any(w in FUTURE for w in words) or bool(re.search(r"(^|\s)(i|we) will(\s|$)", joined))
    result["payment_method"], split = _payment_method(joined, words)
    if split:
        result["warnings"].append("split_payment")
    occurred, ambiguous_date = _occurred_on(words, today or date.today())
    result["occurred_on"] = occurred.isoformat() if occurred else None  # JSON-safe: stored in ai_processing_records
    if ambiguous_date:
        result["warnings"].append("ambiguous_date")
    kinds = [k for k, keys in KIND_WORDS.items() if any(re.search(rf"(^|\s){re.escape(w)}", joined) for w in keys)]
    # "বাকি দিল / baki dilo": the customer paid off due. Third person only; "বাকি দিলাম" is a credit sale.
    if "customer_payment" not in kinds and any(a in DUE and b in PAID for a, b in zip(words, words[1:])):
        kinds.append("customer_payment")
    if "sale" not in kinds and any(w in SALE_WORDS_EXACT for w in words):
        kinds.append("sale")
    if not kinds and any(w in GAVE for w in words):
        kinds = ["sale"]
    # Disambiguate "জমা/পেলাম" vs "বিক্রি": if product/quantity is present, prefer sale/purchase over payment.
    if len(kinds) > 1 and "customer_payment" in kinds and ("sale" in kinds or "purchase" in kinds):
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
        # "<n> টাকা কেজি (দরে)" is a price per unit, like "<n> টাকা করে".
        each = words[i + 1] in EACH_OF and before in UNITS and i > 1 and to_number(words[i - 2]) is not None
        if after in PER or before in PER or after in UNITS or each:
            result["unit_price_paisa"] = paisa
        # Whisper often hears a closing "দিল" as "দিন"; only as the last word, so "২ দিন পরে" stays a day.
        elif after in PAID or (after == "দিন" and i + 2 == len(words) - 1):
            result["paid_paisa"] = paisa
        elif after in DUE and result["kind"] == "customer_payment":
            result["paid_paisa"] = paisa  # "৫০০ টাকা বাকি দিল": money paid against the due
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

    if result["total_paisa"] is None and result["unit_price_paisa"] is None and result["paid_paisa"] is not None and result["due_paisa"] is None:
        if not any(w in DUE for w in words):
            result["total_paisa"] = result["paid_paisa"]
            # Only the money handed over was said: the app prices the goods from stock, then gives change or records due.
            result["total_from_paid"] = True
    # "বাকি দিলাম / বাকিতে কিনলাম" with no payment mentioned: nothing was paid, the whole amount is due.
    if (result["kind"] in ("sale", "purchase") and result["paid_paisa"] is None and result["due_paisa"] is None
            and any(w in DUE or w.startswith(DUE[0]) for w in words)):
        result["paid_paisa"] = 0
    _finalize_amounts(result)

    parties = suppliers if result["kind"] in ("purchase", "supplier_payment") and suppliers else customers
    result["customer"], result["customer_candidates"] = _resolve(words, parties)
    if result["customer"] is None and not result["customer_candidates"] and suppliers and result["kind"] is None:
        result["customer"], result["customer_candidates"] = _resolve(words, suppliers)
    result["product"], result["product_candidates"] = _resolve(words, products)
    if result["kind"] in ("sale", "purchase", None) and (items := _items(words, products)):
        # One bill with several lines: the totals come from the lines; the first line fills the single fields.
        first = items[0]
        result["items"] = items
        result["product"], result["product_candidates"] = first["product"], first["product_candidates"]
        result["quantity"], result["unit"] = first["quantity"], first["unit"]
        result["unit_price_paisa"], result["price_from_total"] = first["unit_price_paisa"], False
        totals = [item["total_paisa"] for item in items]
        result["total_paisa"] = sum(totals) if None not in totals else None
        result["warnings"] = [w for w in result["warnings"] if w not in ("unassigned_amounts", "total_mismatch")]
        if result["total_paisa"] is not None and result["paid_paisa"] is not None:
            result["due_paisa"] = result["total_paisa"] - result["paid_paisa"]

    result["missing_fields"] = _required_fields(result)

    # Only invoke Ollama when core fields (kind/amounts/qty) are missing, or when DB has candidates to match.
    need_llm_core = any(
        f in result["missing_fields"]
        for f in ("kind", "total_paisa", "paid_paisa", "quantity", "unit_price_paisa")
    )
    need_llm_party = ("customer" in result["missing_fields"] and bool(parties))
    need_llm_prod = ("product" in result["missing_fields"] and bool(products))
    need_llm_party = need_llm_party and not result["customer_candidates"]
    need_llm_prod = need_llm_prod and not result["product_candidates"]
    if not future and (need_llm_core or need_llm_party or need_llm_prod or result["warnings"]):
        party_names = [name for _, name in (parties or [])[:40]]
        product_names = [name for _, name in products[:40]]
        prompt = f"Text: {text}\nKnown parties: {party_names}\nKnown products: {product_names}"
        llm = chat_json(_VOICE_SYSTEM_PROMPT, prompt)
        if llm:
            valid_kinds = ("sale", "purchase", "expense", "customer_payment", "supplier_payment", "stock_adjust")
            if result["kind"] is None and llm.get("kind") in valid_kinds:
                result["kind"] = llm["kind"]
                result["warnings"] = [w for w in result["warnings"] if w != "ambiguous_kind"]
            # The LLM may only re-read the text: a number it returns is used only if that number was said.
            spoken = {Decimal(w).normalize() for w in words if re.fullmatch(r"\d+(?:\.\d+)?", w)}

            def said(value) -> bool:
                if not isinstance(value, (int, float)) or isinstance(value, bool):
                    return False
                if Decimal(str(value)).normalize() in spoken:
                    return True
                result["warnings"].append("ai_value_not_in_text")
                return False

            if result["quantity"] is None and said(llm.get("quantity")) and llm["quantity"] > 0:
                result["quantity"] = float(llm["quantity"])
            if result["unit"] is None and isinstance(llm.get("unit"), str) and llm["unit"].strip():
                result["unit"] = UNITS.get(llm["unit"].strip().lower(), llm["unit"].strip().lower())
            for src_key, dst_key in (("unit_price_taka", "unit_price_paisa"), ("total_taka", "total_paisa"),
                                     ("paid_taka", "paid_paisa"), ("due_taka", "due_paisa")):
                if result[dst_key] is None and llm.get(src_key) is not None and said(llm[src_key]) and llm[src_key] >= 0:
                    result[dst_key] = int((Decimal(str(llm[src_key])) * 100).quantize(Decimal(1)))
            # The LLM only proposes a name; the record is resolved here, with the same ambiguity rule.
            # Like numbers, a name is used only if it was said: the LLM otherwise picks any name from the list.
            def named(value) -> bool:
                if not isinstance(value, str) or not value.strip():
                    return False
                if match_candidates(words, [("", value)], 0.75):
                    return True
                result["warnings"].append("ai_value_not_in_text")
                return False

            if (result["customer"] is None and not result["customer_candidates"] and named(llm.get("party_name"))):
                result["spoken_party_name"] = llm["party_name"].strip()
                target_parties = suppliers if result["kind"] in ("purchase", "supplier_payment") and suppliers else customers
                result["customer"], result["customer_candidates"] = _resolve(
                    tokens(normalize(llm["party_name"])), target_parties, threshold=0.75)
            if result["product"] is None and not result["product_candidates"] and named(llm.get("product_name")):
                result["spoken_product_name"] = llm["product_name"].strip()
                result["product"], result["product_candidates"] = _resolve(
                    tokens(normalize(llm["product_name"])), products, threshold=0.75)
            if result["total_paisa"] is None and result["unit_price_paisa"] is None and result["paid_paisa"] is not None and result["due_paisa"] is None:
                if not any(w in DUE for w in words):
                    result["total_paisa"] = result["paid_paisa"]
                    result["total_from_paid"] = True
            _finalize_amounts(result)
            result["missing_fields"] = _required_fields(result)

    # A name was said but no record has it: offered so the merchant can add that customer (never auto-created).
    if result["customer"] is None and not result["customer_candidates"]:
        # The name as said comes first; the LLM's version may be respelled ("করিম" -> "Kirim").
        result["spoken_party_name"] = ((_addressed_name(words) if result["kind"] != "purchase" else None)
                                       or _subject_name(words, result["kind"])
                                       or result["spoken_party_name"])
    else:
        result["spoken_party_name"] = None
    # Same for a product: the app adds it on confirmation when nothing in stock fits. Kept beside weak
    # candidates too, so "মিনিকেট চাল" is not forced into the shop's only rice.
    if result["items"]:
        result["spoken_product_name"] = result["items"][0]["spoken_product_name"]
    elif result["product"] is None:
        result["spoken_product_name"] = result["spoken_product_name"] or _spoken_product(words)
    else:
        result["spoken_product_name"] = None
    if future:
        result["kind"] = None  # a promise is not a transaction; the merchant must say what actually happened
        result["warnings"].append("future_intent")
        result["missing_fields"] = _required_fields(result)
    result["warnings"] = list(dict.fromkeys(result["warnings"]))
    if result["customer_candidates"]:
        result["warnings"].append("ambiguous_customer")
    if result["product_candidates"]:
        result["warnings"].append("ambiguous_product")
    if any(w for w in words if len(w) > 2) and result["product"] is None and result["kind"] in ("sale", "purchase", "stock_adjust"):
        result["warnings"].append("product_not_matched")
    required_count = max(len(_required_fields({"kind": result["kind"]})), 1)
    # Share of required fields that were found; low values must be clarified before confirmation.
    result["confidence"] = round(max(0.0, 1 - len(result["missing_fields"]) / required_count), 3)
    return result
