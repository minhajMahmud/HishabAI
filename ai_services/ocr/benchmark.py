"""Measure the memo readers on labelled photos: python -m ai_services.ocr.benchmark <folder> [--engines ...].

Each photo <name>.(png|jpg|jpeg|webp) needs <name>.json beside it:
    {"lines": ["what is written, line by line"],
     "items": [{"name": "ডিম", "quantity": 5, "unit": "ডজন", "unit_price": 120, "total": 600}],
     "handwritten": true, "source": "where the photo came from (for keeping splits apart)"}
Engines: tesseract (the production first pass), vision (the local qwen2.5-VL transcriber), pipeline (what
production does: tesseract, and vision only when tesseract is weak). Items are read by the same extractor the app
uses, so the item score is the end-to-end number that matters. Nothing here is estimated: a photo without a label
is skipped, and with no labelled handwriting there is no handwriting score.
"""
import argparse
import json
import sys
import time
from decimal import Decimal
from pathlib import Path

from ai_services.ocr.image import ocr_image
from ai_services.ocr.tesseract import extract_fields, normalize_lines
from ai_services.ocr.vision import transcribe_image

VISION_BELOW = 0.45  # same switch as backend/app/services/invoices.py


def _distance(a: list, b: list) -> int:
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            prev, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, prev + (x != y))
    return row[-1]


def error_rates(truth: list[str], read: list[str]) -> tuple[float, float]:
    """(CER, WER) of the read text against the label, after the app's own digit/space normalisation."""
    want, got = " ".join(normalize_lines(truth)), " ".join(normalize_lines(read))
    cer = _distance(list(want), list(got)) / max(len(want), 1)
    wer = _distance(want.split(), got.split()) / max(len(want.split()), 1)
    return cer, wer


def _unit(item: dict) -> str | None:
    return (item.get("unit") or "").strip(" .").casefold() or None  # "BOX" and "Box." are the same unit


def item_scores(truth: list[dict], read: list[dict]) -> dict:
    """Share of labelled items whose field was read exactly (money in paisa, quantity as a number). Labels and
    read lines are paired best match first, so a label with no good match cannot take another label's line."""
    def paisa(v):
        return None if v is None else int(Decimal(str(v)) * 100)

    def same(want, got):
        return {"quantity": got["quantity"] == float(want["quantity"]), "unit": _unit(got) == _unit(want),
                "unit_price": got["unit_price_paisa"] == paisa(want.get("unit_price")),
                "total": got["total_paisa"] == paisa(want.get("total"))}

    pairs = sorted(((sum(same(w, g).values()), i, j) for i, w in enumerate(truth) for j, g in enumerate(read)),
                   key=lambda p: -p[0])
    used_t, used_r = set(), set()
    hits = {"quantity": 0, "unit": 0, "unit_price": 0, "total": 0, "whole_line": 0}
    for score, i, j in pairs:
        if score == 0 or i in used_t or j in used_r:
            continue
        used_t.add(i)
        used_r.add(j)
        fields = same(truth[i], read[j])
        for k, ok in fields.items():
            hits[k] += ok
        hits["whole_line"] += all(fields.values())
    n = max(len(truth), 1)
    return {k: v / n for k, v in hits.items()} | {"extra_lines": len(read) - len(used_r)}


def read(engine: str, path: str) -> tuple[list[str], str]:
    if engine == "vision":
        return (transcribe_image(path, timeout=900) or ([], []))[0], "vision"
    result = ocr_image(path)
    if engine == "pipeline" and (result["confidence"] < VISION_BELOW or len(result["lines"]) < 3):
        seen = transcribe_image(path, timeout=900)
        if seen:
            return seen[0], "vision"
    return result["lines"], "tesseract"


def run(folder: Path, engines: list[str]) -> dict:
    photos = [p for p in sorted(folder.iterdir()) if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp")
              and p.with_suffix(".json").is_file()]
    report = {"photos": len(photos), "engines": {}}
    for engine in engines:
        rows = []
        for photo in photos:
            label = json.loads(photo.with_suffix(".json").read_text(encoding="utf-8"))
            start = time.perf_counter()
            lines, used = read(engine, str(photo))
            seconds = time.perf_counter() - start
            cer, wer = error_rates(label["lines"], lines)
            items = item_scores(label.get("items", []), extract_fields(lines)["lines"])
            rows.append({"photo": photo.name, "handwritten": bool(label.get("handwritten")), "reader": used, "lines": lines,
                         "seconds": round(seconds, 2), "cer": round(cer, 4), "wer": round(wer, 4), "items": items})
        report["engines"][engine] = {"rows": rows, "summary": _summary(rows)}
    # Peak memory of this process (Tesseract runs as a child; Ollama is its own server: see `ollama ps`).
    report["peak_rss_mb"], report["peak_child_rss_mb"] = _peak_rss_mb()
    return report


def _peak_rss_mb() -> tuple[float, float | None]:
    """Peak memory in MB of this process and of its finished children (Tesseract).
    Windows has no `resource` module and no child total, so the child figure is None there."""
    try:
        import resource
    except ImportError:
        return _windows_peak_mb(), None
    return (round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024, 1),
            round(resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss / 1024, 1))


def _windows_peak_mb() -> float:
    import ctypes
    from ctypes import wintypes

    class Counters(ctypes.Structure):  # PROCESS_MEMORY_COUNTERS
        _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
                    ("PeakWorkingSetSize", ctypes.c_size_t), ("WorkingSetSize", ctypes.c_size_t),
                    ("QuotaPeakPagedPoolUsage", ctypes.c_size_t), ("QuotaPagedPoolUsage", ctypes.c_size_t),
                    ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t), ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
                    ("PagefileUsage", ctypes.c_size_t), ("PeakPagefileUsage", ctypes.c_size_t)]

    kernel32 = ctypes.WinDLL("kernel32")
    kernel32.GetCurrentProcess.restype = wintypes.HANDLE
    kernel32.K32GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(Counters), wintypes.DWORD]
    counters = Counters(cb=ctypes.sizeof(Counters))
    kernel32.K32GetProcessMemoryInfo(kernel32.GetCurrentProcess(), ctypes.byref(counters), counters.cb)
    return round(counters.PeakWorkingSetSize / 2**20, 1)


def _summary(rows: list[dict]) -> dict:
    out = {}
    for group, chosen in (("all", rows), ("handwritten", [r for r in rows if r["handwritten"]]),
                          ("printed", [r for r in rows if not r["handwritten"]])):
        if not chosen:
            continue
        n = len(chosen)
        out[group] = {"photos": n, "mean_cer": round(sum(r["cer"] for r in chosen) / n, 4),
                      "mean_wer": round(sum(r["wer"] for r in chosen) / n, 4),
                      "mean_seconds": round(sum(r["seconds"] for r in chosen) / n, 2),
                      "item_line_exact": round(sum(r["items"]["whole_line"] for r in chosen) / n, 4)}
    return out


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("folder", type=Path)
    parser.add_argument("--engines", default="tesseract,vision,pipeline")
    args = parser.parse_args(argv)
    report = run(args.folder, [e.strip() for e in args.engines.split(",") if e.strip()])
    json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
    print()
    return 0 if report["photos"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
