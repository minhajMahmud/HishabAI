"""What kind of paper is this? Deterministic keyword evidence, never a guess: when the words point two ways or
nowhere, the answer is UNKNOWN and the merchant picks the purpose. Only a purchase invoice may become a purchase."""
import re
import unicodedata
from difflib import SequenceMatcher

# Ordered by specificity: "delivery challan" must win over the generic "challan/চালান" (which in Bangladesh
# usually means an invoice), "money receipt" over "receipt", "purchase order" over "purchase".
RULES: list[tuple[str, tuple[str, ...]]] = [
    ("QUOTATION", (r"quotation", r"\bquote\b", r"estimate", r"proforma", r"কোটেশন", r"প্রাক্কলন", r"দরপত্র")),
    ("PURCHASE_ORDER", (r"purchase\s*order", r"\bp\.?\s?o\.?\s*(no|#)", r"ক্রয়\s*আদেশ", r"অর্ডার\s*ফর্ম")),
    ("SALES_ORDER", (r"sales\s*order", r"বিক্রয়\s*আদেশ")),
    ("DELIVERY_CHALLAN", (r"delivery\s*(challan|note|chalan)", r"ডেলিভারি\s*চালান", r"গেট\s*পাস")),
    ("CREDIT_NOTE", (r"credit\s*note", r"ক্রেডিট\s*নোট")),
    ("DEBIT_NOTE", (r"debit\s*note", r"ডেবিট\s*নোট")),
    ("RETURN_DOCUMENT", (r"return\s*(memo|slip|invoice)", r"sales\s*return", r"purchase\s*return", r"ফেরত\s*(মেমো|রশিদ)")),
    ("BANK_STATEMENT", (r"bank\s*statement", r"statement\s*of\s*account", r"account\s*statement", r"opening\s*balance",
                        r"closing\s*balance", r"ব্যাংক\s*বিবরণী", r"হিসাব\s*বিবরণী")),
    ("MOBILE_FINANCIAL_STATEMENT", (r"trx\s*id", r"transaction\s*id", r"bkash", r"nagad", r"rocket", r"বিকাশ",
                                    r"ট্রানজেকশন\s*আইডি")),
    ("PAYMENT_RECEIPT", (r"money\s*receipt", r"payment\s*receipt", r"received\s*with\s*thanks", r"মানি\s*রিসিপ্ট",
                         r"প্রাপ্তি\s*স্বীকার", r"টাকা\s*বুঝিয়া\s*পাইলাম")),
    ("EXPENSE_RECEIPT", (r"electricity\s*bill", r"gas\s*bill", r"water\s*bill", r"desco", r"dpdc", r"titas",
                         r"বিদ্যুৎ\s*বিল", r"গ্যাস\s*বিল", r"পানির\s*বিল", r"ভাড়ার\s*রশিদ")),
    ("INVOICE", (r"invoice", r"\bbill\b", r"cash\s*memo", r"\bmemo\b", r"চালান", r"মেমো", r"ক্যাশ\s*মেমো", r"বিল\s*নং",
                 r"ইনভয়েস", r"রশিদ")),
]
# Paper that can be confirmed as a purchase through the invoice flow.
POSTABLE_AS_PURCHASE = {"PURCHASE_INVOICE"}
# The shop's own memo to a customer, confirmed as a sale.
POSTABLE_AS_SALE = {"SALES_INVOICE"}
# A memo's column headings and totals: weaker than a title word, but on a handwritten memo the printed title is
# often unreadable while these survive. They only ever decide between "memo" and nothing.
_MEMO_LAYOUT = re.compile(r"\b(?:grand\s*total|sub\s*total|total|qty|quantity|rate|amount|particulars)\b|"
                          r"সর্বমোট|মোট|পরিমাণ|দর|বিবরণ|ক্রমিক|একক\s*মূল্য", re.IGNORECASE)
_BUYER = re.compile(r"(?:ক্রেতার?\s*(?:নাম)?|customer(?:\s*name)?|buyer|sold\s*to|bill\s*to|জনাব)\s*[:.-]\s*(.+)",
                    re.IGNORECASE)
