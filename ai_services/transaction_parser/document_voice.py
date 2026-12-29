"""Voice about a document ("এটা রহিম ট্রেডার্সের বিল। আজকে দুই হাজার টাকা দিয়েছি, বাকি পরে দেব"): read what the
merchant says about payment, supplier and day, and compare it with what the document says. Deterministic. Nothing
is overwritten: every disagreement is returned as a conflict for the merchant to settle."""
import re
from datetime import date

from ai_services.shared.text import merge_numbers, normalize, tokens
from ai_services.transaction_parser.parser import (FUTURE, METHODS, MONEY, _nfc_tuple, _occurred_on,
                                                   _payment_method, _resolve)

METHOD_WORDS = tuple(stem for stems in METHODS.values() for stem in stems if " " not in stem)

# Completed payment by the speaker ("দিয়েছি", "পরিশোধ", "paid"); matched as word prefixes.
PAID_VERBS = _nfc_tuple(("দিয়েছি", "দিয়েছি", "দিলাম", "দিছি", "দিসি", "দিয়েছিলাম", "দিয়েছিলাম", "পরিশোধ", "শোধ",
                        "জমা", "অগ্রিম", "paid", "dilam", "diyechi", "dichi", "disi", "pay", "porishodh", "advance"))
TOTAL_WORDS = _nfc_tuple(("মোট", "বিল", "বিলের", "চালান", "চালানের", "দাম", "total", "bill", "invoice", "mot"))
WORTH = _nfc_tuple(("টাকার", "takar"))  # "১২০০০ টাকার মাল/বিল" names the value of the goods, not a payment
JOIN = _nfc_tuple(("আর", "ও", "and", "ar", "+"))
FULL = _nfc_tuple(("পুরো", "সব", "সম্পূর্ণ", "full", "purota", "sob", "pura"))
NOTHING_PAID = (r"দেই\s*নি", r"দিই\s*নি", r"দেই\s*নাই", r"দিনি", r"কিছু(ই)?\s*দে", r"সব\s*বাকি", r"পুরো(টাই)?\s*বাকি",
                r"kichu\s*dei\s*ni", r"sob\s*baki", r"not\s*paid", r"nothing\s*paid", r"unpaid")
PURCHASE_DONE = _nfc_tuple(("কিনলাম", "কিনেছি", "কিনছি", "আনলাম", "এনেছি", "নিলাম", "kinlam", "kinechi", "bought",
                            "purchased"))
NOT_A_PURCHASE = {"QUOTATION", "PURCHASE_ORDER", "SALES_ORDER", "DELIVERY_CHALLAN", "BANK_STATEMENT"}


def _number(word: str) -> int | None:
    return int(round(float(word) * 100)) if re.fullmatch(r"\d+(?:\.\d+)?", word) else None


def _starts(word: str, stems: tuple[str, ...]) -> bool:
    return any(word.startswith(stem) for stem in stems)


def link(text: str, document: dict, suppliers: list[tuple[str, str]], today: date) -> dict:
    """document: the invoice extraction (total_paisa, paid_paisa, supplier_name, document_type)."""
    words = merge_numbers(tokens(normalize(text)))
    joined = " ".join(words)
    total = document.get("total_paisa")
    conflicts, warnings = [], []

    # Classify each amount by the words up to the next amount: a payment, a promise, or the bill's value.
    spots = [i for i, w in enumerate(words) if _number(w) is not None
             and (i + 1 < len(words)
                  and (words[i + 1] in MONEY or _starts(words[i + 1], PAID_VERBS + FUTURE + METHOD_WORDS)))]
    kinds: dict[int, str] = {}
    for n, i in reversed(list(enumerate(spots))):
        end = spots[n + 1] if n + 1 < len(spots) else len(words)
        after, before = words[i + 1:end], words[i - 1] if i else ""
        # The verb nearest the amount decides: "২০০০ টাকা দিয়েছি, বাকি পরে দেব" paid 2000 and promised the rest.
        verb = next((w for w in after if w in FUTURE or _starts(w, PAID_VERBS)), None)
        if any(w in WORTH for w in after[:2]):
            kinds[i] = "total"
        elif verb is not None:
            kinds[i] = "promise" if verb in FUTURE else "paid"
        elif before in TOTAL_WORDS:
            kinds[i] = "total"
        elif n + 1 < len(spots) and any(w in JOIN for w in after):
            kinds[i] = kinds[spots[n + 1]]  # "১০০০ নগদ আর ২০০০ বিকাশে দিয়েছি": both were paid
        else:
            kinds[i] = "other"
    amounts = {kind: [_number(words[i]) for i in spots if kinds[i] == kind] for kind in ("total", "paid", "promise")}

    paid = None
    if any(re.search(p, joined) for p in NOTHING_PAID):
        paid = 0
    elif amounts["paid"]:
        paid = sum(amounts["paid"])
    elif any(w in FULL for w in words) and any(_starts(w, PAID_VERBS) for w in words):
        paid = total  # "পুরো টাকা দিয়েছি": the whole bill, whatever the document says it is
        if total is None:
            warnings.append("full_payment_but_total_unknown")
    if amounts["promise"]:
        warnings.append("payment_promised_not_paid")

    for said_total in amounts["total"]:
        if total is not None and said_total != total:
            conflicts.append({"field": "total_paisa", "document": total, "voice": said_total})
    voice_total = amounts["total"][0] if amounts["total"] else None
    if total is None and voice_total is not None:
        warnings.append("total_from_voice_only")
    if document.get("paid_paisa") is not None and paid is not None and paid != document["paid_paisa"]:
        conflicts.append({"field": "paid_paisa", "document": document["paid_paisa"], "voice": paid})
    reference = total if total is not None else voice_total
    if paid is not None and reference is not None and paid > reference:
        conflicts.append({"field": "paid_exceeds_total", "document": reference, "voice": paid})
    total_disputed = any(c["field"] == "total_paisa" for c in conflicts)
    due = (reference - paid if paid is not None and reference is not None and paid <= reference
           and not total_disputed else None)  # no due until the merchant says which total is right

    said_supplier, candidates = _resolve(words, suppliers)
    printed, _ = _resolve(tokens(normalize(document.get("supplier_name") or "")), suppliers)
    if said_supplier and printed and said_supplier["id"] != printed["id"]:
        conflicts.append({"field": "supplier", "document": printed["name"], "voice": said_supplier["name"]})
    if candidates:
        warnings.append("ambiguous_supplier")

    if document.get("document_type") in NOT_A_PURCHASE and any(w in PURCHASE_DONE for w in words):
        conflicts.append({"field": "document_type", "document": document["document_type"], "voice": "PURCHASE"})

    method, split = _payment_method(joined, words)
    if split:
        warnings.append("split_payment")
    payment_day, unclear_day = _occurred_on(words, today)
    if unclear_day:
        warnings.append("ambiguous_date")
    return {"transcript": text, "paid_paisa": paid, "due_paisa": due, "voice_total_paisa": voice_total,
            "payment_method": method, "payment_date": payment_day.isoformat() if payment_day else None,
            "supplier": said_supplier, "supplier_candidates": candidates, "conflicts": conflicts,
            "warnings": sorted(set(warnings))}

