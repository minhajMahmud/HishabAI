"""Invoice OCR with the local Tesseract binary (ben+eng) and rule-based field extraction.
The output is unverified: the merchant reviews and corrects it before any purchase is recorded."""
import csv
import io
import os
import re
import shutil
import subprocess
from decimal import ROUND_HALF_UP, Decimal

from ai_services.shared.ollama import chat_json
from ai_services.shared.text import BN_DIGITS


class OcrUnavailable(RuntimeError):
    pass


# Tesseract language packs to read with. Arabic/Hindi/Chinese need their packs installed first
# (apt: tesseract-ocr-ara / -hin / -chi-sim), then e.g. OCR_LANGUAGES=ben+eng+ara+hin+chi_sim (slower).
LANGUAGES = os.environ.get("OCR_LANGUAGES", "ben+eng")


def read_layout(path: str, cmd: str = "tesseract", timeout: int = 120) -> tuple[list[str], float, list[dict]]:
    """(lines, mean confidence, boxes). boxes[i] = {"box": [left, top, width, height], "confidence"} of lines[i],
    in pixels of the image Tesseract read; both come straight from Tesseract's TSV output."""
    resolved = cmd if os.path.isfile(cmd) else shutil.which(cmd)
    if resolved is None:
        raise OcrUnavailable(f"{cmd} not found")
    try:
        done = subprocess.run([resolved, path, "stdout", "-l", LANGUAGES, "--psm", "6", "tsv"], capture_output=True,
                              timeout=timeout, check=True)
    except (subprocess.SubprocessError, OSError) as exc:
        raise OcrUnavailable(str(exc)) from exc
    words: dict[tuple, list[dict]] = {}
    for row in csv.DictReader(io.StringIO(done.stdout.decode("utf-8", "replace")), delimiter="\t",
                              quoting=csv.QUOTE_NONE):
        word = (row.get("text") or "").strip()
        if not word:
            continue
        try:
            conf = float(row["conf"])
            box = [int(row["left"]), int(row["top"]), int(row["width"]), int(row["height"])]
        except (TypeError, ValueError, KeyError):
            conf, box = -1.0, None
        words.setdefault((row["block_num"], row["par_num"], row["line_num"]), []).append(
            {"text": word, "conf": conf, "box": box})
    lines, boxes, confidences = [], [], []
    for line in words.values():
        lines.append(" ".join(w["text"] for w in line))
        known = [w["box"] for w in line if w["box"]]
        scores = [w["conf"] for w in line if w["conf"] >= 0]
        confidences += scores
        left, top = (min(b[0] for b in known), min(b[1] for b in known)) if known else (0, 0)
        boxes.append({"box": [left, top, max(b[0] + b[2] for b in known) - left, max(b[1] + b[3] for b in known) - top]
                      if known else None,
                      "confidence": round(sum(scores) / len(scores) / 100, 3) if scores else None})
    mean = sum(confidences) / max(len(confidences), 1) / 100
    return lines, round(mean, 3), boxes


def read_lines(path: str, cmd: str = "tesseract", timeout: int = 120) -> tuple[list[str], float]:
    lines, confidence, _ = read_layout(path, cmd, timeout)
    return lines, confidence


_NUMBER = r"\d+(?:\.\d+)?"
# The value must contain a digit: "Bill To: Karim" is not invoice number "To".
_INVOICE_NO = re.compile(r"(?:invoice|inv|bill|memo|চালান|মেমো|ক্যাশ\s*মেমো)\s*(?:no|নং|number|#)?\s*[:.#-]?\s*"
                         r"([A-Za-z0-9/-]*\d[A-Za-z0-9/-]*)", re.IGNORECASE)