ALL_TYPES = [name for name, _ in RULES if name != "INVOICE"] + ["PURCHASE_INVOICE", "SALES_INVOICE", "UNKNOWN"]
_COMPILED = [(name, [re.compile(unicodedata.normalize("NFC", p), re.IGNORECASE) for p in patterns])
             for name, patterns in RULES]


def _names_match(name: str, text: str) -> bool:
    """Shop name found in text, allowing OCR slips ("RAHIM GENERAL STOR"): every word of the name must be in
    the text, each at least 80 % alike, so a different shop that shares one word does not match."""
    # Split on spaces and punctuation, not \w: Bangla vowel signs are not "word" characters to re.
    words, seen = name.split(), re.findall(r"[^\s,.:;|/()\[\]-]+", text)
    return bool(words) and all(any(SequenceMatcher(None, w, t).ratio() >= 0.8 for t in seen) for w in words)


def classify(lines: list[str], shop_name: str = "", item_rows: int = 0) -> dict:
    """{"type", "confidence", "candidates", "evidence"}. confidence = share of matched evidence for the winner;
    a tie between different kinds of paper is UNKNOWN with both as candidates. [item_rows] = item lines the
    extractor found: with no title word, rows plus a memo's column words still make it a memo."""
    text = unicodedata.normalize("NFC", "\n".join(lines))
    hits: dict[str, list[str]] = {}
    for name, patterns in _COMPILED:
        for pattern in patterns:
            if found := pattern.search(text):
                hits.setdefault(name, []).append(found.group(0))
    if not hits and (layout := _MEMO_LAYOUT.findall(text)) and (item_rows or len(set(layout)) >= 2):
        hits["INVOICE"] = sorted(set(layout))[:4]
    # Money-wallet words also appear on ordinary invoices ("Pay by bKash"): only a TrxID makes it a wallet slip.
    if "MOBILE_FINANCIAL_STATEMENT" in hits and not re.search(r"trx\s*id|transaction\s*id|ট্রানজেকশন", text, re.I):
        hits.pop("MOBILE_FINANCIAL_STATEMENT")
    # A memo with its own number that was paid by wallet ("Invoice No 12 ... bKash TrxID ...") is still a memo.
    if "MOBILE_FINANCIAL_STATEMENT" in hits and re.search(
            r"(?:invoice|memo|bill|চালান|মেমো|বিল)\s*(?:no|নং|number|#)", text, re.I):
        hits.pop("MOBILE_FINANCIAL_STATEMENT")
    # An invoice word next to a more specific kind ("Quotation / Bill No") is the specific kind.
    specific = [name for name in hits if name != "INVOICE"]
    if not hits:
        return {"type": "UNKNOWN", "confidence": 0.0, "candidates": [], "evidence": []}
    if len(specific) > 1:
        return {"type": "UNKNOWN", "confidence": 0.0, "candidates": sorted(specific),
                "evidence": sorted({e for name in specific for e in hits[name]})}
    if specific:
        kind = specific[0]
    else:
        # The shop's own name in the header means it issued this paper: its sales invoice, not a purchase.
        # Its name on the buyer line means it bought. A buyer who is neither is two-way: the merchant decides.
        name = unicodedata.normalize("NFC", shop_name.strip()).casefold()
        header = unicodedata.normalize("NFC", " ".join(lines[:4])).casefold()
        buyer = next((m.group(1) for line in lines if (m := _BUYER.search(unicodedata.normalize("NFC", line)))), None)
        if name and buyer is not None and _names_match(name, buyer.casefold()):
            kind = "PURCHASE_INVOICE"
        elif name and _names_match(name, header):
            kind = "SALES_INVOICE"
        elif buyer is not None:
            return {"type": "UNKNOWN", "confidence": 0.0, "candidates": ["PURCHASE_INVOICE", "SALES_INVOICE"],
                    "evidence": hits.get("INVOICE", [])}
        else:
            kind = "PURCHASE_INVOICE"
    evidence = hits.get(kind if kind in hits else "INVOICE", [])
    return {"type": kind, "confidence": round(min(1.0, 0.6 + 0.2 * len(evidence)), 2), "candidates": [kind],
            "evidence": evidence}
