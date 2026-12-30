# Handwritten cash memo: audit, changes and measurements

Date: 2026-12-30. This report extends [`cash_memo_engine_audit.md`](cash_memo_engine_audit.md) and [`ocr_intelligence_audit.md`](ocr_intelligence_audit.md). Every number below was measured on this machine. Nothing in it is an estimate.

## 1. What already existed (reused, unchanged)

| Component | Where | Verdict |
|---|---|---|
| Upload: auth, shop isolation, ≤ 10 MB, type sniffed from bytes, server-chosen file name, 0600 storage, sha256 | `backend/app/services/invoices.py` `upload` | reuse as is |
| Photo intake: quality gate (size, dark, contrast, blur), OSD rotation, contrast-stretched retry below 0.70 confidence, original kept | `ai_services/ocr/image.py` | reuse as is |
| Tesseract `ben+eng` with word boxes; PDF text or OCR per page | `ai_services/ocr/tesseract.py`, `pdf.py` | reuse as is |
| Vision transcriber (qwen2.5vl:3b via Ollama) when Tesseract is weak; `[a\|b]` for unsure readings | `ai_services/ocr/vision.py` | extended (below) |
| Deterministic extraction: Bangla digits, totals, discount/tax/charges, paid/due, previous due, method, reference | `tesseract.extract_fields` | extended (below) |
| LLM gap-filling, only values printed in the text kept (`ai_value_not_in_document`) | `extract_fields_with_llm` | extended: unit |
| Arithmetic checks, reported, never corrected (`line_arithmetic_mismatch`, `lines_total_mismatch`, `grand_total_mismatch`, `due_mismatch`) | `extract_fields` | reuse as is |
| Field confidence and `review_fields`; source box per field | `invoices._regions`, `_field_confidence` | reuse as is |
| Document type and postable check; duplicate file, memo number, payment reference | `classify.py`, `invoices.confirm` | reuse as is |
| Review screen: photo with highlight, editable lines, quick-add, confirm/reject, voice explanation | `invoice_verification_screen.dart` | extended (below) |
| Posting: one accounting engine, idempotent client id, typed unit kept beside the stock quantity | `services/transactions.py` (`entered_quantity`, `entered_unit`, `unit_factor`, `entered_price_paisa`) | reuse as is |
| Units: owner units, packs, standard conversions (g→kg, ডজন, হালি) | `product_picker_sheet.dart` `unitFactor` / `unitChoicesFor`; `inventory.unit_named` | reuse as is (no second conversion engine) |
| Product matcher: Bangla, Banglish, spelling, ডিম = Egg, ambiguity refusal | `ai_services/transaction_parser/parser._resolve`, `shared/text.match_candidates` | reused for memo lines |

## 2. Gaps found and closed

| Gap | Fix |
|---|---|
| The unit written on a line ("৫ ডজন") was read and thrown away, so 5 dozen could be booked as 5 of the stock unit | `_ITEM` keeps the unit. The line carries `unit`. The review screen preselects it when the product can convert it, and shows "= 60 পিস". It warns when the product cannot convert it, and posts quantity in stock units with the typed dozen and its price kept |
| No server-side product match for memo lines (the app used a substring guess) | The voice matcher runs on every line: `matched_product_id` only for one clear fit, `candidates` when several fit, nothing when none. A new product is never created by itself |
| A worked-out line total was not told apart from a written one | `total_source`: `written` or `calculated`. The screen says when the total was not written |
| Crossed-out text could be read as a value | The vision prompt marks it `~~…~~`. The extractor drops it and warns `crossed_out_text` |
| The vision model wrote tables one cell per line, so **no item row** was found in its output (measured, §4) | The prompt asks for one row per line. Bare number cells are then joined back onto the text line above, at most 3 per row (`vision.rejoin_cells`), on vision output only |
| No way to measure readers | `python -m ai_services.ocr.benchmark <folder>`: CER, WER, per-field item accuracy, time, peak memory, per engine |

## 3. CNN / CRNN / TrOCR: not implemented, and why

- **No Bengali handwriting data.** The repository has 5 printed, generated sample memos and no handwritten ones. A CRNN (CNN + BiLSTM + CTC) trained on nothing is a placeholder. The spec forbids presenting one as working.
- **TrOCR** checkpoints are trained on English handwriting (IAM). They do not read Bangla script without fine-tuning on Bangla data, which we do not have either.
- **Cost.** Either needs PyTorch, which is not installed. Faster-Whisper uses CTranslate2. It would add a few GB of dependencies and another model competing for the 4 GB RTX 3050.
- **Decision:** handwriting goes through the existing vision model, with every value it yields marked for review. The benchmark harness is the gate. A CRNN is worth training only after a labelled set exists (§5) and the harness shows the vision model failing on it.

No model was trained or fine-tuned.

## 4. Measurements

Machine: RTX 3050 Laptop (4 GB), Ollama `qwen2.5vl:3b`, Tesseract 5 `ben+eng`. Photo: `docs/samples/cash_memo_sample.png`, which is **printed and synthetic, n = 1**. These numbers say nothing about handwriting.

| Engine | Time | CER | WER | Item rows exact (3) |
|---|---|---|---|---|
| Tesseract | 0.6 s | 0.122 | 0.093 | 3/3 |
| Vision, before the row fix | 81.6–88.2 s | 0.010 | 0.037 | **0/3** |
| Vision, after the row fix | 29.9 s (model already loaded) | 0.010 | 0.037 | 3/3 |
| Production pipeline (vision only when Tesseract < 0.45) | 0.66 s | 0.122 | 0.093 | 3/3 (Tesseract was enough) |