_DATE = re.compile(r"\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})\b|\b(\d{4})-(\d{2})-(\d{2})\b")
_AMOUNT = r"\s*[:=]?\s*(?:৳|tk\.?|bdt|টাকা)?\s*(" + _NUMBER + ")"
# Most specific first: a grand total beats a plain total, and a subtotal is never the payable amount.
_TOTALS = (
    ("subtotal", re.compile(r"(?:sub\s*-?\s*total|উপমোট|সাব\s*-?\s*টোটাল)" + _AMOUNT, re.IGNORECASE)),
    ("grand", re.compile(r"(?:grand\s*total|net\s*(?:total|payable|amount)|total\s*payable|সর্বমোট|মোট\s*প্রদেয়)"
                         + _AMOUNT, re.IGNORECASE)),
    ("total", re.compile(r"(?:total|মোট)" + _AMOUNT, re.IGNORECASE)),
)
# "জমা (নগদ) 1500": a short note in brackets may sit between the label and the amount.
_PAID = re.compile(r"(?:paid|received|advance|জমা|পরিশোধিত|নগদ\s*প্রদান)(?:\s*\([^)\d]{1,15}\))?" + _AMOUNT,
                   re.IGNORECASE)
_DUE = re.compile(r"(?:due|balance\s*due|বাকি|বকেয়া)" + _AMOUNT, re.IGNORECASE)
# An older balance carried onto this memo: never this memo's due or total.
_PREVIOUS = re.compile(r"(?:previous|prev\.?|old|last|opening|পূর্বের|আগের|সাবেক)\s*(?:due|balance|বাকি|বকেয়া|জের)"
                       + _AMOUNT, re.IGNORECASE)
# Adjustments between the item sum and the grand total. A trailing % is a rate, not an amount.
_ADJUSTMENTS = (
    ("discount_paisa", re.compile(r"(?:discount|\bless\b|rebate|ছাড়|কমিশন|ডিসকাউন্ট)" + _AMOUNT + r"(?![\d.]|\s*%)", re.IGNORECASE)),
    ("tax_paisa", re.compile(r"(?:\bvat\b|\btax\b|\bgst\b|ভ্যাট|ট্যাক্স)" + _AMOUNT + r"(?![\d.]|\s*%)", re.IGNORECASE)),
    ("charges_paisa", re.compile(r"(?:delivery|shipping|transport|carrying|labou?r|service\s*charge|ভাড়া|ডেলিভারি|"
                                 r"পরিবহন|লেবার|কুলি)" + _AMOUNT + r"(?![\d.]|\s*%)", re.IGNORECASE)),
)
_RATE = re.compile(r"(?:discount|\bvat\b|\btax\b|\bgst\b|ছাড়|ভ্যাট|ট্যাক্স)\D{0,12}\d+(?:\.\d+)?\s*%", re.IGNORECASE)
_METHODS = (("MOBILE_BANKING", re.compile(r"bkash|বিকাশ|nagad|rocket|রকেট|upay", re.IGNORECASE)),
            ("BANK", re.compile(r"\bbank\b|ব্যাংক|cheque|check\s*no|চেক|transfer", re.IGNORECASE)),
            ("CARD", re.compile(r"\bcard\b|visa|master\s*card|কার্ড", re.IGNORECASE)),
            # "Cash Memo" is the paper's name, not how it was paid.
            ("CASH", re.compile(r"\bcash\b(?!\s*memo)|নগদ", re.IGNORECASE)))
_REFERENCE = re.compile(r"(?:trx\s*id|txn\s*id|transaction\s*id|ref(?:erence)?\s*(?:no)?|cheque\s*no|চেক\s*নং)"
                        r"\s*[:.#-]?\s*([A-Za-z0-9-]*\d[A-Za-z0-9-]*)", re.IGNORECASE)
