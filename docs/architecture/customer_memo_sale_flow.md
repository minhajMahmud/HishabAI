# Customer Cash Memo → Sale: OCR Flow Design

Status: **built** on 2026-12-22 (uncommitted). Section 10 lists where the build differs from this design.
Date: 2026-12-22.

## 1. Goal

A shop writes or prints a cash memo for its customer and keeps the carbon copy. The merchant scans that copy, checks
the draft and saves it, and the system books it as a **sale**:
- stock goes out;
- the paid part goes to cash, bank or mobile;
- the unpaid part goes to the customer's khata.

Today only the other direction works: a memo **from a supplier** is booked as a purchase.

## 2. What exists today

| Step | Supplier memo (purchase) | Customer memo (sale) |
|---|---|---|
| Upload, quality check, OCR | Works | Works (same code) |
| Document type | `PURCHASE_INVOICE` | `SALES_INVOICE` when the shop's own name is in the first 4 lines (`ai_services/ocr/classify.py`) |
| Party read from the memo | Header name becomes `supplier_name` | **Not read.** The header is the shop itself, and the buyer line (`ক্রেতা: …`) is ignored |
| Verification screen | Supplier picker, purchase draft | **None.** It always builds a purchase draft |
| Confirm (`POST /invoices/{id}/confirm`) | Books a purchase | **Refused:** kind must be purchase (ERR-OCR-011), type must be `PURCHASE_INVOICE` (ERR-OCR-016), and the `purchases` permission is required |
| Discount, VAT, charges | Allowed on purchases | **Refused on sales** (ERR-TRANS-015 in `transactions._validate`) |
| Duplicate memo number | Blocked per supplier (ERR-OCR-013) | No rule |

Everything else a sale needs already exists and will be reused unchanged:
- the stock check (ERR-TRANS-019);
- "credit sale needs a customer" (ERR-TRANS-004);
- the customer ledger;
- returns, cancel and correct;
- reports, the dashboard and sync.

## 3. Worked example

The carbon copy the shop keeps, using the same layout as `docs/samples/cash_memo_sample.png` but with the shop's own
name on top:

```
রহিম স্টোর                         ← this shop: makes it a SALES_INVOICE
চকবাজার, নোয়াখালী · মোবাইল: 01712-345678
ক্যাশ মেমো
মেমো নং: 2207            তারিখ: 21/12/2026
ক্রেতা: করিম মিয়া        মোবাইল: 01811-556677     ← the customer
চাল    10   70   700
তেল     5  180   900
চিনি    3  130   390
সাব টোটাল  1990
ছাড়          40
সর্বমোট     1950
জমা (নগদ)  1000
বাকি         950
পূর্বের বাকি  300    ← older balance: shown, never posted
```

Result after the merchant confirms:

| Effect | Value |
|---|---|
| Transaction | `kind: sale`, `source: ocr`, `customer_id` = করিম মিয়া, `discount_paisa` 4000, `total_paisa` 195000, `paid_paisa` 100000, `due_paisa` 95000, `payment_method` CASH |
| Stock | চাল −10, তেল −5, চিনি −3 |
| Customer khata | +950 taka (the old 300 is already in the khata, so it is **not** added again) |
| Cash | +1000 taka |
| Revenue (profit and loss) | 1950 taka (net of the discount); cost of goods at each product's purchase price |
| Invoice record | `CONFIRMED`, linked to the sale, number 2207 kept for duplicate checks |

## 4. The flow, step by step

### 4.1 Capture
No change. Camera, gallery or PDF; quality gate; rotation; regions; optional voice note.

### 4.2 Classify
- The rule is unchanged: the shop's own name in the header means `SALES_INVOICE`.
- **New:** a buyer label (`ক্রেতা`, `ক্রেতার নাম`, `Customer`, `Buyer`, `Sold to`, `Bill to`, `জনাব`) also counts as
  evidence for `SALES_INVOICE`. Many memo pads print only a logo, or a name spelled differently from the shop
  profile.
