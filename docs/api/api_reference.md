# HishabAI API Reference (v1)

Base path: `/api/v1`. The interactive schema is at `/docs` (disabled when `APP_ENV=production`). Source: `backend/app/api/`.

## Conventions

- **Transport.** JSON over HTTPS. In production, plain-HTTP requests are rejected (`X-Forwarded-Proto` must be `https`; TLS terminates at the proxy).
- **Authentication.** `Authorization: Bearer <access_token>`. The access token expires after `JWT_EXPIRE_MINUTES` (default 60). Each token pair belongs to a server-side session. Sessions end on logout, on password reset, or after `SESSION_IDLE_MINUTES` (default 30) without requests (NFR-04.4, AMB-17).
- **Authorization.** Every endpoint marked **Shop** acts only on the caller's own shop. The server finds that shop from the session's user, never from the request.
  - A record ID that belongs to another shop returns `403 ERR-SEC-004`.
  - Roles (Amendment A1, `docs/requirements/srs_amendment_roles.md`): `owner` (registered merchant), `worker` (invited by an owner, limited by permissions), `customer`, `admin` (CLI only).
  - **Shop** endpoints serve the owner and active workers of an active shop. A suspended shop returns `403 ERR-SHOP-403`.
  - **Owner** endpoints serve the shop owner only. **Perm:x** endpoints serve the owner, or a worker holding permission `x`. Missing access returns `403 ERR-SEC-002`.
- **Money and quantities.** Money is always an integer in **paisa** (৳1 = 100). Quantities are numbers with up to 3 decimal places.
- **Time.** Timestamps are ISO 8601. Send UTC (`Z`). Report periods use the shop time zone (`SHOP_TIMEZONE`, default Asia/Dhaka).
- **Duplicate prevention.** Creates accept a client-generated UUID `id`.
  - Re-sending the same request returns the existing record with `"duplicate": true` and status `200`.
  - Re-sending the same `id` with different content returns `409` (`ERR-TRANS-020` or `ERR-PAY-013`).
- **Errors.** Every error has this shape:

  ```json
  {"error": {"id": "ERR-TRANS-019", "message": "Insufficient stock is available for this sale.", "details": null}}
  ```

  IDs come from the SRS error matrix. `ERR-API-*` IDs cover HTTP-level cases the SRS does not define:

  | Error ID | Status | Meaning |
  |---|---|---|
  | `ERR-API-404` | 404 | Unknown route |
  | `ERR-API-413` | 413 | Request too large |
  | `ERR-API-422` | 422 | Malformed body; `details` lists the fields |
  | `ERR-API-429` | 429 | Rate limited |

  Unexpected failures return `500 ERR-SEC-005` with no internal details.

Auth column key: **—** = public, **User** = valid session, **Shop** = valid session and an existing shop.

## Auth and shop (FR-AUTH-01..04, FR-SHOP-01..02, NFR-04)

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| POST | `/auth/register` | — | `RegisterIn` | 201 `SessionOut` | AUTH-001..007, AUTH-010; 409 AUTH-005/007; 429 |
| POST | `/auth/login` | — | `LoginIn` | 200 `SessionOut` | 401 AUTH-012 (same error for an unknown account and a wrong password); 429 after 10 attempts per 5 min |
| POST | `/auth/refresh` | — | `{refresh_token}` | 200 `SessionOut` (refresh token rotated) | 401 SEC-001 |
| POST | `/auth/logout` | User | — | 204 | 401 SEC-001 |
| GET | `/auth/me` | User | — | `UserOut` | 401 SEC-001 |
| POST | `/auth/password-reset/request` | — | `{identifier}` | 202 | 404 AUTH-014; 503 AUTH-015 in production (no SMS/email provider yet, Q-05); 429 |
| POST | `/auth/phone-verification/request` | User | — | 202; dev logs the 6-digit code | 503 ERR-PHONE-002 in production (no SMS provider yet, Q-05); 429 |
| POST | `/auth/phone-verification/confirm` | User | `{code}` | `UserOut` with `phone_verified: true` | ERR-PHONE-002 (wrong, expired or used code; at most 5 attempts) |
| POST | `/auth/password-reset/confirm` | — | `{identifier, code, new_password}` | 204; ends all sessions | AUTH-015 (wrong, expired or used code; at most 5 attempts); AUTH-010 |
| POST | `/auth/invitations/accept` | — | `{mobile, code, password}` | 200 `SessionOut` | ERR-INVITE-001 (any failure: wrong, expired or used code, or not invited; at most 5 attempts; 72 h); AUTH-010; 429 |
| GET | `/shop` | User | — | `ShopOut` with `permissions` (owner: all) | 404 SHOP-404 (no shop, inactive or removed worker, customer, admin); 403 SHOP-403 |
| POST | `/shop` | Owner role | `ShopIn` | 201 `ShopOut` | SHOP-001..015; 409 SHOP-409 (one shop per account) |
| PUT | `/shop` | Owner | `ShopIn` | `ShopOut` | SHOP-001..015 |
| GET | `/shop/members` | Owner | — | `[MemberOut]` | 403 SEC-002 |
| POST | `/shop/members` | Owner | `MemberIn` | 201 `MemberOut`; `invite_code` set once for a new account | AUTH-004; MEMBER-001 (mobile belongs to an owner, customer or admin); 409 MEMBER-002 (already in a shop); MEMBER-003 (name needed for a new account); MEMBER-005 |
| PATCH | `/shop/members/{user_id}` | Owner | `{permissions?, active?}` | `MemberOut` | MEMBER-005; MEMBER-006 (invited: cannot toggle); 404 MEMBER-404. Turning access off ends the worker's sessions |
| POST | `/shop/members/{user_id}/invite` | Owner | — | `MemberOut` with a new `invite_code`; older codes stop working | MEMBER-006 (already joined); 404 MEMBER-404 |
| DELETE | `/shop/members/{user_id}` | Owner | — | 204; ends the worker's sessions | 404 MEMBER-404 |