_TIME = re.compile(r"\b([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?\s*(am|pm)?\b", re.IGNORECASE)
_NOTE = re.compile(r"(?:note|remarks?|মন্তব্য|বিঃ\s*দ্রঃ)\s*[:.-]\s*(.+)", re.IGNORECASE)
# Amounts in another currency are never booked as taka.
_CURRENCY = (("USD", re.compile(r"\$|\busd\b", re.IGNORECASE)), ("INR", re.compile(r"₹|\binr\b|\brs\.?\s*\d", re.IGNORECASE)),
             ("EUR", re.compile(r"€|\beur\b", re.IGNORECASE)), ("CNY", re.compile(r"¥|\brmb\b|\bcny\b|元", re.IGNORECASE)),
             ("AED", re.compile(r"\baed\b|\bsar\b|د\.إ|ر\.س", re.IGNORECASE)))
# Quantity and price need a separator ("10 70", "10 kg 70", "10x70"): "Paid 200" is not qty 20 at price 0.
_ITEM = re.compile(r"^(?:\d+[.)]\s*)?(?P<name>(?=\S*[^\W\d_])(?:[^\d\s]{2,}|\S*[^\W\d_]\S*)(?:\s+\S+)*?)\s+(?P<qty>" + _NUMBER + r")"
                   r"(?:\s*(?P<unit>[^\d\s.]{1,8}\.?)\s+|\s*[x×]\s*|\s+)(?P<price>" + _NUMBER + r")(?:(?:\s*=\s*|\s+)(?P<total>"
                   + _NUMBER + r"))?\s*$",
                   re.IGNORECASE)
# Short English words only as whole words: "Tin", "Black Note Book" and "Celluloid" are products (real memos).
_SKIP = re.compile(r"total|মোট|subtotal|discount|ছাড়|invoice|চালান|তারিখ|পরিমাণ|paid|balance|"
                   r"change|received|advance|phone|mobile|e-?mail|address|জমা|বাকি|বকেয়া|"
                   r"পরিশোধ|ফোন|মোবাইল|ঠিকানা|(?<![a-z])(?:vat|tax|date|qty|due|tel|cell|fax)(?![a-z])|"
                   r"(?<![a-z])(?:bin|tin|reg)\s*(?:no\.?)?\s*[:#-]",
                   re.IGNORECASE)
_MOBILE = re.compile(r"(?:\+?88)?01\d{3}[\s-]?\d{6}")  # Bangladeshi mobile number, never an item row
# The buyer on a memo the shop wrote for its customer. Never the header: that is whoever issued the paper.
_BUYER = re.compile(r"(?:ক্রেতার?\s*(?:নাম)?|customer(?:\s*name)?|buyer|sold\s*to|bill\s*to|জনাব|^\s*(?:name|নাম))"
                    r"\s*[:.-]\s*(?P<name>.+)", re.IGNORECASE)
# Where a buyer name ends when OCR joins it with the next column ("ক্রেতা: করিম   সময়: 11:30").
# No \b: after a Bangla nukta (য়) there is no word boundary in Python's re.
_BUYER_END = re.compile(r"\s+(?:সম(?:\u09df|\u09af\u09bc)|তারিখ|date|time|মোবাইল|mobile|phone|ফোন|cell|ঠিকানা|"
                        r"address|মেমো|memo|invoice|bill\s*no)(?=\s*[:.-]|\s|$).*$|\s*(?:\+?88)?01\d{3}[\s-]?\d{6}.*$", re.IGNORECASE)
_PHONE_ONLY = re.compile(r"^\s*(?:mobile|phone|cell|মোবাইল|ফোন)?\s*[:.-]?\s*((?:\+?88)?01\d{3}[\s-]?\d{6})\s*$",
                         re.IGNORECASE)


