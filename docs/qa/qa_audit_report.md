# QA Audit Report: OCR, Transactions, Ledger and Inventory

Date: 2026-12-22. Branch: `master` (uncommitted working tree). Every test ran on isolated databases: in-memory
SQLite per test, plus throw-away SQLite files in a scratch folder for the concurrency and migration checks. No
production data was touched. No payment gateway exists in the system, so no real payment could be started.

Verified means a test ran and passed. Everything else is marked as not tested, blocked or not built.

## A. Project inspection

**Architecture**
- **Backend:** FastAPI, SQLAlchemy and Alembic, under `backend/app`.
  - Money is integer paisa.
  - Party balances come from an append-only `ledger_entries` table.
  - Stock is the sum of `inventory_movements` and is never written directly.
  - Records are never deleted: cancellation, correction and return append reversing rows.
  - Every request runs in one database transaction.
- **Database:** PostgreSQL is the production target (`docker-compose.yml`). The LAN mode
  (`scripts/start-lan.sh`) and all tests use SQLite.
- **Frontend:** Flutter (`frontend/flutter_app`), offline-first. It keeps its own sqflite store and an outbox that
  syncs through `POST /sync/operations`; the server re-validates every synced operation.
- **OCR and AI:** everything runs locally (`ai_services/`).
  - Text reading: Tesseract (ben+eng) and poppler for PDFs.
  - Document type: deterministic keyword classifier (`ocr/classify.py`).
  - Field extraction: regex rules (`ocr/tesseract.py`), with an optional local LLM or vision model (Ollama).
  - Model output is only accepted when its numbers also appear in the OCR text.
  - Nothing is posted automatically. The merchant confirms every OCR draft.

**What exists**

| Area | Built | Not built |
|---|---|---|
| Transactions | sale, purchase, expense; cancel; correct; sales and purchase returns (full or partial) | income, loans, instalments, transfers, approval workflow, archive |
| Payments | customer collection, supplier payment, due adjustment (owner only) | advance payments or credit balances, refunds outside a return, payment allocation to a specific invoice |
| Purchase memo maths | discount, VAT and charges as fixed amounts (memo level) | line-level discounts, percentage discounts, tax-inclusive pricing, several tax rates |
| Inventory | opening stock, stock-in, stock-out, adjustment, returns | warehouses, stock transfer, reserved stock, units of measure and conversion, batches, serial numbers, expiry |
| Accounting | party ledgers, cash balance, profit and loss, reports | double-entry journal, trial balance, balance sheet, bank accounts, reconciliation |
| Export | none | CSV, Excel and PDF |
| Documents | invoice or cash memo, quotation or estimate or proforma, purchase or sales order, delivery challan, credit or debit note, return document, bank statement, mobile wallet statement, payment receipt, utility bill | vouchers, salary slips, deposit and withdrawal slips, loan papers, stock transfer and adjustment papers (all classify as UNKNOWN, and the merchant picks the purpose) |

Only a purchase invoice can be posted from OCR (as a purchase). Every other document type is shown as information
and is not booked.

**Testing tools**
- Backend: pytest with FastAPI `TestClient`. OCR output is replaced by a deterministic `fake_ocr`.
- Real Tesseract tests run when the tools are installed.
- Live-model tests only run with `RUN_MODEL_TESTS=1`.
- Frontend: `flutter test`, including widget tests, calculator unit tests and sqflite through FFI.

## B. Test summary

| Suite | Tests | Passed | Failed | Skipped |
|---|---|---|---|---|
| Backend, all (`backend/app/tests`) | 232 | 231 | 0 | 1 (needs a live Ollama model) |
| of which: new audit suite `test_qa_audit.py` | 39 | 39 | 0 | 0 |
| of which: new OCR rules in `test_memo_rules.py` | 5 | 5 | 0 | 0 |
| Frontend (`flutter test`, run during the returns stage, no Flutter code changed since) | 112 | 100 | 0 | 12 (golden snapshots, and contract tests that need a running backend) |
| OCR probe script: 37 document samples plus 18 extraction samples | 55 | see section E | | |

**What the audit suite covers**

