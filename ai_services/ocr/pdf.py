"""PDF invoices with the local poppler tools (pdfinfo, pdftotext, pdftoppm): no Python PDF library, no cloud.
Each page uses its own selectable text when that text is trustworthy; only scanned pages are rendered and OCR'd."""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from ai_services.ocr.image import ocr_image
from ai_services.ocr.tesseract import OcrUnavailable


class PdfRejected(Exception):
    """The PDF itself cannot be processed; carries the user-facing error id."""

    def __init__(self, error_id: str):
        super().__init__(error_id)
        self.error_id = error_id


MIN_TEXT_CHARS = 20  # fewer selectable characters than this: the page is a scan
RENDER_DPI = 300
# Legacy Bangla fonts (SutonnyMJ/Bijoy) store Bangla as Latin-1 glyph codes, so pdftotext returns mojibake
# like "†gvU". Text is trusted only if it is almost entirely ASCII, Bengali or common symbols.
_EXPECTED = re.compile(r"[\x20-\x7eঀ-৿–—‘’“”৳\s]")


def _tool(name: str) -> str:
    found = shutil.which(name)
    if found is None:
        raise OcrUnavailable(f"{name} not found (install poppler-utils)")
    return found


def _run(args: list[str], timeout: int) -> subprocess.CompletedProcess:
    try:
        return subprocess.run(args, capture_output=True, timeout=timeout)
    except (subprocess.SubprocessError, OSError) as exc:
        raise OcrUnavailable(str(exc)) from exc


def page_count(path: str, timeout: int = 30) -> int:
    done = _run([_tool("pdfinfo"), path], timeout)
    err = done.stderr.decode("utf-8", "replace").lower()
    if done.returncode != 0:
        raise PdfRejected("ERR-OCR-014" if "password" in err else "ERR-OCR-004")
    match = re.search(r"^Pages:\s+(\d+)", done.stdout.decode("utf-8", "replace"), re.MULTILINE)
    if not match or int(match.group(1)) < 1:
        raise PdfRejected("ERR-OCR-004")
    return int(match.group(1))


def trustworthy_text(text: str) -> bool:
    visible = re.sub(r"\s", "", text)
    if len(visible) < MIN_TEXT_CHARS:
        return False
    return len(_EXPECTED.findall(text)) / len(text) >= 0.95


def read_pdf_lines(path: str, tesseract_cmd: str = "tesseract", timeout: int = 120,
                   max_pages: int = 10) -> tuple[list[str], float, list[dict], list[dict]]:
    """(lines, confidence, pages, boxes). pages records, per page, whether its text came from the PDF or from OCR;
    boxes[i] gives lines[i]'s page and, for OCR'd pages, its pixel box on the page rendered at RENDER_DPI."""
    pages = page_count(path)
    if pages > max_pages:
        raise PdfRejected("ERR-OCR-015")
    lines, scores, meta, boxes = [], [], [], []
    with tempfile.TemporaryDirectory() as tmp:
        for number in range(1, pages + 1):
            done = _run([_tool("pdftotext"), "-f", str(number), "-l", str(number), "-layout", "-enc", "UTF-8",
                         path, "-"], timeout)
            text = done.stdout.decode("utf-8", "replace") if done.returncode == 0 else ""
            if trustworthy_text(text):
                page_lines = [line.strip() for line in text.splitlines() if line.strip()]
                lines += page_lines
                boxes += [{"page": number, "box": None, "confidence": None} for _ in page_lines]
                scores.append(1.0)  # selectable text is exact, not recognized
                meta.append({"page": number, "source": "text", "lines": len(page_lines)})
                continue
            prefix = str(Path(tmp) / f"p{number}")
            rendered = _run([_tool("pdftoppm"), "-f", str(number), "-l", str(number), "-r", str(RENDER_DPI),
                             "-png", "-singlefile", path, prefix], timeout)
            if rendered.returncode != 0:
                raise PdfRejected("ERR-OCR-004")
            read = ocr_image(prefix + ".png", tesseract_cmd, timeout)
            lines += read["lines"]
            boxes += [{"page": number, **b} for b in read["boxes"]]
            scores.append(read["confidence"])
            meta.append({"page": number, "source": "ocr", "lines": len(read["lines"]),
                         "width": read["width"], "height": read["height"], "preprocessing": read["preprocessing"]})
    return lines, round(sum(scores) / len(scores), 3), meta, boxes