- `RegisterIn`: `{full_name, mobile (^01[3-9]\d{8}$), email?, password, role: "owner" | "customer" = "owner"}`. Workers join by invitation and admins come from the CLI, so other roles return 422.
  - Password rule: 8–128 characters, with upper case, lower case, a digit and a symbol.
- `SessionOut`: `{user: UserOut, access_token, refresh_token, token_type, expires_in}`.
- `UserOut`: `{id, full_name, mobile, email, role, phone_verified}`; `role` is owner, worker, customer or admin.
- `MemberIn`: `{mobile, full_name?, permissions = ["sales","customers","payments"]}`. `MemberOut`: `{user_id, full_name, mobile, status: invited|active|inactive, permissions, created_at, invite_code?}`.
- Worker permissions: `sales, purchases, customers, suppliers, inventory, payments, voice, invoices, reports, notifications`.
- Endpoint gates for workers. Reading customers, suppliers, products and transactions needs only an active membership.

  | Gate | Endpoints |
  |---|---|
  | Perm:customers | `POST /customers`, `PUT /customers/{id}` |
  | Perm:suppliers | `POST /suppliers`, `PUT /suppliers/{id}` |
  | Perm:inventory | `POST /products`, `PUT /products/{id}`, `POST /products/stock-adjustments` |
  | Perm:sales / Perm:purchases | `POST /transactions` by `kind` (sale needs sales; purchase and expense need purchases) |
  | Perm:payments | `POST /payments` |
  | Perm:voice | `/voice/*` |
  | Perm:invoices | `/invoices/*` (confirm also needs purchases) |
  | Perm:notifications | `/notifications*` |
  | Perm:reports | `/reports/{type}` |
  | Owner | cancel and correct, due adjustment, `/finance/*` (incl. `/finance/profit-loss`), insights and forecast, `PUT /shop`, `/shop/members*` |
  | Sync | `/sync/operations` checks each operation's gate. `transaction.cancel` and `transaction.return` need `corrections`; `due.adjust` is owner only. A refused operation fails with ERR-SEC-002 and the rest of the batch continues |

- `ShopIn`: `{shop_name, owner_name, mobile, email?, address, district?, area?, business_type, opening_time "HH:mm", closing_time, description?, opening_cash_paisa}`. `district` and `area` (upazila, thana or area) are optional, at most 60 characters each (422 otherwise).
  - `business_type` is one of grocery, pharmacy, clothing, electronics, hardware, stationery, restaurant, other.

## Customer portal (prototype; not in SRS Draft-1)
Requires `role = customer` and a verified mobile number (403 ERR-SEC-002 for other roles, 403 ERR-PHONE-001 when unverified). A shop is "linked" when one of its `customers` rows has `phone` equal to the account's mobile. Any other shop id returns 404 ERR-SEC-004. Notes and ledger descriptions are never exposed.

| Method | Path | Response |
|---|---|---|
| GET | `/customer/shops` | `[LinkedShopOut]`: `{shop_id, shop_name, shop_address, shop_mobile, customer_name, due_paisa, last_payment_at}` |
| GET | `/customer/shops/{shop_id}/summary` | `{shop: LinkedShopOut, recent_transactions, transaction_count}` |
| GET | `/customer/shops/{shop_id}/transactions?start&end` | `[{id, occurred_at, total_paisa, paid_paisa, due_paisa, payment_method, status, items: [{product_name, unit, quantity, unit_price_paisa, total_paisa}]}]` (sales to this customer only) |
| GET | `/customer/shops/{shop_id}/ledger` | `[{id, kind, delta_paisa, balance_paisa, occurred_at}]` |
| GET | `/customer/shops/{shop_id}/payments` | `[{id, amount_paisa, method, occurred_at}]` |