| Area | Checks |
|---|---|
| Calculations | partial payment does not change stock-out (100 − 5 = 95 even with 20 % paid); half-up rounding of fractional quantities; combined stock check when one product is on two lines; negative, zero, wrong-type and huge values; overpayment; future dates |
| Lifecycle | cancelling twice reverses once; correction nets out; cancel refused after the due was collected; purchase cancel refused after the stock was sold; repeated submission; replay with a different amount or different items |
| Tenancy and permissions | another shop reading, cancelling, returning, paying, adjusting, using a product or reusing an id; a worker without permission trying to cancel, refund, adjust or read profit and loss; missing, forged and expired tokens; injection strings |
| Uploads | an `.exe` renamed to `.jpg`, an SVG, an empty file, an 11 MB file; the same invoice number from two different suppliers |
| Reports | local-day boundaries (Asia/Dhaka at 23:30 and 00:10); cancelled records left out; bad date ranges |
| Sync | a batch from another shop trying to cancel, return, pay, overwrite a customer or product, or adjust stock |
| Audit trail | create, return, payment and due adjustment |
| Randomized invariant | 150 random sales, purchases, collections, supplier payments, cancellations and returns (fixed seed). Afterwards, stock, every customer due, every supplier balance and the cash balance must equal what the transaction history implies, and none may be negative |
| Concurrency | 2 sales of the last unit and 2 collections of the whole due, all at the same time, on a file SQLite database |

**Blocked or not executed**
- **PostgreSQL concurrency:** Docker is not running on this machine. Row locks (`SELECT … FOR UPDATE`) were not
  exercised on PostgreSQL.
- **Real OCR and AI model quality:** needs Ollama and a set of real scanned documents. No real documents were used,
  so accuracy against real paper is not measured.
- **Handwriting, blur, rotation and lighting on real images:** the existing image tests use synthetic images; no new
  image set was built.
- **CSV, Excel and PDF export, balance sheet, trial balance, journal, warehouses and units:** not built, so they
  could not be tested.
- **Performance and load:** not measured beyond 40 parallel LAN requests (earlier stage) and the concurrency test.
- **Frontend end-to-end in a browser:** not run in this audit.

## C. Bug report

### QA-001: Concurrent sales oversell stock on SQLite (LAN mode)
- **Module:** database session (`backend/app/database/session.py`)
- **Severity:** Critical
- **Steps to reproduce:**
  1. Run the backend on a SQLite file (this is what `start-lan.sh` does with `dev.db`).
  2. Create a product with stock 1.
  3. Send 4 sale requests for 1 unit at the same moment.
- **Expected:** one sale succeeds; three fail with ERR-TRANS-019; stock is 0.
- **Actual:** all 4 succeeded and stock went to −3, in 15 of 15 rounds. The same race lets two collections of the
  same due both succeed.
- **Root cause:** SQLite ignores `SELECT … FOR UPDATE`, and the Python SQLite driver opens a transaction only at the
  first write. Two requests both read stock 1, both pass the check, then both write.
- **Fix (applied):** on SQLite every transaction starts with `BEGIN IMMEDIATE`, which takes the write lock at once,
  with a 30 s busy timeout. Requests now run one after another. PostgreSQL is unchanged.
- **After the fix:** 0 of 15 rounds oversold.
- **Regression test:** `test_concurrent_sales_of_the_last_unit_sell_it_once`. It fails without the fix
  (`[201, 409, 201, 201]`) and passes with it.

### QA-002: SQLite foreign keys were not enforced outside the tests
- **Module:** database session
- **Severity:** Medium
- **Steps:** run the backend on `dev.db` and write a row that points to an id that does not exist.
- **Expected:** refused, as in the tests.
- **Actual:** accepted. Only the test engine turned on `PRAGMA foreign_keys`.
- **Fix (applied):** the production SQLite engine turns on `PRAGMA foreign_keys=ON`, in the same place as QA-001.
- **Regression:** the whole suite runs with foreign keys on. The fix only affects new writes; existing rows are not
  checked.

