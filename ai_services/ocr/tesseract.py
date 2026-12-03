"""Invoice OCR with the local Tesseract binary (ben+eng) and rule-based field extraction.
The output is unverified: the merchant reviews and corrects it before any purchase is recorded."""
import csv
import io
import re
import shutil
import subprocess

from ai_services.shared.text import BN_DIGITS


class OcrUnavailable(RuntimeError):
    pass


def read_lines(path: str, cmd: str = "tesseract", timeout: int = 120) -> tuple[list[str], float]:
    if shutil.which(cmd) is None:
        raise OcrUnavailable(f"{cmd} not found")
    try:
        done = subprocess.run([cmd, path, "stdout", "-l", "ben+eng", "--psm", "6", "tsv"], capture_output=True,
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
