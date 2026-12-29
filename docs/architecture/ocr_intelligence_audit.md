# Document OCR Intelligence — Architecture Audit, Technology Choice & Roadmap

Date: 2026-12-22. Scope: the "Amar Hisab Local AI Voice + OCR" specification measured against the repository.
Companion to `voice_intelligence_audit.md` (same status words: **exists**, **partial**, **missing**).

## 1. Current pipeline

```
Flutter InvoiceCaptureScreen (image_picker: camera/gallery, images only)
  -> POST /api/v1/invoices  (auth + "invoices" permission, ≤ 10 MB, type sniffed from bytes)
  -> file saved under uploads/<shop>/invoices/<server id> (0600), sha256 stored
  -> image: tesseract ben+eng (TSV, word confidence)      PDF: poppler, per page text or OCR   [new]
  -> ai_services/ocr/tesseract.py extract_fields  (deterministic)  -> qwen2.5 only for gaps, grounded [new]
  -> InvoiceOut (unverified) -> InvoiceVerificationScreen (merchant edits)
  -> saved as an ordinary purchase transaction by the app (see gap G1)
```

The model never writes financial records. Voice and OCR share one accounting engine (`services/transactions.py`).

## 2. Spec part -> status

| Spec part | Status | Note |
|---|---|---|
| 2 Local-only | **exists** | Tesseract, poppler, Ollama all local. |
| 4.1 Images | partial | JPG/PNG/WEBP/TIFF/BMP on the server; the app offers camera, gallery and a file picker (PDF or image). No HEIC. |
| 4.2/4.3 PDF | **exists** (new) | Native text per page; scanned pages rendered at 300 dpi and OCR'd; mixed PDFs handled page by page. Legacy Bangla font text (SutonnyMJ/Bijoy mojibake) is detected and OCR'd instead. Password PDFs -> OCR-014, > 10 pages -> OCR-015. No DOCX/XLSX/CSV. |
| 4.4 Upload validation | partial | Size, magic bytes, broken/encrypted PDF, page limit. No pixel-dimension check. |
| 5 Classification | **exists** (new) | Rule-based (`ai_services/ocr/classify.py`): purchase/sales invoice, quotation, orders, challan, credit/debit note, return, bank/MFS statement, payment/expense receipt, unknown. Only `PURCHASE_INVOICE` (detected, or chosen by the merchant) can be confirmed; otherwise OCR-016. |
| 6 OCR engine comparison | missing | Only Tesseract 5 is installed. No benchmark data. |
| 7 Image preprocessing | **exists** (new) | `ai_services/ocr/image.py`: size, darkness, ink contrast, blur (Laplacian) measured; unreadable photos refused with OCR-017/018/019, weaker ones warned (`image_*`). Rotation fixed via Tesseract OSD; contrast-stretched/upscaled retry when confidence < 0.70. Thresholds are uncalibrated first guesses. No deskew of small angles. |
| 8 Handwriting / khata | partial (new) | When Tesseract confidence < 0.55 or < 3 lines, the local VLM `qwen2.5vl:3b` transcribes (image downscaled to ≤ 1024 px); its lines go through the same grounded extractor and are marked `read_by_vision_ai`. Accuracy on real handwriting is unmeasured. ~70 s per page on CPU (see §4). |
| 9 Layout/tables | partial | Row regex over TSV lines. Each field now carries its source line and pixel box (`regions`); the app draws the box on the photo. No table-cell geometry. |
| 10 Field extraction | partial | supplier, invoice no., date, lines, total, **subtotal, paid, due** (new). No VAT/discount/delivery fields. |
| 11 Number normalization | exists | Bangla digits, thousands commas, Decimal paisa (new). |
| 14 Duplicates | **exists** (new) | Same file hash flagged; same invoice number flagged; same supplier + number blocked at confirm (OCR-013), which the app now calls (G1). |
| 15 Entity resolution | partial | App matches names locally; no candidate list from the server. |
| 17 Accounting validation | exists | Engine validates totals/paid/due/stock at posting. |
| 18 Confidence | partial | Mean Tesseract word confidence; native PDF text = 1.0. Not field-level. |
| 19 Unknown vs zero | **exists** (new) | paid/due/subtotal are null unless printed. |
| 20 Prompt injection | exists (structurally) | LLM output must be printed in the document to be used (new grounding). |
| 13 Voice + document | **exists** (new) | `POST /invoices/{id}/voice` (audio or typed text) -> `voice` with paid/due/method/supplier and `conflicts` against the printed values; the app applies only unconflicted values and lists conflicts for the merchant to settle. |
| 26-28 Dataset/benchmarks | missing | No real Bangladeshi documents. No accuracy can be claimed. |