def _paisa(text: str) -> int:
    return int((Decimal(text) * 100).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def _date(text: str) -> str | None:
    match = _DATE.search(text)
    if not match:
        return None
    if match.group(4):
        year, month, day = int(match.group(4)), int(match.group(5)), int(match.group(6))
    else:
        day, month, year = int(match.group(1)), int(match.group(2)), int(match.group(3))
        year += 2000 if year < 100 else 0
    if not (1 <= month <= 12 and 1 <= day <= 31):
        return None
    return f"{year:04d}-{month:02d}-{day:02d}"


def normalize_lines(lines: list[str]) -> list[str]:
    return [line.translate(BN_DIGITS).replace(",", "").strip() for line in lines]


_ALTERNATIVES = re.compile(r"\[([^\[\]|]+(?:\|[^\[\]|]+)+)\]")  # "[1500|15000]": a reader could not decide
_STRUCK = re.compile(r"~~[^~]*~~")  # crossed-out on paper (the vision reader marks it so): never a value
_NOT_UNITS = {"x", "×", "@", "=", "/-", "-", ":"}


def extract_fields(lines: list[str]) -> dict:
    """Deterministic fields from OCR lines. Missing values stay None (never 0); arithmetic that does not add up
    is reported in warnings for the merchant, never silently corrected. "sources" maps each field (and each item)
    to the index of the line it was read from, so the UI can show the evidence."""
    struck = any(_STRUCK.search(line) for line in lines)
    normalized = normalize_lines([_STRUCK.sub(" ", line) for line in lines])
    uncertain = [{"line": i, "options": m.group(1).split("|")}
                 for i, line in enumerate(normalized) for m in _ALTERNATIVES.finditer(line)]
    normalized = [_ALTERNATIVES.sub("?", line) for line in normalized]  # an undecided value is not a value
    sources: dict = {}

    def first(pattern, name):
        for i, line in enumerate(normalized):
            if found := pattern.search(line):
                sources[name] = i
                return found
        return None

    supplier = ""
    for i, line in enumerate(normalized):
        if re.search(r"[A-Za-zঀ-৿]{3,}", line) and not _SKIP.search(line) and not _MOBILE.search(line):
            supplier, sources["supplier_name"] = line, i
            break
    customer_name = customer_phone = ""
    for i, line in enumerate(normalized):
        if found := _BUYER.search(line):
            customer_name = _BUYER_END.sub("", found.group("name")).strip(" :,-")
            sources["customer_name"] = i
            # The buyer's phone sits on the buyer line or alone on the next one; a header phone is the issuer's.
            phone = _MOBILE.search(line[found.start():])
            if phone is None and i + 1 < len(normalized) and (alone := _PHONE_ONLY.match(normalized[i + 1])):
                phone = alone
                sources["customer_phone"] = i + 1
            elif phone is not None:
                sources["customer_phone"] = i
            if phone is not None:
                customer_phone = re.sub(r"[\s-]", "", (phone.group(1) if phone.re is _PHONE_ONLY else phone.group(0)))
                customer_phone = customer_phone[-11:]  # 01XXXXXXXXX without +88
            break
    invoice_no = first(_INVOICE_NO, "invoice_number")
    invoice_date = None
    for i, line in enumerate(normalized):
        if invoice_date := _date(line):
            sources["invoice_date"] = i
            break
    totals: dict[str, int] = {}
    paid = due = previous = None
    adjustments: dict[str, int] = {}
    for i, line in enumerate(normalized):
        if found := _PREVIOUS.search(line):
            previous, sources["previous_due_paisa"] = _paisa(found.group(1)), i
            continue
        for name, pattern in _ADJUSTMENTS:
            if found := pattern.search(line):
                adjustments[name], sources[name] = _paisa(found.group(1)), i
        for name, pattern in _TOTALS:
            found = pattern.search(line)
            if found:
                totals[name] = _paisa(found.group(1))  # the last line of each kind wins (footer)
                sources[f"{name}_line"] = i
                break
        if (found := _PAID.search(line)) and not _TOTALS[2][1].search(line):
            paid, sources["paid_paisa"] = _paisa(found.group(1)), i
        if found := _DUE.search(line):
            due, sources["due_paisa"] = _paisa(found.group(1)), i
    total = totals.get("grand", totals.get("total"))
    if total is not None:
        sources["total_paisa"] = sources["grand_line" if "grand" in totals else "total_line"]
    if "subtotal" in totals:
        sources["subtotal_paisa"] = sources["subtotal_line"]
    for key in ("grand_line", "total_line", "subtotal_line"):
        sources.pop(key, None)
    items, warnings, item_sources = [], [], []
    skip_more = re.compile(r"previous|prev|পূর্বের|আগের|delivery|shipping|transport|charge|ভাড়া|ডেলিভারি|"
                           r"cheque|চেক|bkash|বিকাশ|nagad|remark|মন্তব্য|"
                           r"(?<![a-z])(?:trx|txn)(?![a-z])|(?<![a-z])(?:ref|note)\s*(?:no\.?)?\s*[:#-]",
                           re.IGNORECASE)
    buyer_line = sources.get("customer_name")
    for i, line in enumerate(normalized):
        if _SKIP.search(line) or _MOBILE.search(line) or skip_more.search(line) or i == buyer_line:
            continue
        match = _ITEM.match(line)
        if not match:
            continue
        qty, price = Decimal(match.group("qty")), Decimal(match.group("price"))
        line_total = Decimal(match.group("total")) if match.group("total") else None
        if qty <= 0:
            continue
        if line_total is None and not match.group("unit") and qty >= 1000:
            # "SMS ENTERPRISE 1720 1911176": a memo or phone number, not 1720 of something (seen on a real memo).
            warnings.append("number_not_item")
            continue
        # "name qty total" layouts: if the last number equals qty*price treat price as unit price.
        # The written amount is kept as written and the worked-out one beside it: the merchant decides, nothing
        # is replaced. (Dropping the row lost most rows of handwritten memos, where one digit is often misread.)
        mismatch = line_total is not None and qty * price != line_total and price != line_total
        if mismatch:
            warnings.append("line_arithmetic_mismatch")
        unit = (match.group("unit") or "").strip(" :-/.") or None  # "12P." is 12 P
        items.append({"product_name": match.group("name").strip(" :-"), "quantity": float(qty),
                      "unit": None if unit is None or unit.casefold() in _NOT_UNITS else unit,
                      "unit_price_paisa": _paisa(str(price)),
                      "total_paisa": _paisa(str(line_total if line_total is not None else qty * price)),
                      # written on the paper, or quantity x price worked out here: never mixed up
                      "total_source": "written" if line_total is not None else "calculated",
                      **({"expected_total_paisa": _paisa(str(qty * price))} if mismatch else {})})
        item_sources.append(i)
    sources["lines"] = item_sources
    if struck:
        warnings.append("crossed_out_text")
    discount = adjustments.get("discount_paisa", 0)
    extra = adjustments.get("tax_paisa", 0) + adjustments.get("charges_paisa", 0)
    item_sum = sum(i["total_paisa"] for i in items)
    subtotal = totals.get("subtotal")
    # Subtotal - discount + tax + charges = grand total; items add up to the subtotal (or, without one, to that).
    if subtotal is not None and total is not None and subtotal - discount + extra != total:
        warnings.append("grand_total_mismatch")
    expected = subtotal if subtotal is not None else (total - extra + discount if total is not None else None)
    if items and expected is not None and item_sum != expected:
        warnings.append("lines_total_mismatch")
    if "subtotal" in totals and total is None:
        warnings.append("only_subtotal_found")
    if any(_RATE.search(line) for line in normalized):
        warnings.append("rate_not_amount")  # "VAT 5%": the amount is not printed, so nothing is assumed
    if total is not None and paid is not None and paid > total + (previous or 0):
        warnings.append("paid_exceeds_total")
    if total is not None and paid is not None and due is not None and paid + due != total:
        if previous is not None and paid + due == total + previous:
            warnings.append("due_includes_previous_balance")
        else:
            warnings.append("due_mismatch")
    if previous is not None:
        warnings.append("previous_balance_on_memo")
    methods = [name for name, pattern in _METHODS if any(pattern.search(line) for line in normalized)]
    if len(methods) > 1:
        warnings.append("mixed_payment_methods")
    reference = next((m.group(1) for line in normalized if (m := _REFERENCE.search(line))), "")
    currencies = [code for code, pattern in _CURRENCY if any(pattern.search(line) for line in lines)]
    if currencies:
        warnings.append("foreign_currency")
    numbers = {m.group(1) for line in normalized for m in _INVOICE_NO.finditer(line)}
    if len(numbers) > 1 or sum(bool(_TOTALS[1][1].search(line)) for line in normalized) > 1:
        warnings.append("multiple_documents")  # one memo per upload; ask the merchant to split it
    time = next((m for line in normalized if (m := _TIME.search(line))), None)
    note = next((m.group(1).strip() for line in normalized if (m := _NOTE.search(line))), "")
    if uncertain:
        warnings.append("uncertain_value")
    return {"supplier_name": supplier, "customer_name": customer_name, "customer_phone": customer_phone,
            "invoice_number": invoice_no.group(1) if invoice_no else "",
            "invoice_date": invoice_date, "lines": items, "total_paisa": total,
            "subtotal_paisa": subtotal, "paid_paisa": paid, "due_paisa": due, "previous_due_paisa": previous,
            "discount_paisa": adjustments.get("discount_paisa"), "tax_paisa": adjustments.get("tax_paisa"),
            "charges_paisa": adjustments.get("charges_paisa"),
            "payment_method": methods[0] if len(methods) == 1 else None, "payment_reference": reference,
            "invoice_time": f"{time.group(0).strip()}" if time else None, "notes": note,
            "currency": currencies[0] if len(currencies) == 1 else ("BDT" if not currencies else None),
            "warnings": sorted(set(warnings)), "sources": sources, "uncertain": uncertain}


def _numbers_in(lines: list[str]) -> set[Decimal]:
    return {Decimal(n).normalize() for n in re.findall(_NUMBER, "\n".join(normalize_lines(lines)))}


def _grounded(value, numbers: set[Decimal]) -> bool:
    """An LLM-proposed number is used only if that exact number is printed in the document."""
    return isinstance(value, (int, float)) and value >= 0 and Decimal(str(value)).normalize() in numbers


_OCR_SYSTEM_PROMPT = (
    "You extract structured purchase invoice/receipt data from OCR text (Bangla/English). "
    "The text may be a formatted table OR a single Bangla/English sentence describing items bought. "
    "Return ONLY valid JSON with keys: "
    "supplier_name (string), invoice_number (string), invoice_date (YYYY-MM-DD or null), "
    "total_taka (number or null), lines (list of {product_name: string, quantity: number, unit: string or null (as written, e.g. কেজি, ডজন, pcs), unit_price_taka: number, total_taka: number}). "
    "Never invent items or numbers not present in the OCR text."
)


def extract_fields_with_llm(
    lines: list[str],
    products: list[tuple[str, str]] | None = None,
    suppliers: list[tuple[str, str]] | None = None,
) -> dict:
    """Run deterministic regex + Bangla parser first, then enrich missing fields with Ollama if needed."""
    fields = extract_fields(lines)
    if not lines:
        return fields
    # If regex already got supplier, invoice_number, lines, and total, skip extra LLM latency.
    if fields["supplier_name"] and fields["invoice_number"] and fields["lines"] and fields["total_paisa"] is not None:
        return fields
    # Fast deterministic fallback for sentence-style receipts (e.g. "রহিম ৫০ টাকা দিয়ে ১ কেজি চাল কিনেছে।").
    if not fields["lines"]:
        from ai_services.transaction_parser.parser import UNITS, parse as parse_text
        from ai_services.shared.text import normalize, tokens

        joined = "\n".join(lines)
        parsed = parse_text(joined, suppliers or [], products or [], suppliers or [])
        if parsed["total_paisa"] is not None:
            fields["total_paisa"] = fields["total_paisa"] or parsed["total_paisa"]
        if parsed["quantity"] and (parsed["unit_price_paisa"] or parsed["total_paisa"]):
            prod_name = parsed["product"]["name"] if parsed["product"] else ""
            if not prod_name:
                words = tokens(normalize(joined))
                for idx, w in enumerate(words):
                    if w in UNITS and idx + 1 < len(words):
                        prod_name = words[idx + 1]
                        break
            unit_p = int(parsed["unit_price_paisa"] or round(parsed["total_paisa"] / parsed["quantity"]))
            tot_p = int(parsed["total_paisa"] or round(parsed["quantity"] * unit_p))
            fields["lines"] = [{
                "product_name": prod_name,
                "quantity": float(parsed["quantity"]),
                "unit": parsed.get("unit") or None,
                "unit_price_paisa": unit_p,
                "total_paisa": tot_p,
                "total_source": "written" if parsed["total_paisa"] else "calculated",
            }]
        if parsed["customer"]:
            fields["supplier_name"] = parsed["customer"]["name"]
    if fields["lines"] and fields["total_paisa"] is not None:
        return fields
    llm = chat_json(_OCR_SYSTEM_PROMPT, "\n".join(lines[:120]))
    if not llm:
        return fields
    # The LLM only re-reads the OCR text. Anything it returns that is not printed there is a guess: dropped.
    numbers, text = _numbers_in(lines), "\n".join(normalize_lines(lines)).lower()
    dropped = False

    def printed(value) -> str:
        nonlocal dropped
        value = value.strip() if isinstance(value, str) else ""
        if value and value.lower().translate(BN_DIGITS) not in text:
            dropped, value = True, ""
        return value

    if not fields["supplier_name"]:
        fields["supplier_name"] = printed(llm.get("supplier_name"))
    if not fields["invoice_number"]:
        fields["invoice_number"] = printed(llm.get("invoice_number"))
    if not fields["invoice_date"] and isinstance(llm.get("invoice_date"), str):
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", llm["invoice_date"].strip()):
            fields["invoice_date"] = llm["invoice_date"].strip()
            fields["warnings"] = sorted({*fields["warnings"], "date_from_ai"})  # reformatted, so not checkable
    if fields["total_paisa"] is None and llm.get("total_taka") is not None:
        if _grounded(llm["total_taka"], numbers) and llm["total_taka"] > 0:
            fields["total_paisa"] = _paisa(str(llm["total_taka"]))
        else:
            dropped = True
    if not fields["lines"] and isinstance(llm.get("lines"), list):
        parsed_lines = []
        for item in llm["lines"]:
            if not isinstance(item, dict):
                continue
            name = printed(item.get("product_name"))
            qty, price, total = item.get("quantity"), item.get("unit_price_taka"), item.get("total_taka")
            if not name or not _grounded(qty, numbers) or qty <= 0:
                dropped = True
                continue
            price = price if _grounded(price, numbers) else None
            total = total if _grounded(total, numbers) else None
            if price is None and total is None:
                dropped = True
                continue
            unit = _paisa(str(price)) if price is not None else None
            line_total = _paisa(str(total)) if total is not None else None
            if unit is None:
                unit = int((Decimal(line_total) / Decimal(str(qty))).quantize(Decimal(1), rounding=ROUND_HALF_UP))
            if line_total is None:
                line_total = int((Decimal(str(qty)) * unit).quantize(Decimal(1), rounding=ROUND_HALF_UP))
            parsed_lines.append({"product_name": name, "quantity": float(qty),
                                 "unit": printed(item.get("unit")) or None,
                                 "unit_price_paisa": unit, "total_paisa": line_total,
                                 "total_source": "written" if total is not None else "calculated"})
        if parsed_lines:
            fields["lines"] = parsed_lines
            fields["warnings"] = sorted({*fields["warnings"], "lines_from_ai"})
    if dropped:
        fields["warnings"] = sorted({*fields["warnings"], "ai_value_not_in_document"})
    return fields