### QA-003: Huge amounts crash the API with HTTP 500
- **Module:** request schemas and transaction validation
- **Severity:** High
- **Steps:** post a purchase with quantity 99 999 999 999 and unit price 10¹⁵ paisa. The same happens with
  `amount_paisa` or `opening_due_paisa` of 10¹⁹.
- **Expected:** a clean 4xx error, and no change to data.
- **Actual:** `OverflowError: Python int too large to convert to SQLite INTEGER` and HTTP 500. On PostgreSQL the
  64-bit `BIGINT` column would fail the same way.
- **Root cause:** money inputs had no upper bound, and quantity × price was never capped.
- **Fix (applied):**
  - New `Money` type for every money input: at most ±10¹³ paisa (100 billion taka), otherwise HTTP 422.
  - The transaction total is capped at the same limit (ERR-TRANS-010).
- **Regression tests:** `test_huge_amounts_are_refused_cleanly` (3 cases) and
  `test_huge_payment_opening_due_and_adjustment_are_refused_cleanly`.

### QA-004: A replay with the same id and total but different items was accepted as a duplicate
- **Module:** `services/transactions.py` (`_same`)
- **Severity:** Medium
- **Steps:**
  1. Post a sale `{id: X, items: [1 × 100]}`.
  2. Post again with `{id: X, items: [2 × 50]}`.
- **Expected:** 409 ERR-TRANS-020, because this is a different transaction.
- **Actual:** 200 "duplicate", so the second content was silently dropped and the client believed it was saved.
- **Root cause:** the duplicate comparison looked at kind, party, total and paid, but not at the items.
- **Fix (applied):** the comparison now includes the sorted (product, quantity, price) lines. A device that replays
  identical data still gets 200.
- **Regression test:** `test_duplicate_submission_and_conflicting_replay`.

### QA-005: Item lines written as "qty x price = total" were dropped without notice
- **Module:** `ai_services/ocr/tesseract.py` (`_ITEM`)
- **Severity:** Medium
- **Steps:** extract fields from a memo that has the line `Rice 2 x 60 = 120`, or the Bangla `চাল ২ x ৬০ = ১২০`.
- **Expected:** one line: quantity 2, price 60, total 120.
- **Actual:** no line items, and no warning.
- **Root cause:** the item pattern accepted `x` between quantity and price, but not `=` before the line total.
- **Fix (applied):** an optional `=` is allowed before the line total, which must still follow a separator. The
  arithmetic check is unchanged, so `2 x 60 = 130` is still kept out with `line_arithmetic_mismatch`.
- **Regression tests:** `test_handwritten_qty_times_price_equals_total_is_read` (4 cases) and
  `test_wrong_line_arithmetic_is_kept_out_not_guessed`.

### Open findings (not fixed: they need a product decision or a new feature)

| ID | Severity | Finding |
|---|---|---|
| QA-006 | Medium | Dates written in words (`5 Nov 2026`) are not read. The date is left empty, never guessed, so the merchant types it. |
| QA-007 | Low | "Due Collection Receipt" classifies as UNKNOWN, not PAYMENT_RECEIPT. Safe, because nothing is posted from it, but the merchant has to pick the type. |
| QA-008 | Medium | A sale that was fully collected through a later payment cannot be cancelled (ERR-TRANS-018): the reversal would make the balance negative. This is consistent and safe, but the only path left is a return with a refund. |
| QA-009 | Medium | The offline app works out a return's value with floating-point maths. On a .5 rounding tie it can be 1 paisa away from the server. The server's value replaces it at the next sync. Marked in the code. |
| QA-010 | Low | A sale return always puts the items back in stock. There is no "damaged, do not restock" option. |
| QA-011 | Info | With QA-001 fixed, SQLite runs one request at a time. That is fine for one shop on a LAN, but PostgreSQL is needed for heavier use. |

## D. Financial integrity report

