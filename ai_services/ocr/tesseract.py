"""Invoice OCR with the local Tesseract binary (ben+eng) and rule-based field extraction.
The output is unverified: the merchant reviews and corrects it before any purchase is recorded."""
import csv
import io
import os
import re
import shutil
import subprocess

from ai_services.shared.ollama import chat_json
from ai_services.shared.text import BN_DIGITS


class OcrUnavailable(RuntimeError):
    pass


def read_lines(path: str, cmd: str = "tesseract", timeout: int = 120) -> tuple[list[str], float]:
    resolved = cmd if os.path.isfile(cmd) else shutil.which(cmd)
    if resolved is None:
        raise OcrUnavailable(f"{cmd} not found")
    try:
        done = subprocess.run([resolved, path, "stdout", "-l", "ben+eng", "--psm", "6", "tsv"], capture_output=True,
                              timeout=timeout, check=True)
    except (subprocess.SubprocessError, OSError) as exc:
        raise OcrUnavailable(str(exc)) from exc
    lines: dict[tuple, list[str]] = {}
    confidences = []
    for row in csv.DictReader(io.StringIO(done.stdout.decode("utf-8", "replace")), delimiter="\t",
                              quoting=csv.QUOTE_NONE):
        word = (row.get("text") or "").strip()
        if not word:
            continue
        lines.setdefault((row["block_num"], row["par_num"], row["line_num"]), []).append(word)
        try:
            confidences.append(float(row["conf"]))
        except (TypeError, ValueError):
            pass
    mean = sum(c for c in confidences if c >= 0) / max(len([c for c in confidences if c >= 0]), 1) / 100
    return [" ".join(words) for words in lines.values()], round(mean, 3)


_NUMBER = r"\d+(?:\.\d+)?"
_INVOICE_NO = re.compile(r"(?:invoice|inv|bill|memo|চালান|মেমো|ক্যাশ\s*মেমো)\s*(?:no|নং|number|#)?\s*[:.#-]?\s*"
                         r"([A-Za-z0-9][A-Za-z0-9/-]{1,30})", re.IGNORECASE)
_DATE = re.compile(r"\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})\b|\b(\d{4})-(\d{2})-(\d{2})\b")
_TOTAL = re.compile(r"(?:grand\s*total|total|net|মোট|সর্বমোট)\s*[:=]?\s*(?:৳|tk\.?|টাকা)?\s*(" + _NUMBER + ")",
                    re.IGNORECASE)
_ITEM = re.compile(r"^(?:\d+[.)]\s*)?(?P<name>[^\d]{2,}?)\s+(?P<qty>" + _NUMBER + r")\s*(?:[^\d\s]{0,8}\s+)?"
                   r"(?:x\s*)?(?P<price>" + _NUMBER + r")(?:\s+(?P<total>" + _NUMBER + r"))?\s*$", re.IGNORECASE)
_SKIP = re.compile(r"total|মোট|subtotal|vat|discount|ছাড়|invoice|চালান|date|তারিখ|qty|পরিমাণ", re.IGNORECASE)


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


def extract_fields(lines: list[str]) -> dict:
    normalized = [line.translate(BN_DIGITS).replace(",", "").strip() for line in lines]
    joined = "\n".join(normalized)
    supplier = next((line for line in normalized if re.search(r"[A-Za-zঀ-৿]{3,}", line)
                     and not _SKIP.search(line)), "")
    invoice_no = _INVOICE_NO.search(joined)
    total = None
    for line in normalized:
        found = _TOTAL.search(line)
        if found:
            total = round(float(found.group(1)) * 100)
    items = []
    for line in normalized:
        if _SKIP.search(line):
            continue
        match = _ITEM.match(line)
        if not match:
            continue
        qty, price = float(match.group("qty")), float(match.group("price"))
        line_total = float(match.group("total")) if match.group("total") else None
        # "name qty total" layouts: if the last number equals qty*price treat price as unit price.
        if line_total is not None and abs(qty * price - line_total) > 0.01 and abs(price - line_total) > 0.01:
            continue
        if qty <= 0:
            continue
        items.append({"product_name": match.group("name").strip(" :-"), "quantity": qty,
                      "unit_price_paisa": round(price * 100),
                      "total_paisa": round((line_total if line_total is not None else qty * price) * 100)})
    return {"supplier_name": supplier, "invoice_number": invoice_no.group(1) if invoice_no else "",
            "invoice_date": _date(joined), "lines": items, "total_paisa": total}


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
    if not fields["supplier_name"] and isinstance(llm.get("supplier_name"), str):
        fields["supplier_name"] = llm["supplier_name"].strip()
    if not fields["invoice_number"] and isinstance(llm.get("invoice_number"), str):
        fields["invoice_number"] = llm["invoice_number"].strip()
    if not fields["invoice_date"] and isinstance(llm.get("invoice_date"), str):
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", llm["invoice_date"].strip()):
            fields["invoice_date"] = llm["invoice_date"].strip()
    if fields["total_paisa"] is None and isinstance(llm.get("total_taka"), (int, float)) and llm["total_taka"] > 0:
        fields["total_paisa"] = round(float(llm["total_taka"]) * 100)
    if not fields["lines"] and isinstance(llm.get("lines"), list):
        parsed_lines = []
        for item in llm["lines"]:
            if not isinstance(item, dict):
                continue
            name = str(item.get("product_name") or "").strip()
            qty = item.get("quantity")
            price = item.get("unit_price_taka")
            total = item.get("total_taka")
            if not name or not isinstance(qty, (int, float)) or qty <= 0:
                continue
            unit_paisa = round(float(price) * 100) if isinstance(price, (int, float)) and price >= 0 else 0
            tot_paisa = round(float(total) * 100) if isinstance(total, (int, float)) and total >= 0 else round(qty * unit_paisa)
            if unit_paisa == 0 and tot_paisa > 0:
                unit_paisa = round(tot_paisa / qty)
            parsed_lines.append({"product_name": name, "quantity": float(qty),
                                 "unit_price_paisa": unit_paisa, "total_paisa": tot_paisa})
        if parsed_lines:
            fields["lines"] = parsed_lines
    return fields