- **Memory:** the benchmark process peaked at 54 MB RSS, and its child processes (Tesseract, ffmpeg) at 62 MB. Ollama reports `qwen2.5vl:3b` at 2.8 GB.
- **Finding: Ollama ran the vision model 100% on CPU**, with the GPU at 11 MiB used. On 2026-11-28 the logs show it loaded onto CUDA. Check with `sudo journalctl -u ollama | grep -i cuda` and `ollama ps`. The 30–88 s per page is the CPU figure.
- **Finding:** the vision model misread চিনি as চিবি. The line matcher then finds no product, and the merchant picks one. Vision reads are never treated as verified.

### 4.1 Real handwritten memos (2 photos from the shop owner, 2026-12-30)

Both photos are low resolution: 454×650 and 435×595 px.

| Memo | Reader | Result |
|---|---|---|
| S.K Traders no. 27, Bangla handwriting | Tesseract | confidence 0.42, text is garbage, so vision is used |
| | qwen2.5vl:3b, JSON mode (as shipped) | returned `...`, 0 items, 46 s |
| | qwen2.5vl:3b, plain text | repeated one invented row ("20 \| কার্টন \| 2000 \| 2000") until the token limit: **cannot read Bangla handwriting** |
| SMS Enterprise no. 1720, English handwriting, 12 rows, labelled by hand (rows add up to the written 14805) | Tesseract | confidence 0.40, garbage |
| | qwen2.5vl:3b, JSON mode (as shipped) | nothing, 329 s |
| | qwen2.5vl:3b, plain text, first try | most amounts right; invented names ("Pen") and rows 12–20; total 19805 |
| | qwen2.5vl:3b, plain text, final prompt (benchmark) | CER 0.41, WER 0.62, **1 of 12 rows fully right**, 73 s; results change between runs |

Changes made from this: plain-text vision answers (`chat_text`), a pipe-table row format, markdown and serial columns dropped, "85/-" and "85P" read as 85, repeated rows cut (`vision.read_answer`), and memo/phone numbers never read as items (`number_not_item`).

### 4.2 Row-by-row (strip) reading, chosen by the shop owner

The page is cut into strips at the rows with least ink (`vision._strips`, about five memo rows each), and each strip is enlarged to 1024 px wide and read on its own. Each fix below was measured on the SMS Enterprise memo against the hand-made label:

| Step | Item rows fully right (of 12) | Quantity | Amount |
|---|---|---|---|
| Whole page, plain text | 1 | 1 | 1 |
| Strips | 0: rows found, but the 0 before "/-" was dropped (1200/- read as 120) | 0 | 0 |
| + prompt: "copy every digit before '/-'" | 0: the extractor refused "12P." | 0 | 0 |
| + unit may end with "."; "Tin" and "Black Note Book" no longer skipped as TIN/note lines; names may contain digits ("Glue 8mm Stick"); fair scoring | **6** | 8 | 7 |

Errors left are misreads by the model: rows 1–2 mixed together, 40 read as 90, "5 Set" read as 24, and the written total 14805 read as 19809. Time: 54 s and 246 s for the same 4 strips on two runs, on CPU (Ollama said 100% CPU both times, so the difference is unexplained).

On the S.K Traders memo the printed Bangla header came out word for word. Of the handwritten Bangla rows, only three amounts were read (2880, 2088, 2200), and the rest came back as `[?]`. **Handwritten Bangla is beyond this model.**

A row whose numbers disagree is now kept, with the written amount and quantity × rate both shown (`expected_total_paisa`). Before, it was dropped. One misread digit is now a one-field fix on the review screen instead of retyping the row.

**Conclusion: the shipped 3B vision model on CPU cannot read these memos accurately.** With strips it gets half the rows of a clear English handwritten memo right, and almost nothing of Bangla handwriting. It must not be presented as reliable. Every read stays in the review screen. Accuracy needs a stronger local model or row-by-row reading (§6).

## 5. Measuring handwriting (what is needed from you)

Put real memo photos, with the shop's permission, in a folder outside git, each with a label:

```json
{"handwritten": true, "source": "shop-3/2026-12",
 "lines": ["রহমান স্টোর", "ডিম ৫ ডজন ১২০ ৬০০", "মোট ৬০০"],
 "items": [{"name": "ডিম", "quantity": 5, "unit": "ডজন", "unit_price": 120, "total": 600}]}
```

Then run `backend/.venv/bin/python -m ai_services.ocr.benchmark <folder>`. The report splits handwritten from printed. Keep every photo from one `source` in the same split if you later train a model, so the scores do not leak. About 100 labelled handwritten memos give a first honest score. A CRNN needs thousands of labelled lines.

## 6. Not done

- Strike-through detection for Tesseract reads. Only the vision reader marks crossed-out text.
- Table and column detection from image geometry, deskew of small angles, shadow removal, perspective correction. The existing intake handles rotation and contrast. The rest needs real phone photos to be tuned against.
- A side-by-side review layout tuned for wide web screens, zoom and pan, and editing the crop. The existing review screen shows the photo with the field highlight.
- Calibrated confidence. Tesseract word confidence is used as it is, and vision reads have none, so they are all reviewed.
- Multi-page handwritten photos (PDFs are multi-page already).