| Check | Result | Evidence |
|---|---|---|
| Customer balances equal opening + sales due − returns − collections ± adjustments | Verified | randomized invariant (150 operations), returns tests, bookkeeping tests |
| Supplier balances equal purchases due − purchase returns − payments | Verified | randomized invariant, purchase adjustments and returns tests |
| No balance ever below zero | Verified | collections, cancels and returns that would cross zero are refused (409); invariant asserts ≥ 0 |
| Cash balance equals opening + cash in − cash out (sale refunds out, supplier refunds in) | Verified | invariant compares the dashboard with the history |
| Stock equals opening + Σ movements, and never goes negative | Verified for a single user. Verified for concurrent users on SQLite after the QA-001 fix. Not tested on PostgreSQL | invariant, concurrency test |
| Stock posted exactly once per transaction (replay, sync replay, double cancel) | Verified | duplicate, cancel-twice and sync replay tests |
| Cancellation, correction and return leave correct balances and stock | Verified | lifecycle tests |
| Every create, cancel, return, payment and adjustment is audited | Verified | `test_money_changes_are_audited` |
| Debit = credit, journal, trial balance, balance sheet | Not applicable: there is no double-entry journal (planned as stage 4, derived from postings) | |
| Bank balance | Not applicable: there are no bank accounts. Bank and mobile payments are recorded but not tracked as balances | |
| All-or-nothing posting | Verified for refused requests: a failed check leaves no partial rows (stock and due unchanged in every negative test) | |

**Remaining duplicate-posting risk**
- The same physical invoice posted twice under two different supplier records is not caught: the duplicate check uses
  supplier + invoice number.
- An identical image is flagged at upload (file hash) but not blocked. That is by design: the merchant decides.

## E. OCR and AI quality report

These checks use synthetic text through the deterministic rules. They are not an accuracy measurement on real
paper (blocked, see B).

**Classification (37 samples)**
- 26 samples have a defined expected type, and 25 of them are correct. The miss is "Due Collection Receipt" (QA-007).
- That includes Bangla challan, quotation and money receipt; a memo paid by bKash with a TrxID (stays an invoice);
  and quotation + bill (the specific type wins).
- The remaining 11 types have no rule (vouchers, slips, loans, stock papers). All of them returned UNKNOWN with
  confidence 0, which is the intended "never guess" behaviour.

**Extraction (18 samples)**
- Correct:
  - Bangla digits (total, paid, due);
  - thousand separators (`1,250.50`);
  - `dd/mm/yyyy` and ISO dates;
  - subtotal, discount, total, paid and due together;
  - previous due kept apart from this memo (with a warning).
- Correctly flagged, not booked:
  - a total that does not match the lines (`lines_total_mismatch`);
  - VAT given only as a percentage (`rate_not_amount`);
  - US dollars (`foreign_currency`);
  - wrong line arithmetic (`line_arithmetic_mismatch`).
- Missing values stay empty: missing total, and dates in words (QA-006).

**Confidence and manual review**
- Each field gets a confidence from its OCR region. Fields below 0.60 are listed in `review_fields` and shown with a
  warning sign in the app.
- The confirm step refuses ERR-OCR-013 (duplicate invoice), ERR-OCR-016 (not a purchase invoice) and
  ERR-TRANS-018 cases.

**Wrong assumptions found:** none in the current rules. The model fallback only keeps numbers that appear in the OCR
text, but its calibration on real documents is unmeasured.

## F. Final recommendation

**Production readiness**
- Ready for supervised single-shop use on a LAN after the fixes above. The core money paths (sales, purchases,
  collections, cancellations, returns) passed every integrity check.
- Not ready as a complete accounting system: there is no double-entry journal, balance sheet, bank accounts or
  export.

**Critical blockers (now fixed):** QA-001 (oversell under concurrent use on SQLite).

**High priority**
1. Run the concurrency test against PostgreSQL before any PostgreSQL deployment.
2. Build a real-document OCR evaluation set (anonymised, synthetic or consented papers) with expected fields, and
   measure accuracy and confidence calibration.
3. Commit the fixes for QA-001 to QA-005 together with their tests.

**Medium priority**
- QA-006 (dates in words).
- QA-008 (a refund path for fully collected sales).
- A "do not restock" option for damaged returns.
- Duplicate detection that also uses amount + date + items across supplier records, as a warning only.

**Low priority**
- More classifier phrases (due collection, refund, voucher types).
- Exports, then the journal and trial balance as planned (stages 4–5).
