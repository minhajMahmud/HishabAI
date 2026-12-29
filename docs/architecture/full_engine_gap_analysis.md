# Full Financial, OCR & Inventory Engine: Gap Analysis and Plan

Phase 1 deliverable for the "Complete AI-Powered Financial Transaction, OCR & Inventory Management System" spec,
written 2026-12-22 from the code on `master`. Nothing in this document is built yet unless marked **exists**.

Project rules that shape the plan: reuse what works, no rewrites, additive migrations only, no records deleted, and
one accounting engine (`backend/app/services/transactions.py`) that every entry route uses.

---

## 1. What exists today

| Area | Exists | Where |
|---|---|---|
| Stack | FastAPI + SQLAlchemy + Alembic (SQLite dev, PostgreSQL in Docker); Flutter app (Android, iOS, web, desktop) with offline SQLite and an outbox sync | `backend/`, `frontend/flutter_app/` |
| Transactions | `sale`, `purchase`, `expense`; many items; decimal quantity; integer paisa money; paid/due; payment method (CASH, BANK, MOBILE_BANKING, OTHER) | `models/business.py: Transaction, TransactionItem` |
| Purchase adjustments | discount, tax, charges on purchases; total = items − discount + tax + charges | migration `0008` |
| Lifecycle | `CONFIRMED` / `CANCELLED`; cancel reverses stock and ledger; correct = cancel + linked new entry (`corrects_id`); no edit or delete | `transactions.cancel/correct` |
| Idempotency | client UUID per record; replay returns the same record; outbox sync replays safely | `transactions.create`, `services/sync.py` |
| Payments | customer receipt / supplier payment against a party balance, with method, reference and note; overpaying a balance is refused | `Payment` |
| Party balances | append-only `LedgerEntry` per customer/supplier (opening, transaction, payment, adjustment, cancellation); balance = sum | `LedgerEntry`, `services/ledger.py` |
| Inventory | `InventoryMovement` history; stock = sum of movements; opening stock; stock adjustment with reason; no negative stock; stock check before sale; row locks | `services/inventory.py` |
| Price history | `PriceHistory` per product | |
| Reports | dashboard, P&L, cash-flow estimate, sales, expenses, purchases, inventory, customer dues, supplier outstanding | `services/reports.py` |
| Security | JWT sessions with idle timeout; roles owner / worker / admin / customer; granular worker permissions on every endpoint and sync op; shop isolation; audit log | `core/`, `ADR-010` |
| OCR | images + PDF, quality gate, rotation, Tesseract `ben+eng`, local vision fallback, field extraction with grounding, classification, regions, per-field confidence, duplicates, voice explanation, human review, confirm | `ai_services/ocr`, `services/invoices.py` |
| Voice | local Whisper (Bangla fine-tune) to a draft that needs review | `ai_services/transcription`, `transaction_parser` |

---

## 2. What is missing (by spec section)

| § | Missing | Size |
|---|---|---|
| 3A/B | Sales and purchase **returns** (full/partial, linked to the original, quantity limits); item-level discount; discount/tax on sales; advance and installment sales | M |
| 3C | **Income** transactions with categories | S |
| 3D | Configurable expense/income **categories** (today expense category is free text) | S |
| 3E | **Several payments per transaction**, payment reversal, refunds, customer advance/credit balance, allocating one payment across several invoices | L |
| 3F, 15 | **Money accounts** (several cash, bank and wallet accounts) and **transfers** between them that touch no revenue/expense | M |
| 3G | Capital, owner withdrawal, loan received/repaid, interest, damage/loss/theft/expiry as kinds | M |
| 4 | Transaction number (human sequence), branch/location, attachments on any transaction, `updated_by`/`approved_by`/`posted_by` | S–M |
| 6 | **Multi-currency** and exchange rates; configurable payment methods with required fields and verification | L |
| 7 | **Units and conversion** (1 box = 12 pcs); warehouses and warehouse stock; batch/expiry/serial; damaged stock bucket; FIFO / weighted-average **costing**; aliases, SKU and barcode matching | XL |
| 11 | **Double-entry journal** (chart of accounts, journal entries and lines, debit = credit), trial balance, balance sheet, accounting periods and closing | XL |
| 12 | **Draft → pending approval → approved → posted** workflow, approval levels; payment status separate from approval status | L |
| 13 | Refunds and store credit; partial reversals with limits | M |
| 14 | General ledger, trial balance, balance sheet, cash book, tax report, transfers and returns reports; **CSV / Excel / PDF export** (deferred as GAP-12) | M (CSV) / M+deps (Excel, PDF) |
| 16 | Configurable custom roles (today fixed roles + granular worker permissions) | M |
| 21 | **Reconciliation tool** (ledger vs. balances, stock vs. movements, totals vs. items) | S |