- When the header names another business **and** the memo has a buyer that is not this shop, the paper is someone
  else's sale. The type stays `PURCHASE_INVOICE`.
- When the signals contradict each other, the answer is `UNKNOWN` and the merchant picks the type. The system never
  guesses.
- The merchant can always change the type on the verification screen. Their choice is what gets posted.

### 4.3 Extract (`ai_services/ocr/tesseract.py`)
New fields, additive (the purchase fields stay as they are):

| Field | Read from | Rule |
|---|---|---|
| `customer_name` | `ক্রেতা: …`, `Customer: …`, `Name: …`, `Bill to: …` | Text after the label, with any phone number on the same line cut off. Empty if no label. Never taken from the header |
| `customer_phone` | A Bangladeshi mobile number on the buyer line or the line below it | Used for matching only. A number in the header belongs to the shop and is ignored |
| `issuer_name` | Header (today's `supplier_name` logic) | For a sale, this is the shop itself. Kept for the "is this ours?" check |

These fields already exist and keep their meaning:
- lines;
- subtotal, discount, VAT, charges, grand total;
- paid, due;
- payment method and reference;
- previous due;
- date and time;
- memo number;
- warnings.

The optional local model may propose `customer_name`. As with every model answer, it is kept only if the text appears
in the OCR lines.

### 4.4 Draft (`suggested_transaction: SALE`)
The server returns the extraction, and the app builds a **sale** draft when the document type is `SALES_INVOICE`.

### 4.5 Verify (Flutter: `invoice_verification_screen.dart`)

Two modes on the same screen, chosen by the document type:

| Part | Purchase mode (today) | Sale mode (new) |
|---|---|---|
| Party | Supplier picker; "+ add supplier" | Customer picker, plus a **Walk-in (no customer)** option; "+ add customer" (name and phone from the memo) |
| Party match | Pick only if exactly one active supplier matches | Pick only if exactly one active customer matches the name, **or** the phone matches exactly. Two "Karim"s means no pick, and the merchant chooses |
| Lines | Product, quantity, unit price; optional new selling price | Product, quantity, unit price (**the memo's price, which is what the customer was charged**). No "new selling price" field |
| Stock | Not checked (stock comes in) | Shows the stock left next to each line, and warns before saving if a line is above stock |
| Money | Discount, VAT, charges; paid prefilled only if printed | Same fields and the same rule |
| Previous due | Warning | Shows "Memo says old balance 300; khata says X". It is never posted. If the two differ, the merchant gets a warning, nothing more |
| Labels | "Purchase", "Supplier" | "Sale", "Customer", "Memo no." |

The save button stays blocked until all of these hold:
- a product is chosen for every line;
- the quantity is above 0;
- the total is above 0;
- paid ≤ total;
- there is a customer, or the sale is fully paid (walk-in);
- the document type is `SALES_INVOICE`.

### 4.6 Confirm (`POST /invoices/{id}/confirm`)
The same endpoint, with a `kind` taken from the draft:

| Check | Purchase | Sale |
|---|---|---|
| `transaction.kind` | `purchase` | `sale` |
| Document type (the merchant's choice, or the detected one) | must be `PURCHASE_INVOICE` | must be `SALES_INVOICE` (otherwise ERR-OCR-016) |
| Permission | `purchases` | `sales` |
| Party | supplier required | customer required when due > 0 (ERR-TRANS-004) |
| Duplicate memo number | blocked when the same supplier and number are already confirmed (ERR-OCR-013) | blocked when the same number is already confirmed as **a sale of this shop** (ERR-OCR-013). The shop's own numbering is unique, so there is no party in the key |
| Posting | `transactions.create(kind=purchase)` | `transactions.create(kind=sale)`: same transaction, stock check and ledger as a manual sale |

A repeated confirm with the same transaction id returns the first result, as today. Offline confirmation is not
offered (same as purchases): OCR needs the server.

### 4.7 After saving
- The sale appears everywhere a manual sale does: history, customer khata, reports, dashboard and sync.
- It can be cancelled, corrected or returned like any other sale.

## 5. Engine change: discount, VAT and charges on sales

A customer memo often gives a discount (`ছাড়`). Today the engine refuses adjustments on sales.

**Proposal:** allow the same three fields on sales, with the same formula:

```
total = Σ line totals − discount + tax + charges
due   = total − paid
```

- **Database:** no migration. The columns already exist on every transaction.
- **Revenue:** uses the sale total, so the discount lowers revenue and VAT or charges raise it.
  - shortcut: VAT is counted as revenue until a tax ledger exists (the double-entry stage).
- **Returns:** already prorate by `total ÷ items total`, so a return of a discounted sale gives back the discounted
  value.
- **Manual sale screen:** gets the same three fields, so manual, voice and OCR sales follow one rule.
- **Offline app:** `TransactionDraft.totalPaisa` already uses this formula; only the purchase-only validation is
  lifted.

## 6. Corner cases

| # | Case | Behaviour |
|---|---|---|
| 1 | Memo has no buyer name, and is fully paid | Walk-in sale |
| 2 | No buyer name, partly paid | Save blocked until a customer is chosen (ERR-TRANS-004) |
| 3 | Buyer name matches two customers | No auto-pick; the merchant chooses. Names are never merged |
| 4 | Buyer name matches none | "+ add customer" prefilled with the name and phone; only after the merchant taps it |
| 5 | Phone matches a customer but the name differs | Suggest that customer, marked "check this"; no auto-pick |
| 6 | A line's product is not in the shop | Line flagged; the merchant picks a product or adds it. Never auto-created |
| 7 | Not enough stock for a line | Warning on the screen. The server refuses with ERR-TRANS-019; the merchant fixes the stock or the quantity |
| 8 | Memo price ≠ product's selling price | Memo price is booked (it is what was charged). The product's selling price is not changed |
| 9 | "Previous due" printed on the memo | Never added. Shown next to the khata balance |
| 10 | Grand total ≠ items − discount + VAT + charges | Warning `grand_total_mismatch`; the merchant corrects the fields. Nothing is "fixed" silently |
| 11 | VAT given only as % | `rate_not_amount`. VAT stays empty until the merchant types the amount |
| 12 | Same memo scanned twice | Upload warns (`duplicate_file`, `duplicate_invoice_number`); confirm refuses a second sale with the same number (ERR-OCR-013) |
| 13 | Same memo number on a cancelled sale | Allowed again (cancelled records do not count), as for purchases |
| 14 | Memo is from another shop (a purchase) but the merchant chose "Sale" | Allowed only when the merchant sets the type to `SALES_INVOICE` explicitly; the choice is audited |
| 15 | Paid amount not printed | Paid stays empty (0), never assumed "paid in full" |
| 16 | Paid by bKash with TrxID | `payment_method: MOBILE_BANKING`, reference kept; a repeated TrxID warns `duplicate_payment_reference` |
| 17 | Foreign currency | `foreign_currency` warning; saving is blocked until amounts are in taka |
| 18 | Handwritten carbon copy, low confidence | Fields below 0.60 marked ⚠ for review; nothing is posted without the merchant |
| 19 | Worker with `sales` but not `purchases` | Can confirm customer memos, not supplier memos |
| 20 | Expense, quotation, delivery challan | Unchanged: never posted from OCR |

## 7. Changes by layer

| Layer | File | Change |
|---|---|---|
| OCR rules | `ai_services/ocr/tesseract.py` | Buyer label pattern; `customer_name` and `customer_phone`; skip the buyer line in item parsing |
| Classifier | `ai_services/ocr/classify.py` | Buyer label as `SALES_INVOICE` evidence; contradictions give `UNKNOWN` |
| Model fallback | `extract_fields_with_llm` | Accept `customer_name` only when it is grounded in the text |
| Schemas | `backend/app/schemas/ai.py` | `InvoiceOut.customer_name`, `customer_phone` (optional) |
| Invoice service | `backend/app/services/invoices.py` | Confirm accepts `sale` for `SALES_INVOICE`; duplicate rule for sales; customer phone in the duplicate and matching data |
| API | `backend/app/api/ai.py` | Permission `sales` or `purchases` by kind |
| Engine | `backend/app/services/transactions.py` | Allow discount, VAT and charges on sales (section 5) |
| Flutter model | `invoice_extraction.dart` | `customerName`, `customerPhone` |
| Flutter screen | `invoice_verification_screen.dart` | Sale mode (section 4.5) |
| Flutter | `transaction_calculator.dart`, `manual_transaction_screen.dart` | Adjustments allowed on sales |
| Strings | `app_strings.dart` | Sale-mode labels and warnings (Bangla and English) |
| Docs | `docs/api/api_reference.md`, `invoice_scanning.md` | The new fields and rules |

Not needed: no database migration and no new package.

## 8. Tests

| Level | Test |
|---|---|
| OCR rules | buyer label in Bangla and English; phone on the buyer line; header phone ignored; no buyer gives an empty name; the buyer line is not an item |
| Classifier | own name, a buyer label, both, and contradicting signals (`UNKNOWN`) |
| Confirm API | the worked example from section 3: sale posted, stock −18, khata +950, cash +1000, revenue 1950; walk-in fully paid; walk-in partly paid refused; not enough stock refused; duplicate number refused; cancelled then re-confirmed allowed; `PURCHASE_INVOICE` confirmed as a sale refused; permissions for `sales` only and `purchases` only |
| Engine | discount, VAT and charges on a sale; a return of a discounted sale; profit and loss nets the discount |
| Flutter | sale mode shows the customer picker; single-match auto-pick; two matches give no pick; the stock warning; save blocked until valid |
| End to end | upload the sample image → confirm → khata, stock and report values |

## 9. Decisions (taken: the recommended option of each)

1. **Discount, VAT and charges on sales** (section 5): allow them for all sales (recommended) or only for OCR sales?
2. **Memo price vs product price** (case 8): book the memo price and leave the product unchanged (recommended), or
   also offer to update the selling price?
3. **Previous due mismatch** (case 9): warn only (recommended), or offer a due adjustment (owner only) from the same
   screen?
4. **Not enough stock** (case 7): refuse (recommended, same as a manual sale), or allow with a negative-stock flag?

## 10. As built

The four decisions in section 9 were taken as recommended:
- discount, VAT and charges are allowed on every sale;
- the memo price is booked and the product's selling price is left unchanged;
- a previous due on the memo only produces a notice;
- short stock is refused.

Differences from the design above:

| Topic | Design | Built | Why |
|---|---|---|---|
| A buyer label, but neither the header nor the buyer is this shop | Count it as sale evidence | `UNKNOWN`, with both `PURCHASE_INVOICE` and `SALES_INVOICE` offered; the merchant picks | Supplier memos also have a buyer line. Guessing the direction would book stock the wrong way |
| This shop's name on the buyer line | (not covered) | `PURCHASE_INVOICE` (the shop bought) | |
| Permission | `sales` or `purchases`, depending on the kind | Scanning stays **owner only**, as before (`CanInvoices = CurrentShop`). The kind's permission is also checked | Existing policy; not widened without a decision |
| Manual sale screen | Discount, VAT and charges | **Discount only** | VAT and charges are rare in manual entry; the engine and the API accept all three |
| Model fallback proposing `customer_name` | Accept it when grounded | Not done: only the deterministic buyer line is used | The model's name guess adds risk for little gain; can be added later |
| `issuer_name` field | New field | `supplier_name` keeps the header text (for a sale, that is the shop) | Avoids renaming a field the app already uses |

**Tests**
- Backend `app/tests/test_customer_memo_sale.py` (23 tests). These include an end-to-end run with the real Tesseract
  reader on `docs/samples/customer_memo_sample.png`.
- The changed sale-adjustment test in `test_purchase_adjustments.py`.
- Flutter `test/invoice_intelligence_test.dart`, with 3 new sale-mode widget tests and the calculator test.