## 3. Defects fixed in this pass (all with regression tests in `backend/app/tests/test_invoice_rules.py`)

1. **Phone numbers became products.** `Phone 01712 345678` -> item "Phone", qty 1712, line total ৳591,800,736.
2. **Payment lines became products.** `Paid 200` -> qty 20 at price 0 (no separator was required between numbers).
3. **Wrong total.** A `Sub Total` printed after `Grand Total` replaced it.
4. **No arithmetic check.** Lines adding to 1,600 against a printed total of 1,200 passed silently. Now `lines_total_mismatch`;
   rows where qty × rate ≠ amount are left out and reported, never "fixed".
5. **Invoice number "To"** from `Bill To:`; numbers must now contain a digit.
6. **LLM values were not grounded.** Both the OCR fallback and the voice parser accepted any number the LLM returned.
   Now a number is used only if it is printed/said; otherwise it is dropped and `ai_value_not_in_document` /
   `ai_value_not_in_text` is reported. AI-read lines and dates are marked.
7. **Duplicates were not detected** although the file hash was stored.

## 4. Technology choice for this hardware (12 cores, 14 GB RAM, RTX 3050 4 GB)

| Need | Choice now | Why | Candidates to benchmark later |
|---|---|---|---|
| Printed Bangla/English OCR | Tesseract 5 `ben+eng` (installed) | Already in Docker, CPU-fast (0.4 s per clean A4 at 200 dpi here) | PaddleOCR (Bangla support must be verified), EasyOCR `bn` |
| PDF text/render | poppler-utils CLI | System package, no Python dependency, handles native + scanned | PyMuPDF only if bounding boxes per word are needed |
| Field reasoning | qwen2.5:1.5b via Ollama, grounded | Already running, 1 GB | Qwen2.5-VL 3B (≈ 3 GB VRAM Q4) for layout/handwriting — needs download approval |
| Handwriting | none | No local model evaluated yet | VLM above, evaluated on real khata pages |

No library or model was installed or downloaded in this pass. Docker gains `poppler-utils`.

## 5. Known gaps and roadmap

| # | Work | Needs from you |
|---|---|---|
| G1 | Done: the confirmation screen calls `POST /invoices/{id}/confirm` with the same client id before the local save; OCR-013/016/TRANS-018 stop the save, offline/other errors fall back to local save + sync (replay). | — |
| 2 | Done: printed paid pre-filled; unknown paid stays empty (never 0) | — |
| 3 | Done: PDF/file selection (`file_picker`, ADR-012) | — |
| 4 | Done: image quality gate | Real photos to calibrate thresholds |
| 5 | Done: document classification + type selector in the app | — |
| 6 | Done: source line/box per field; tap the target icon to highlight it on the photo | — |
| 7 | Done: voice/typed explanation compared with the document | — |
| 8 | Evaluation set: real Bangladeshi invoices, receipts, khata pages; CER/field accuracy report | Consented documents |
| 9 | Partial: `qwen2.5vl:3b` pulled and wired as fallback; read a blurred synthetic invoice exactly in 69 s **on CPU**. The Ollama Docker container has no GPU access (`nvidia-container-toolkit` not installed). | Root: install the toolkit and add a GPU reservation to the `ollama` service |

Known limitations: accuracy on real photographed or handwritten Bangla documents is **unmeasured**; the end-to-end check in
this pass used a clean computer-generated invoice only.