## Customers and suppliers (FR-CUST-01..04, FR-SUP-01..04)

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| GET | `/customers?q=&include_inactive=` | Shop | — | `CustomerOut[]` | CUST-008 (blank `q`) |
| POST | `/customers` | Shop | `CustomerIn` | 201 `CustomerOut` | CUST-001..007; 409 CUST-004 (mobile already used in this shop) |
| PUT | `/customers/{id}` | Shop | `CustomerIn` (opening due ignored) | `CustomerOut` | 409 CUST-011 (deactivating while a due is open); 404 CUST-010 |
| GET | `/customers/{id}` | Shop | — | `CustomerOut` | 404 CUST-010; 403 SEC-004 |
| GET | `/customers/{id}/transactions` | Shop | — | `TransactionOut[]` | as above |
| GET | `/customers/{id}/ledger` | Shop | — | `LedgerOut[]` (running balance) | as above |
| GET | `/customers/{id}/payments` | Shop | — | `PaymentOut[]` | as above |
| GET | `/suppliers?q=&include_inactive=` | Shop | — | `SupplierOut[]` | |
| POST | `/suppliers` | Shop | `SupplierIn` | 201 `SupplierOut` | SUP-001..005; 409 SUP-006 (same mobile in this shop) |
| PUT | `/suppliers/{id}` | Shop | `SupplierIn` | `SupplierOut` | 404 SUP-007 |
| GET | `/suppliers/{id}` | Shop | — | `SupplierOut` | 404 SUP-007 |
| GET | `/suppliers/{id}/purchases` | Shop | — | `TransactionOut[]` | |
| GET | `/suppliers/{id}/ledger` | Shop | — | `LedgerOut[]` | |
| GET | `/suppliers/{id}/payments` | Shop | — | `PaymentOut[]` | |

- `CustomerIn`: `{id?, name, phone, address (≤500), active, opening_due_paisa ≥ 0}`.
- `CustomerOut`: adds `due_paisa`, which is the ledger balance.
- `SupplierIn`: `{id?, name, contact_person, phone, email, address, active}`.
- `SupplierOut`: adds `outstanding_paisa`.
- `LedgerOut`: `{id, source_type (opening|transaction|payment|adjustment|cancellation), source_id, description, delta_paisa, balance_paisa, occurred_at}`.

## Products and inventory (FR-INV-01..06)

Stock is never written directly. It is the sum of inventory movements: opening, sale, purchase, adjustment and cancellation.

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| GET | `/products?q=&include_inactive=&status=` | Shop | — | `ProductOut[]` | |
| POST | `/products` | Shop | `ProductIn` | 201 `ProductOut` | INV-001..011; 409 INV-003 (same name in this shop, case-insensitive) |
| PUT | `/products/{id}` | Shop | `ProductIn` (`opening_stock` ignored) | `ProductOut` | 404 INV-016 |
| GET | `/products/{id}` | Shop | — | `ProductOut` | 404 INV-016 |
| GET | `/products/{id}/movements` | Shop | — | `MovementOut[]` | |
| GET | `/products/{id}/price-history` | Shop | — | `PriceOut[]` | |
| GET | `/products/categories`, `/products/units` | Shop | — | `string[]` | |
| POST | `/products/stock-adjustments` | Shop | `StockAdjustIn` | 201 `MovementOut` | INV-013, INV-014 (reason required); 409 INV-015 (stock would go negative) |
| POST | `/products/open-pack` | Shop (inventory) | `PackOpenIn {id?, product_id, packs (whole number ≠ 0; negative = repack loose stock into packs), unit ('' = the product's pack, else a sealed owner unit), note, occurred_at?}` | 201 `MovementOut` (`kind: packOpen` or `repack`, `quantity_change: 0`) | INV-013 (no pack on the product, 0, or not a whole number); 409 INV-015 (more than the sealed packs); 409 INV-019 (not enough loose stock to repack). Sync op `stock.openPack` |

- `ProductIn`: `{id?, name, category, unit, purchase_price_paisa ≥ 0, selling_price_paisa > 0 (AMB-20), minimum_stock ≥ 0, active, opening_stock ≥ 0}`.
- `ProductIn` also takes `pack_unit`, `pack_quantity` (1 pack = this many stock units) and `pack_selling_price_paisa` (price of one whole pack; 0 = pack size × unit price).
- `ProductIn.unit_config` (left out = unchanged): `{units[{name, name_bn, factor (stock units in one, > 0), of (display only), price_paisa (0 = calculated), fractional, purchase, sale, active, sealed (closed pack whose count is kept: বস্তা ১০/২৫/৪০ কেজি)}] (max 30), whole (stock unit sold only in whole numbers), display_unit, default_sale_unit, default_purchase_unit}`. Names are unique per product (stock unit and pack included), else INV-018. Stored as data on the product; `ProductOut.unit_config` returns it. Stock stays one number in the stock unit. `ProductIn.opening_packs` (new products): `{unit: whole count}` closed packs inside `opening_stock` (sum of packs × size ≤ opening_stock, else INV-013). `ProductOut.sealed_units`: `{unit name: closed count}` per sealed unit; the rest of `stock` minus all closed packs is loose. Loose sales open the smallest closed size first. `StockAdjustIn` also takes `entered_quantity`/`entered_unit` (a sealed unit) with `quantity_change` so those packs stay closed. `MovementOut.unit_packs`: `{unit name: change}`.
- `ProductOut`: adds `stock`, `status`, `last_sold_at` and `created_at`.
  - `stock` is always in `unit` (the base unit). `sealed_packs` is how much of it is still in unopened packs; the rest is loose. Sealed packs are not extra stock.
  - `status` is one of `out_of_stock`, `low` (stock ≤ minimum), `dead` (no sale for 21 days) or `normal`.
