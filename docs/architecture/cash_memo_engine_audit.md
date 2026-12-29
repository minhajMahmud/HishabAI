# Cash Memo OCR & Transaction Intelligence: Spec vs. System

Audit of the "AI-Powered Financial Cash Memo OCR & Transaction Intelligence Engine" spec against HishabAI as of
2026-12-22. Status words: **exists** (built and tested), **partial**, **gap** (not built), **blocked** (needs
something outside the code). The pipeline itself is described in [`invoice_scanning.md`](../../invoice_scanning.md).

Design rule kept throughout: AI reads and suggests; it never writes to the books. Every posting goes through the one
accounting engine (`backend/app/services/transactions.py`) after the merchant confirms.

## 1. OCR fields

| Field | Status | Where |
|---|---|---|
| Document number | exists | `invoice_number` |
| Transaction ID / payment reference | exists (new) | `payment_reference` (TrxID, Txn ID, Ref, Cheque no) |
| Date / time | exists / exists (new) | `invoice_date`, `invoice_time` |
| Supplier / customer name | exists | `supplier_name` (first name line) |
| Product, quantity, unit price, line total | exists | `lines[]`; unit is not a separate field (gap) |
| Subtotal, grand total | exists | `subtotal_paisa`, `total_paisa` |
| Discount, VAT/tax, shipping/other charges | exists (new) | `discount_paisa`, `tax_paisa`, `charges_paisa`; a rate ("VAT 15%") is never turned into an amount |
| Paid, due | exists | `paid_paisa`, `due_paisa` (null when not printed, never 0) |
| Previous outstanding balance | exists (new) | `previous_due_paisa`, kept apart from this memo's due |
| Payment method | exists (new) | `payment_method`: CASH, MOBILE_BANKING, BANK, CARD; null when several (`mixed_payment_methods`) |
| Notes / remarks | exists (new) | `notes` |
| Currency | exists (new) | `currency`; anything but BDT warns `foreign_currency` |
| Original text next to normalized values | exists | `raw_lines` + `regions[field].text` |

Languages: Bangla, English and Banglish work (Tesseract `ben+eng`). **Arabic, Hindi and Chinese are blocked**: their
Tesseract packs are not installed. After `sudo apt install tesseract-ocr-ara tesseract-ocr-hin tesseract-ocr-chi-sim`,
set `OCR_LANGUAGES=ben+eng+ara+hin+chi_sim`. Reading gets slower with every added language, and nothing has been
measured in those scripts.

## 2. Transaction classification

| Status | Detail |
|---|---|
| partial | `ai_services/ocr/classify.py` sorts the paper into 14 document types. `suggested_transaction` maps them to PURCHASE, SALE, EXPENSE, PAYMENT, RETURN or STOCK_IN. Ambiguous paper is `UNKNOWN`, and the merchant picks the type. |
| gap | Loan received/repaid, capital, owner withdrawal, cash/bank transfer, damage, loss, advance and refund are not detected from paper. The accounting engine has no posting type for most of them (only sale, purchase, expense, payments, stock adjustment). |
| exists | Only a purchase invoice (detected or chosen by the merchant) can be posted from a document (`ERR-OCR-016`). |

## 3. Calculation validation (reported, never silently fixed)

| Rule | Warning |
|---|---|
| Quantity × unit price = line total | `line_arithmetic_mismatch` (line left out) |
| Items sum = subtotal (or grand total − tax − charges + discount) | `lines_total_mismatch` |
| Subtotal − discount + tax + charges = grand total | `grand_total_mismatch` (new) |
| Paid + due = grand total | `due_mismatch`, or `due_includes_previous_balance` when it matches total + previous due (new) |
| Paid > total | `paid_exceeds_total`; the engine also refuses it (`ERR-TRANS-012`) |
| Several payment methods | `mixed_payment_methods` |

Discount, tax and charges are posted (migration `0008`). The purchase `total_paisa` is
items − discount + tax + charges. The supplier due and the purchase reports use that total. Stock moves by the item
lines only. The review screen shows the three amounts, filled from the memo and editable. If the merchant's total
differs from the memo's grand total, a warning appears. Only purchases may carry adjustments (`ERR-TRANS-015`).
A negative adjustment, or one that leaves no positive total, is refused (`ERR-TRANS-010`).
Shortcut: the product's purchase price stays the printed unit price. The discount or VAT is not spread across
item costs, so profit per item ignores it.

## 4. Inventory

| Item | Status |
|---|---|
| Purchase increases stock, sale decreases | exists (engine) |
| Never update stock twice | exists: transactions are idempotent by client id. Repeat sync replays return the same record (`ERR-TRANS-020` if they differ). The same supplier + invoice number is refused (`ERR-OCR-013`). |
| Insufficient stock / negative stock | exists: `ERR-TRANS-019`, `ERR-INV-015` |
| Stock adjustment with reason | exists (`ERR-INV-014`) |
| Concurrent stock updates | exists: product, party and transaction rows are locked (`with_for_update`) inside one database transaction. Not load-tested. |
| Product name matching | partial: exact or contained name only, picked only when one product fits; the merchant chooses otherwise. No fuzzy spelling match. |
| Units/conversion, variants, warehouses, batch/expiry, damaged stock, transfers | gap: the data model has one stock figure per product |
| Stock impact preview | partial: the confirmation screen shows the items and totals before saving. No separate before/after stock view. |

