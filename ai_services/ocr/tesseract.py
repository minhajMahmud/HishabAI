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


def read_layout(path: str, cmd: str = "tesseract", timeout: int = 120) -> tuple[list[str], float, list[dict]]:
    """(lines, mean confidence, boxes). boxes[i] = {"box": [left, top, width, height], "confidence"} of lines[i],
    in pixels of the image Tesseract read; both come straight from Tesseract's TSV output."""
    resolved = cmd if os.path.isfile(cmd) else shutil.which(cmd)
    if resolved is None:
        raise OcrUnavailable(f"{cmd} not found")
    try:
        done = subprocess.run([resolved, path, "stdout", "-l", "ben+eng", "--psm", "6", "tsv"], capture_output=True,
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
    ("subtotal", re.compile(r"(?:sub\s*-?\s*total|উপমোট)" + _AMOUNT, re.IGNORECASE)),
    ("grand", re.compile(r"(?:grand\s*total|net\s*(?:total|payable|amount)|total\s*payable|সর্বমোট|মোট\s*প্রদেয়)"
                         + _AMOUNT, re.IGNORECASE)),
    ("total", re.compile(r"(?:total|মোট)" + _AMOUNT, re.IGNORECASE)),
)
_PAID = re.compile(r"(?:paid|received|advance|জমা|পরিশোধিত|নগদ\s*প্রদান)" + _AMOUNT, re.IGNORECASE)
_DUE = re.compile(r"(?:due|balance\s*due|বাকি|বকেয়া)" + _AMOUNT, re.IGNORECASE)
# Quantity and price need a separator ("10 70", "10 kg 70", "10x70"): "Paid 200" is not qty 20 at price 0.
_ITEM = re.compile(r"^(?:\d+[.)]\s*)?(?P<name>[^\d]{2,}?)\s+(?P<qty>" + _NUMBER + r")"
                   r"(?:\s*[^\d\s.]{1,8}\s+|\s*[x×]\s*|\s+)(?P<price>" + _NUMBER + r")(?:\s+(?P<total>" + _NUMBER + r"))?\s*$",
                   re.IGNORECASE)
_SKIP = re.compile(r"total|মোট|subtotal|vat|tax|discount|ছাড়|invoice|চালান|date|তারিখ|qty|পরিমাণ|paid|due|balance|"
                   r"change|received|advance|phone|mobile|tel|cell|fax|e-?mail|address|bin|tin|reg|জমা|বাকি|বকেয়া|"
                   r"পরিশোধ|ফোন|মোবাইল|ঠিকানা", re.IGNORECASE)
_MOBILE = re.compile(r"(?:\+?88)?01\d{3}[\s-]?\d{6}")  # Bangladeshi mobile number, never an item row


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


def extract_fields(lines: list[str]) -> dict:
    """Deterministic fields from OCR lines. Missing values stay None (never 0); arithmetic that does not add up
    is reported in warnings for the merchant, never silently corrected. "sources" maps each field (and each item)
    to the index of the line it was read from, so the UI can show the evidence."""
    normalized = normalize_lines(lines)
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
    invoice_no = first(_INVOICE_NO, "invoice_number")
    invoice_date = None
    for i, line in enumerate(normalized):
        if invoice_date := _date(line):
            sources["invoice_date"] = i
            break
    totals: dict[str, int] = {}
    paid = due = None
    for i, line in enumerate(normalized):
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
    for i, line in enumerate(normalized):
        if _SKIP.search(line) or _MOBILE.search(line):
            continue
        match = _ITEM.match(line)
        if not match:
            continue
        qty, price = Decimal(match.group("qty")), Decimal(match.group("price"))
        line_total = Decimal(match.group("total")) if match.group("total") else None
        if qty <= 0:
            continue
        # "name qty total" layouts: if the last number equals qty*price treat price as unit price.
        if line_total is not None and qty * price != line_total and price != line_total:
            warnings.append("line_arithmetic_mismatch")  # kept out of the lines; the merchant re-enters it
            continue
        items.append({"product_name": match.group("name").strip(" :-"), "quantity": float(qty),
                      "unit_price_paisa": _paisa(str(price)),
                      "total_paisa": _paisa(str(line_total if line_total is not None else qty * price))})
        item_sources.append(i)
    sources["lines"] = item_sources
    expected = totals.get("subtotal", total)
    if items and expected is not None and sum(i["total_paisa"] for i in items) != expected:
        warnings.append("lines_total_mismatch")
    if "subtotal" in totals and total is None:
        warnings.append("only_subtotal_found")
    if total is not None and paid is not None and paid > total:
        warnings.append("paid_exceeds_total")
    if total is not None and paid is not None and due is not None and paid + due != total:
        warnings.append("due_mismatch")
    if uncertain:
        warnings.append("uncertain_value")
    return {"supplier_name": supplier, "invoice_number": invoice_no.group(1) if invoice_no else "",
            "invoice_date": invoice_date, "lines": items, "total_paisa": total,
            "subtotal_paisa": totals.get("subtotal"), "paid_paisa": paid, "due_paisa": due,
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
    "total_taka (number or null), lines (list of {product_name: string, quantity: number, unit_price_taka: number, total_taka: number}). "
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
                "unit_price_paisa": unit_p,
                "total_paisa": tot_p,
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
                                 "unit_price_paisa": unit, "total_paisa": line_total})
        if parsed_lines:
            fields["lines"] = parsed_lines
            fields["warnings"] = sorted({*fields["warnings"], "lines_from_ai"})
    if dropped:
        fields["warnings"] = sorted({*fields["warnings"], "ai_value_not_in_document"})
    return fields