- `StockAdjustIn`: `{id?, product_id, actual_stock | quantity_change, reason, note, occurred_at?}`.
- `MovementOut`: `{id, product_id, transaction_id, quantity_change, kind, reason, note, occurred_at, pack_change, entered_quantity, entered_unit, stock_before, stock_after, user_name}`, newest first. `pack_change` is the change in sealed packs (a sale or stock decrease opens packs automatically when loose stock runs short).
  - Send exactly one of `actual_stock` and `quantity_change`. Re-sending the same `id` is harmless.

## Transactions, payments, dues (FR-TRANS-02..05, FR-PAY-01..07)

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| POST | `/transactions` | Shop | `TransactionIn` | 201 `TransactionOut` (200 when duplicate) | TRANS-001..015; 409 TRANS-019 (insufficient stock), TRANS-020 (same id, different content) |
| GET | `/transactions?kind=&status=&customer_id=&supplier_id=&start=&end=&limit=&offset=` | Shop | — | `TransactionOut[]` | |
| GET | `/transactions/{id}` | Shop | — | `TransactionOut` | 404 TRANS-017 |
| POST | `/transactions/{id}/cancel` | Shop | `{reason}` | `TransactionOut` (status `CANCELLED`) | TRANS-015; 409 TRANS-018 |
| POST | `/transactions/{id}/return` | Shop (`corrections`) | `ReturnIn` | 201 `TransactionOut` (kind `saleReturn`/`purchaseReturn`, `returns_id` set; 200 when duplicate) | TRANS-004 (walk-in return not fully refunded), TRANS-008, TRANS-011, TRANS-012 (refund above value, or credit above the party's balance), TRANS-015; 409 TRANS-018 (not a confirmed sale/purchase), TRANS-019 (stock), TRANS-021 (more than is left to return) |
| POST | `/transactions/{id}/correct` | Shop | `{reason, transaction: TransactionIn}` | 201 corrected `TransactionOut` (`corrects_id` set) | 409 TRANS-018 |
| POST | `/payments` | Shop | `PaymentIn` | 201 `PaymentOut` (200 when duplicate) | PAY-001/002/005/008/009; 409 PAY-006/007 (more than the balance), PAY-013 |
| GET | `/payments?direction=&party_id=&start=&end=` | Shop | — | `PaymentOut[]` | |
| POST | `/payments/due-adjustments` | Shop | `DueAdjustIn` | 201 `LedgerOut` | PAY-010, PAY-011 (reason required); 409 PAY-010 (balance would go negative) |

`TransactionIn`: `{id?, kind sale|purchase|expense, customer_id?, supplier_id?, items[{product_id, quantity > 0, unit_price_paisa ≥ 0, selling_price_paisa? (purchases only), entered_quantity?, entered_unit?, unit_factor?, entered_price_paisa? (price of one typed unit; line total = entered_quantity × it)}], paid_paisa, discount_paisa, tax_paisa, charges_paisa (sales and purchases; total = items − discount + tax + charges), payment_method CASH|BANK|MOBILE_BANKING|OTHER, expense_category, expense_amount_paisa, note, occurred_at?}`. Money fields are limited to ±10¹³ paisa (HTTP 422 beyond). TRANS-023: a fraction of a unit the owner marked whole-only (or of the stock unit when `whole`); not checked for sync replays.
  - `quantity` and `unit_price_paisa` are always in the product's stock unit. `entered_*` optionally record what was typed ("1 বস্তা", factor 20); all three together, and `entered_quantity × unit_factor` must equal `quantity` within 0.001, else 400 TRANS-008. A line typed in the pack unit adds/removes sealed packs. They are returned on `TransactionOut.items` and kept as typed: a later pack-size change does not rewrite them.

The server calculates the totals:
- Each line total is `round(quantity × unit_price)`, rounding halves up.
- The transaction total is the sum of the line totals (or `expense_amount_paisa` for an expense).
- Due is total − paid.

Rules:
- A credit sale needs a customer.
- A purchase needs a supplier.
- An expense must be paid in full and has no items.

Effects, all in one database transaction:
- Items are saved and a stock movement is recorded for each one.
- For a purchase that includes `selling_price_paisa`, the product prices and price history are updated.
- A ledger entry is added for any due.
- An audit entry is written.

Cancellation and correction never delete anything:
- **Cancel** adds reversing movements and a reversing ledger entry, then marks the transaction `CANCELLED`.
- **Correct** cancels the original and creates the new version, linked by `corrects_id`.
- Cancelling is refused if the reversal would take stock or the party's balance below zero.
- Cancelling a sale or purchase is refused while it has returns that are not cancelled (409 TRANS-022).

Returns (`ReturnIn`: `{id?, items[{product_id, quantity > 0}], refund_paisa ≥ 0, payment_method, reason, occurred_at?}`):
- A return is a new transaction (`saleReturn` or `purchaseReturn`) linked to the original by `returns_id`. The original is never changed.
- Prices come from the original, never the client. Value = items' share of the original × (original total ÷ original items total), so a purchase memo's discount/VAT/charges are returned in proportion. The return that takes the last units gets exactly what is left of the original total.
- The quantity returned per product, over all returns that are not cancelled, can never exceed the original quantity.
- `refund_paisa` is handed back now (`paid_paisa` of the return). The rest (`due_paisa`) comes off the customer's due or the supplier's outstanding. Taking off more than the balance is refused (refund instead); a walk-in sale return must be refunded in full.
- Stock: a sale return adds the items back; a purchase return takes them out (refused if stock is short).
- Reports and the dashboard show net figures: revenue, today's sales and the sales report subtract sale returns; purchases subtract purchase returns; cost of goods sold subtracts returned items at the original sale's cost. A sale refund in cash lowers the cash balance; a supplier refund in cash raises it.
- Cancelling a return reverses exactly that return.

`PaymentIn`: `{id?, direction customerReceipt|supplierPayment, party_id, amount_paisa > 0, method, reference, note, occurred_at?}`.

`DueAdjustIn`: `{id?, party_type customer|supplier, party_id, delta_paisa ≠ 0, reason, occurred_at?}`. Every adjustment is written to the audit log.

**FR-PAY-04 (AMB-02).** The requirement's title and text disagree. A payment reduces the balance of the party it is recorded against, customer or supplier, so both readings are met. This still needs stakeholder confirmation.

## Finance and reports (FR-FIN-01, FR-FIN-03, FR-REPORT-01..06)

| Method | Path | Auth | Query | Response |
|---|---|---|---|---|
| GET | `/finance/dashboard` | Shop | — | Today's sales, expenses, cash received and credit sales; customer dues; supplier outstanding; cash balance; `*_known` flags |
| GET | `/finance/journal` | Shop (finance) | `period`, `start`, `end` (as profit-loss) | `{entries[{occurred_at, ref_type, ref_id, description, lines[{account, debit_paisa, credit_paisa}]}], trial_balance[{account, label_bn, label_en, debit_paisa, credit_paisa, balance_paisa}], accounts, total_debit_paisa, total_credit_paisa, balanced}`. Derived on request from transactions, payments, due adjustments and stock movements; nothing is stored. Accounts: cash, bank, receivable, payable, inventory, sales, vat, cogs, expense, stock_change, equity. COGS uses the same cost rule as profit-loss. Cancelled transactions are left out |
| GET | `/finance/profit-loss` | Shop | `period=daily\|weekly\|monthly\|custom`, `start`, `end` | `{revenue, cogs, gross_profit, expenses, net_profit, purchases}` in paisa |
| GET | `/reports/{type}` | Shop | same as above | `{type, start, end, rows[]}` |

- **Report types:** `sales` (by day), `expenses` (by category), `purchases` (by supplier), `inventory`, `customer_dues`, `supplier_outstanding`, `analytics` (P&L plus top products).
- **Errors:** REPORT-001/002 (custom period without dates), REPORT-003 (end before start).
- **Shared formulas.** These match the Flutter calculators.
  - Cancelled records are excluded.
  - Cash figures count only `CASH`-method amounts.
  - COGS uses the purchase price that was in effect at the time of each sale, taken from price history.

## AI-assisted workflows (FR-TRANS-01/06, FR-OCR-01..03, FR-AI-01..04, FR-FIN-02)

AI output is always a draft or an estimate. No AI endpoint writes a transaction or changes stock.

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| POST | `/voice/transcriptions` | Shop | multipart `audio` (≤ 15 MB, any format ffmpeg can decode) | `VoiceDraftOut` | VOICE-001 (empty); 422 VOICE-002 (unclear speech, low confidence), VOICE-012 (< 0.5 s), VOICE-013 (silent), VOICE-014 (> 120 s); 503 VOICE-003 (model unavailable or timed out) |
| POST | `/voice/parse` | Shop | `{text}` | `VoiceDraftOut` | VOICE-001 |
| POST | `/invoices` | Shop | multipart `image` (JPG/PNG/WEBP or PDF, checked by content, ≤ 10 MB, PDF ≤ `MAX_INVOICE_PAGES` = 10) | 201 `InvoiceOut` (`verified: false`; also `document_type`, `document_type_candidates`, `reader`, `image_width/height`, `regions` {field -> line, text, page, box [x,y,w,h]}, `subtotal/paid/due_paisa` null when not printed, `customer_name` and `customer_phone` (the buyer line of the shop's own memo; empty when none), `previous_due_paisa`, `discount/tax/charges_paisa`, `payment_method`, `payment_reference`, `invoice_time`, `notes`, `currency`, `field_confidence`, `review_fields`, `suggested_transaction`, `warnings`, `duplicate_of`) | 415 OCR-002; 413 OCR-003; 422 OCR-004 (nothing readable / broken PDF), OCR-014 (password PDF), OCR-015 (too many pages), OCR-017 (blurry), OCR-018 (too small), OCR-019 (too dark/faint); 503 OCR-005 |
| GET | `/invoices/{id}` | Shop | — | `InvoiceOut` | |
| POST | `/invoices/{id}/voice` | Shop | multipart `audio` **or** form field `text` | `InvoiceOut` with `voice` {transcript, paid_paisa, due_paisa, voice_total_paisa, payment_method, payment_date, supplier, supplier_candidates, conflicts [{field, document, voice}], warnings} | voice errors (VOICE-0xx) |
| POST | `/invoices/{id}/confirm` | Shop (owner) | `{invoice_number, invoice_date, transaction: TransactionIn, document_type?}` (fields the merchant has corrected; `document_type` = merchant's choice). `transaction.kind` is `purchase` (default) or `sale` | 201 `TransactionOut` (`source: ocr`): a purchase for a `PURCHASE_INVOICE`, a sale for a `SALES_INVOICE` (the shop's own memo to a customer) | OCR-006/007; OCR-011 (kind not purchase/sale, or no items); 422 OCR-016 (paper and kind disagree: a purchase needs `PURCHASE_INVOICE`, a sale needs `SALES_INVOICE`); 409 OCR-013 (purchase: same supplier + number already confirmed; sale: the same memo number already confirmed as a sale of this shop; cancelled ones do not count); all transaction errors (for example 409 TRANS-019 stock, TRANS-004 walk-in with due) |
| POST | `/invoices/{id}/reject` | Shop | — | `InvoiceOut` (`REJECTED`, nothing saved) | 409 if already confirmed |
| GET | `/insights?lang=bn\|en` | Shop | — | `InsightOut[]` | 422 AI-002 (not enough data) |
| GET | `/finance/cash-flow-forecast?days=1..90` | Shop | — | `ForecastOut` (`is_estimate: true`) | 422 FIN-004 (fewer than 7 days of history) |

`InvoiceOut.lines[]`: `product_name` (as written), `quantity`, `unit` (as written, e.g. `ডজন`, `kg`; null when none), `unit_price_paisa` (per that unit), `total_paisa`, `total_source` (`written` or `calculated` = quantity × price), `matched_product_id` (only when one catalogue product clearly fits), `candidates` [{id, name, score}] (several fit: the merchant picks). Confirming a line typed in another unit sends `entered_quantity`, `entered_unit`, `unit_factor` and `entered_price_paisa` with the stock-unit `quantity`. Warning `crossed_out_text`: the vision reader saw struck-out text, which is never read as a value.

`InvoiceOut` extra fields: `subtotal_paisa`, `paid_paisa`, `due_paisa` (null when the document does not print them, never 0), `warnings` (`lines_total_mismatch`, `line_arithmetic_mismatch`, `only_subtotal_found`, `paid_exceeds_total`, `due_mismatch`, `lines_from_ai`, `date_from_ai`, `ai_value_not_in_document`, `duplicate_file`, `duplicate_invoice_number`), `duplicate_of` (earlier invoice id). PDF pages use their own text when it is trustworthy and are OCR'd only when scanned.

`VoiceDraftOut` fields:
- `status`: `requires_confirmation` or `requires_clarification`.
- `processing_id`, `transcription`, `transcription_confidence`, `extraction_confidence`.
- `extracted_data`: `{kind, customer {id, name, matched}, product {…}, quantity, unit, unit_price_paisa, total_paisa, paid_paisa, due_paisa, payment_method, occurred_on, customer_candidates [MatchOut], product_candidates [MatchOut]}`. `payment_method` (`CASH`/`BANK`/`MOBILE_BANKING`) and `occurred_on` (Asia/Dhaka date) are set only when spoken.
- `validation`: `{is_valid, requires_clarification, missing_fields, warnings, error_ids}`.

How the voice draft is built:
- Customer and product IDs are filled in only when the name matches a record in the caller's own shop and no other record matches nearly as well. Otherwise `customer`/`product` is null and the candidates are listed (`matched: false`) for the merchant to pick.
- `error_ids` can contain VOICE-005 (missing field), VOICE-006 (low confidence or a warning), VOICE-007 (product not matched), VOICE-008 (customer not matched) VOICE-009 (paid amount more than the total), VOICE-010 (first-person future, e.g. "দেবো": a promise, not a transaction), VOICE-011 (several matching customers/products), VOICE-015 (unclear or future date) and VOICE-016 (more than one payment method).
- To save the reviewed draft, the client calls `POST /transactions`.

`InsightOut`: `{id, category sales|inventory|dues|cashFlow|alerts, title, description, period, recommendation, explanation, priority, generated_at, supporting_metric, is_estimate}`.

`ForecastOut`: `{days, expected_collections_paisa, expected_cash_sales_paisa, upcoming_supplier_payments_paisa, expected_requirement_paisa, available_cash_paisa, available_cash_known, shortfall_paisa, confidence, is_estimate, method}`.

Each AI call is recorded in `ai_processing_records` with the model name, input hash, output or error, and duration.

## Notifications (FR-NOTIF-01..04)

| Method | Path | Auth | Response |
|---|---|---|---|
| GET | `/notifications?refresh=true` | Shop | `NotificationOut[]`: `{id, type, target_id, target_name, amount_paisa, created_at, read_at}` |
| POST | `/notifications/{id}/read` | Shop | `NotificationOut` |

- **Types:** `low_stock`, `customer_due`, `supplier_outstanding` (a balance reminder, since there are no due dates, Q-04) and `cash_flow` (shortfall in the 7-day estimate) and `backup_failed` (the last Google Drive backup failed; gone after the next success).
- **Refresh:** adds a notification only when no unread one exists for the same target.
- **Delivery:** in-app only. No push provider is integrated.

## Offline synchronization (FR-SYNC-01..05)

| Method | Path | Auth | Request | Response |
|---|---|---|---|---|
| POST | `/sync/operations` | Shop | `{operations: [{op_id, type, payload, created_at?}]}`, at most 200, in client order | `[{op_id, status SYNCED\|DUPLICATE\|FAILED, error_id, message, retryable}]` |
| GET | `/sync/status` | Shop | — | `{applied, failed, last_applied_at}` |
| GET | `/sync/snapshot` | Shop (owner or any active worker) | `days` (1–365, default 90) | `{server_time, since, customers, suppliers, products, opening_balances [{party_type, party_id, delta_paisa}], opening_stock [{product_id, quantity}], ledger_entries, inventory_movements, transactions (with items), payments}`. Entries before `since` are folded into the opening rows, so summing them gives the server's dues and stock. The app downloads this after every successful upload and replaces its cache only when no local operation is unsent |

Operation types and their payload schemas:

| Type | Payload |
|---|---|
| `customer.upsert` | `CustomerIn` |
| `customer.set_active` | `{id, active}` |
| `supplier.upsert` | `SupplierIn` |
| `product.upsert` | `ProductIn` |
| `stock.adjust` | `StockAdjustIn` |
| `transaction.create` | `TransactionIn` (`payment_method: UNKNOWN` is accepted only for device records from before schema v2) |
| `transaction.cancel` | `{id, reason}` |
| `transaction.return` | `ReturnIn` plus `transaction_id` (the original); needs `corrections` |
| `payment.create` | `PaymentIn` |
| `due.adjust` | `DueAdjustIn` |

How operations are applied:
- Each operation runs through the same validation as the online endpoint and commits on its own.
- An operation already applied with the same op id and payload returns `DUPLICATE`.
- An op id reused with a different payload returns `FAILED ERR-SYNC-004`.
- A schema error or an unknown type returns `FAILED ERR-SYNC-004` with `retryable: false`.
- `retryable: true` means the operation can succeed later. Examples are a referenced record that has not arrived yet (TRANS-003/005, CUST-010, SUP-007, INV-016) and stock or balance limits.

## Admin portal (Amendment A1, AR-ADM-01..06)

Every endpoint requires `role = admin` (others get 403 ERR-SEC-002). There is no endpoint to create an admin: run `python -m app.cli create-admin` on the server. Responses contain no transactions, balances or customer records.

| Method | Path | Request | Response | Errors |
|---|---|---|---|---|
| GET | `/admin/summary` | — | `{users_total, users_active, users_inactive, owners, workers, customers, shops_total, shops_active, shops_suspended, new_owners_30d, shops_by_month: [MonthCount] (6 months)}` | — |
| GET | `/admin/users` | `q?` (name or mobile), `role?`, `active?`, `limit` (≤200), `offset` | `[AdminUserOut]` with `shop_id, shop_name, shop_role` | — |
| GET | `/admin/users/{id}` | — | `AdminUserOut` | 404 ADMIN-404 |
| GET | `/admin/users/{id}/activity` | `limit` | `[AuditOut]` (account events only) | 404 ADMIN-404 |
| POST | `/admin/users/{id}/status` | `{active, reason}` | `AdminUserOut`; suspending ends sessions | ADMIN-001 (target is an admin); ADMIN-002 (reason required); 404 |
| GET | `/admin/shops` | `q?`, `status?` (active \| suspended), `limit`, `offset` | `[AdminShopOut]` (profile, status, worker count) | — |
| GET | `/admin/shops/{id}` | — | `AdminShopOut` | 404 ADMIN-404 |
| POST | `/admin/shops/{id}/status` | `{active, reason}` | `AdminShopOut`; a suspended shop returns SHOP-403 to its owner and workers | ADMIN-002; 404 |
| GET | `/admin/audit` | `limit`, `offset` | `[AuditOut]` for `admin.*` actions, with reason and before/after values | — |

## Google Drive backup (owner only)

Setup and security: [google_drive_backup.md](../deployment/google_drive_backup.md). All paths are under `/backup` and need the owner's login, except the OAuth callback.

| Method | Path | Request | Response | Errors |
|---|---|---|---|---|
| GET | `/backup/status` | — | `{configured, status (disconnected\|pending\|connected\|revoked\|error), google_email, password_set, auto_enabled, frequency, last_success_at, next_due_at, last_error, last_run}` | — |
| POST | `/backup/google/connect` | — | `{auth_url}`: open it in a browser | BAK-001 (503) |
| GET | `/backup/google/callback` | `state`, `code` (from Google) | HTML page: connected or not | 400 |
| POST | `/backup/google/disconnect` | — | status; revokes the tokens, keeps the files in Drive | — |
| PUT | `/backup/password` | `{password (≥8), current_password?}` | status; a new password starts a new full backup | BAK-004, BAK-005 (403) |
| GET/PUT | `/backup/settings` | `{auto_enabled, frequency: daily\|weekly\|monthly}` | status | BAK-004 |
| POST | `/backup/create` | — | `202 BackupRun`; a queued or running run is returned instead of a second one | BAK-002 (409), BAK-004 |
| GET | `/backup/runs/{id}` | — | `BackupRun {id, kind full\|incremental, trigger, status queued\|running\|succeeded\|skipped\|failed, stage preparing\|collecting\|encrypting\|uploading\|verifying\|done, attempts, error, record_counts, size_bytes, created_at, finished_at}` | 404 |
| GET | `/backup/history` | — | last 50 `BackupRun` | — |
| GET | `/backup/storage` | — | Drive `storageQuota` `{limit, usage, ...}` | BAK-012 (503) |
| GET | `/backup/remote` | — | backups in the connected Drive: `[{file_id, backup_id, shop_id, kind, created_at, size_bytes, same_shop}]` | BAK-012 |
| POST | `/backup/restore/preview` | `{file_id, password}` | `{parts, backup_id, source_shop_id, created_at, fresh_shop, summary {table: {new, identical, conflict}}, conflicts, conflict_count}`; writes nothing | BAK-005, 006, 007, 008, 009 |
| POST | `/backup/restore` | `{file_id, password, confirm: true}` | preview plus `restored: true` | 422 without confirm; BAK-013 (a record differs), BAK-014 (stock/balances mismatch) |

- `skipped`: nothing changed since the last backup, so no file was written.
- A restore only adds missing records, in one transaction. It never changes or deletes a record that exists.
- Another shop's backup restores only into a shop with no records (a replacement server). On the same server every id is already taken, so it is refused with BAK-013.

## Health

`GET /health` returns `{"status": "ok"}` and needs no authentication.

---

## Missing / Target Backend & API Requirements (Planned for Part 09)

| Area | Missing / Target API Requirement | Why Needed |
|---|---|---|
| **Granular RBAC & Read Guards** | Enforce granular action permissions (`transaction.view`, `customer.view`, `inventory.view`, `supplier.view`, `payment.record`, `expense.manage`, etc.) on all `GET` and write endpoints + `POST /sync/operations`. | Closes `RISK-01` (currently all `GET` reads bypass permission checks) and `RISK-07` (expenses bundled in `purchases`). |
| **Multi-Device Pull / Delta Sync** | Add `GET /sync/pull?since=<cursor>` (and initial bootstrap snapshot) returning shop-scoped records permitted to the caller (`owner` or active `worker`). | Closes `RISK-02`: push-only sync prevents Owner and Worker devices from sharing shop data. |
| **Transaction & Payment Attribution** | Add `created_by` and `created_by_name` to `TransactionOut`, `PaymentOut`, and `MovementOut`. | Closes `RISK-08` so owners see which worker recorded each entry. |
| **Transaction Query Filters** | Add `q` (search) and `product_id` filters to `GET /transactions`. | Meets `FR-TRANS-04` server-side filtering for large shops. |
| **OCR Confirm Wiring** | Done: the confirmation screen calls `POST /invoices/{id}/confirm` (same client id) before the local save; offline falls back to local save + sync. | Closes `AMB-34`. |
| **Shop Logo Upload** | Add `POST /shop/logo` (or multipart on `/shop`) and return `logo_url` on `ShopOut`. | Completes `FR-SHOP-01/02`. |
| **Admin Platform Config & Monitoring** | Add `GET/PATCH /admin/config`, `GET /admin/health` (DB, Whisper, Tesseract, sync failure metrics), `GET /admin/registrations` monitoring, and `shop_member_status` on `AdminUserOut`. | Completes `AR-ADM-02`, `AR-ADM-03`, and `AR-ADM-07`. |
| **Server Backup Status** | Add `GET /backup/status` for Owner `DataBackupScreen`. | Completes `FR-SEC-02`. |
| **User Settings Persistence** | Persist `ai_consent` and `preferred_locale` via `PATCH /auth/me/preferences` (or user settings endpoint). | Completes `NFR-05.4` & `GAP-14`. |