## 5. The 40 corner cases

| # | Case | Status | How |
|---|---|---|---|
| 1 | Missing product name | exists | not an item row; merchant adds it |
| 2 | Missing quantity | exists | row needs qty and price; review screen requires them (`ERR-OCR-009`) |
| 3 | Missing unit price | exists | `ERR-OCR-010` on review |
| 4 | Missing total | exists | `total_paisa` null, never 0 |
| 5 | Incorrect calculation | exists | warnings in §3 |
| 6 | Negative quantity | exists | never an item; engine `ERR-TRANS-008` |
| 7 | Negative amount | exists | engine `ERR-TRANS-009/010/011` |
| 8 | Zero-value transaction | exists | engine refuses zero quantity/price |
| 9 | Partial payment | exists | paid < total, due goes to the supplier ledger |
| 10 | Full credit | exists | paid 0 |
| 11 | Overpayment | exists | `paid_exceeds_total` + `ERR-TRANS-012` |
| 12 | Duplicate memo | exists | `duplicate_file`, `duplicate_invoice_number`, `ERR-OCR-013` |
| 13 | Duplicate payment reference | exists (new) | `duplicate_payment_reference` |
| 14 | Reversed payment | partial | payments are corrected by cancel + new entry; not detected from paper |
| 15 | Cancelled transaction | exists | append-only cancel keeps history |
| 16–17 | Partial / full return | gap | no return posting type |
| 18–19 | Damaged / expired goods | gap | no damaged stock, no expiry |
| 20–21 | Insufficient / negative stock | exists | `ERR-TRANS-019`, `ERR-INV-015` |
| 22 | Backdated | exists | allowed back to 2000 |
| 23 | Future-dated | exists | `ERR-TRANS-014`, `ERR-OCR-007` |
| 24 | Multiple currencies | exists (new) | `foreign_currency`; nothing converted |
| 25 | Mixed payment methods | exists (new) | `mixed_payment_methods` |
| 26 | Similar product names | partial | auto-pick only when exactly one fits |
| 27 | Several memos in one image | exists (new) | `multiple_documents` |
| 28 | Blurry / rotated image | exists | quality gate, OSD rotation |
| 29 | Handwritten corrections | partial | vision model writes unsure readings as `[a\|b]`, giving `uncertain_value`; strike-throughs are not detected |
| 30 | Tax/discount ambiguity | exists (new) | `rate_not_amount`, `grand_total_mismatch` |
| 31–32 | Supplier / product not found | exists | quick-add buttons on review |
| 33 | Existing outstanding balance | exists (new) | `previous_due_paisa`, `previous_balance_on_memo` |
| 34 | Processed twice | exists | idempotent client id + sync replay |
| 35 | Database / network failure | exists | offline save + sync; failed sync ops are retryable |
| 36 | OCR failure | exists | `ERR-OCR-005` (engine down), `ERR-OCR-004` (nothing read) |
| 37 | Invalid AI JSON | exists | `chat_json` returns nothing, so rules-only output is used; AI numbers must be printed in the document |
| 38 | Concurrent stock updates | exists | row locks (§4) |
| 39–40 | Edited / deleted after posting | exists | no edit or delete: cancel + correct, both kept in history (`ERR-TRANS-018`) |

## 6. Confidence and review

| Item | Status |
|---|---|
| Field-level confidence | exists (new): `field_confidence` per field and per item line, from the OCR line it was read from. Null for native PDF text (exact) and vision-AI reads (no score). |
| Low-confidence fields need review | exists (new): below 0.60 the field is listed in `review_fields` and warned `low_confidence_field`; the app marks it ⚠ |
| Original document, extracted data, highlight, calculation checks, final approval | exists (review screen, source-box highlight, warnings, confirm) |
| Suggested corrections | partial: voice/typed explanation conflicts; no automatic correction (by design) |

## 7. Output

`POST /api/v1/invoices` returns `InvoiceOut` (see `docs/api/api_reference.md`) with metadata, document type,
suggested transaction, party, items, all amounts, payment details, previous balance, confidence, warnings and status.
Stock movement instructions are not returned separately: the confirmed purchase is the stock movement.

## 8. Tests

`backend/app/tests/test_memo_rules.py` (new) covers §1, §3 and cases 6, 13, 24, 25, 27, 30 and 33, plus field confidence.
`test_invoice_rules.py`, `test_document_intelligence.py` and `test_bookkeeping.py` cover the rest, and `test_sync.py`
covers replay and retry.
**Not covered:** a real concurrent load test, and OCR accuracy on real memos. OCR accuracy is not transaction accuracy,
so every read stays unverified until the merchant confirms it.

## 9. Decisions needed

1. Done: discount, tax and charges are stored on purchases (migration `0008`).
2. Add return, damage, loan, capital, withdrawal and transfer posting types (engine change).
3. Install the Arabic, Hindi and Chinese OCR packs (root).
4. Units, variants, warehouses, batch and expiry (data model change).