---

## 3. Database changes (all additive; nothing dropped or rewritten)

| Change | Tables |
|---|---|
| Returns | `transactions.kind` += `sale_return`, `purchase_return`; `transactions.returns_id` (FK to the original) |
| Income | `kind` += `income`; `categories` table (kind, name, active) replacing free-text only for new rows |
| Money accounts | `money_accounts` (cash/bank/wallet, opening balance); `account_movements` (append-only, like stock movements); `payments.account_id`, `transactions.account_id` |
| Transfers, capital, loans | `kind` += `transfer`, `capital`, `withdrawal`, `loan_in`, `loan_out` (no items, no revenue) |
| Several payments | `transaction_payments` (transaction, amount, method, account, reference, status); existing `paid_paisa` stays as the sum, so reports do not break |
| Units | `product_units` (product, unit, factor to base unit); `transaction_items.unit` + `base_quantity` |
| Double-entry | `accounts` (chart), `journal_entries`, `journal_lines` (debit/credit, CHECK sum = 0 enforced in the posting service). Generated **from** each posting inside the same database transaction, so the existing engine stays the single source |
| Approval | `transactions.status` += `DRAFT`, `PENDING_APPROVAL`; `approvals` (who, when, decision, reason) |
| Currency | `currencies`, `exchange_rates`; `transactions.currency`, `rate_to_base` |
| Warehouses, batches, costing | `warehouses`, `inventory_movements.warehouse_id`, `stock_batches`; costing policy per shop |

## 4. API changes

New: `POST /transactions/{id}/return`, `GET/POST /categories`, `GET/POST /accounts` + `POST /transfers`,
`POST /transactions/{id}/payments`, `POST /payments/{id}/reverse`, `GET /journal`, `GET /reports/trial-balance`,
`GET /reports/{type}?format=csv`, `GET /reconciliation`, `POST /transactions/{id}/approve`, `GET/POST /units`.
Existing endpoints keep their shape; new fields are optional with today's behaviour as the default.

## 5. Frontend changes

Return flow from a transaction's detail page; income entry; account picker in the payment section and a transfer
screen; several payments on the confirmation screen; unit picker per line; ledger, trial-balance and reconciliation
screens; an export button on report screens; an approvals list. All of them reuse the existing `Hx*` components and
the offline outbox (each new operation gets a sync op type).

## 6. Implementation sequence (small, verifiable stages)

Ordered by money correctness for a small shop first; each stage ships with migration, backend, app, tests.

| Stage | Content | Why first |
|---|---|---|
| 1 | **Returns** (sale/purchase, partial, linked, limits, stock + ledger reversal) | common daily need; reuses cancel logic |
| 2 | **Money accounts + transfers + capital/withdrawal/loans + income & categories** | cash vs. bank balances are wrong without it |
| 3 | **Several payments per transaction**, payment reversal, customer advance | split payments are refused today |
| 4 | **Double-entry journal** generated from postings, trial balance, **reconciliation tool** | proves stages 1–3 balance |
| 5 | **CSV export** (stdlib) for every report; PDF/Excel after a dependency decision | GAP-12 |
| 6 | **Units and conversion** | box/dozen buying is common |
| 7 | Approval workflow | needed only for shops with staff |
| 8 | Multi-currency, warehouses, batches/expiry, FIFO/WAC, custom roles | larger model changes; on demand |

## 7. Testing strategy

Per stage: engine unit tests (formulas, limits), API tests (permissions, idempotent replay, shop isolation),
sync replay tests, a migration test on a copy of a real database, and the reconciliation checks (§21) run after every
test that posts. Concurrency is tested on PostgreSQL in Docker (SQLite serializes writes and proves nothing).
OCR keeps its own fixture tests; OCR accuracy is never treated as transaction accuracy.

## 8. Decisions

Answered on 2026-12-22:

1. Order: start with stage 1 (returns). **Done**: see `POST /transactions/{id}/return` in `docs/api/api_reference.md`,
   migration 0009, `backend/app/tests/test_returns.py`, `frontend/flutter_app/test/features/returns_test.dart`.
2. Double-entry (stage 4): a journal **derived** from postings. The existing engine stays the source of truth.
3. Export (stage 5): CSV, Excel and PDF. Each new package needs an ADR.

Still open:

4. Multi-currency, warehouses, batches and approvals: needed now, or only when a shop needs them?
5. Returns of damaged goods: today a sale return always puts the items back in stock. A "do not restock" option is
   not built yet.
