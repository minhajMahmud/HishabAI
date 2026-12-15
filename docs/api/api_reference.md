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
  | Sync | `/sync/operations` checks each operation's gate. `transaction.cancel` and `due.adjust` are owner only. A refused operation fails with ERR-SEC-002 and the rest of the batch continues |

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

Stock is never written directly. It is the sum of inventory movements (`opening`, `sale`, `purchase`, `adjustment`, `cancellation`, `recount`, and the state moves `damaged`, `quarantined`, `restored`, `written_off`).

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| GET | `/products?q=&include_inactive=&status=&category=&held=&sort=&limit=&offset=` | Shop | — | `ProductOut[]` | `held=true`: only products with damaged or on-hold stock; `sort`: `name` (default), `stock_low`, `stock_high`, `value` |
| POST | `/products` | Shop | `ProductIn` | 201 `ProductOut` | INV-001..011; 409 INV-003 (same name in this shop, case-insensitive) |
| PUT | `/products/{id}` | Shop | `ProductIn` (`opening_stock` ignored) | `ProductOut` | 404 INV-016 |
| GET | `/products/{id}` | Shop | — | `ProductOut` | 404 INV-016 |
| GET | `/products/{id}/movements` | Shop | — | `MovementOut[]` | |
| GET | `/products/{id}/price-history` | Shop | — | `PriceOut[]` | |
| GET | `/products/categories`, `/products/units` | Shop | — | `string[]` | |
| POST | `/products/stock-adjustments` | Shop | `StockAdjustIn` | 201 `MovementOut` | INV-013, INV-014 (reason required); 409 INV-015 (stock would go negative) |
| GET | `/products/stock-summary` | `inventory` | — | `{products, low, out_of_stock, damaged, quarantined, *_value_paisa, open_count_id}` | |
| GET | `/products/stock-ledger?product_id=&category=&state=&kind=&transaction_id=&q=&start=&end=&limit=&offset=` | `inventory` | — | `LedgerRowOut[]`, newest first (`limit` ≤ 200) | |
| POST | `/products/stock-moves` | `inventory` | `StockMoveIn` | 201 `ProductOut` (200 on replay) | INV-013, INV-014, INV-021; 409 INV-020 (not enough in `from_state`), INV-029 (same `id`, other details) |
| POST | `/stock-counts` | `inventory` | `{id?, product_ids?, category?, note}`; no filter = all active products | 201 `StockCountDetailOut` (200 on replay) | INV-028; 409 INV-023 (a count is open) |
| GET | `/stock-counts`, `/stock-counts/{id}` | `inventory` | — | `StockCountOut[]`, `StockCountDetailOut` | 404 INV-022 |
| PUT | `/stock-counts/{id}/lines` | `inventory` | `{lines: [{product_id, counted_quantity}]}` | `StockCountDetailOut` | INV-013; 409 INV-024 |
| POST | `/stock-counts/{id}/submit` | `inventory` | — | `StockCountDetailOut` | INV-025; 409 INV-024 |
| POST | `/stock-counts/{id}/approve`, `/reject` | Owner | `{note}` (required to reject) | `StockCountDetailOut` | INV-027; 409 INV-015, INV-024, INV-026 |

- `ProductIn`: `{id?, name, category, unit, purchase_price_paisa ≥ 0, selling_price_paisa > 0 (AMB-20), minimum_stock ≥ 0, active, opening_stock ≥ 0}`.
- `ProductOut`: adds `stock`, `status`, `last_sold_at` and `created_at`.
  - `status` is one of `out_of_stock`, `low` (stock ≤ minimum), `dead` (no sale for 21 days) or `normal`.
- `StockAdjustIn`: `{id?, product_id, actual_stock | quantity_change, reason, note, occurred_at?}`.
  - Send exactly one of `actual_stock` and `quantity_change`. Re-sending the same `id` is harmless.

**Stock states.** Every movement has a `state`: `sellable`, `damaged` or `quarantined`. `stock` is the sellable sum only; `damaged` and `quarantined` are separate fields of `ProductOut`.

- `StockMoveIn`: `{id?, product_id, from_state, to_state, quantity, reason, note}`. `to_state: null` writes the stock off.
- `before_quantity` and `after_quantity` follow recording order. An offline entry that arrives late has an older `occurred_at`, so balances can look out of order in a list sorted by time. They are `null` on rows older than migration `0007`.
- `GET /sync/snapshot` sends sellable movements only, because devices add up every movement they receive.

**Stock counts.** A shop has one open count at a time. Stock changes only on approval.

- `system_quantity` is the stock when the count started and never changes. `expected_quantity` is the stock when the line was saved. `variance = counted − expected`, so sales made before approval are kept.
- Send only newly counted lines: saving a line again compares it with the stock at that moment.
- Approval is refused (INV-026) if a product was adjusted by hand after it was counted.
- Offline sales that sync after a product is counted are subtracted again. Sync every device before counting.

**Reports.** `GET /reports/stock_movements` totals movements in and out per product, kind and state. `GET /reports/held_stock` lists damaged and quarantined stock now.

## Transactions, payments, dues (FR-TRANS-02..05, FR-PAY-01..07)

| Method | Path | Auth | Request | Response | Main errors |
|---|---|---|---|---|---|
| POST | `/transactions` | Shop | `TransactionIn` | 201 `TransactionOut` (200 when duplicate) | TRANS-001..015; 409 TRANS-019 (insufficient stock), TRANS-020 (same id, different content) |
| GET | `/transactions?kind=&status=&customer_id=&supplier_id=&start=&end=&limit=&offset=` | Shop | — | `TransactionOut[]` | |
| GET | `/transactions/{id}` | Shop | — | `TransactionOut` | 404 TRANS-017 |
| POST | `/transactions/{id}/cancel` | Shop | `{reason}` | `TransactionOut` (status `CANCELLED`) | TRANS-015; 409 TRANS-018 |
| POST | `/transactions/{id}/correct` | Shop | `{reason, transaction: TransactionIn}` | 201 corrected `TransactionOut` (`corrects_id` set) | 409 TRANS-018 |
| POST | `/payments` | Shop | `PaymentIn` | 201 `PaymentOut` (200 when duplicate) | PAY-001/002/005/008/009; 409 PAY-006/007 (more than the balance), PAY-013 |
| GET | `/payments?direction=&party_id=&start=&end=` | Shop | — | `PaymentOut[]` | |
| POST | `/payments/due-adjustments` | Shop | `DueAdjustIn` | 201 `LedgerOut` | PAY-010, PAY-011 (reason required); 409 PAY-010 (balance would go negative) |

`TransactionIn`: `{id?, kind sale|purchase|expense, customer_id?, supplier_id?, items[{product_id, quantity > 0, unit_price_paisa ≥ 0, selling_price_paisa? (purchases only)}], paid_paisa, payment_method CASH|BANK|MOBILE_BANKING|OTHER, expense_category, expense_amount_paisa, note, occurred_at?}`.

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
- Cancelling is refused if the reversal would take stock or the party's balance below zero. Refunds are not specified in the SRS.

`PaymentIn`: `{id?, direction customerReceipt|supplierPayment, party_id, amount_paisa > 0, method, reference, note, occurred_at?}`.

`DueAdjustIn`: `{id?, party_type customer|supplier, party_id, delta_paisa ≠ 0, reason, occurred_at?}`. Every adjustment is written to the audit log.

**FR-PAY-04 (AMB-02).** The requirement's title and text disagree. A payment reduces the balance of the party it is recorded against, customer or supplier, so both readings are met. This still needs stakeholder confirmation.

## Finance and reports (FR-FIN-01, FR-FIN-03, FR-REPORT-01..06)

| Method | Path | Auth | Query | Response |
|---|---|---|---|---|
| GET | `/finance/dashboard` | Shop | — | Today's sales, expenses, cash received and credit sales; customer dues; supplier outstanding; cash balance; `*_known` flags |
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
| POST | `/voice/transcriptions` | Shop | multipart `audio` (≤ 15 MB, any format ffmpeg can decode) | `VoiceDraftOut` | VOICE-001 (empty); 422 VOICE-002 (unclear speech, low confidence); 503 VOICE-003 (model unavailable or timed out) |
| POST | `/voice/parse` | Shop | `{text}` | `VoiceDraftOut` | VOICE-001 |
| POST | `/invoices` | Shop | multipart `image` (JPG/PNG/WEBP, checked by content, ≤ 10 MB) | 201 `InvoiceOut` (`verified: false`) | 415 OCR-002; 413 OCR-003; 422 OCR-004 (nothing readable); 503 OCR-005 |
| GET | `/invoices/{id}` | Shop | — | `InvoiceOut` | |
| POST | `/invoices/{id}/confirm` | Shop | `{invoice_number, invoice_date, transaction: TransactionIn}` (fields the merchant has corrected) | 201 `TransactionOut` (purchase, `source: ocr`) | OCR-006/007/011; all transaction errors |
| POST | `/invoices/{id}/reject` | Shop | — | `InvoiceOut` (`REJECTED`, nothing saved) | 409 if already confirmed |
| GET | `/insights?lang=bn\|en` | Shop | — | `InsightOut[]` | 422 AI-002 (not enough data) |
| GET | `/finance/cash-flow-forecast?days=1..90` | Shop | — | `ForecastOut` (`is_estimate: true`) | 422 FIN-004 (fewer than 7 days of history) |

`VoiceDraftOut` fields:
- `status`: `requires_confirmation` or `requires_clarification`.
- `processing_id`, `transcription`, `transcription_confidence`, `extraction_confidence`.
- `extracted_data`: `{kind, customer {id, name, matched}, product {…}, quantity, unit, unit_price_paisa, total_paisa, paid_paisa, due_paisa}`.
- `validation`: `{is_valid, requires_clarification, missing_fields, warnings, error_ids}`.

How the voice draft is built:
- Customer and product IDs are filled in only when the name matches a record in the caller's own shop.
- `error_ids` can contain VOICE-005 (missing field), VOICE-006 (low confidence or a warning), VOICE-007 (product not matched), VOICE-008 (customer not matched) and VOICE-009 (paid amount more than the total).
- To save the reviewed draft, the client calls `POST /transactions`.

`InsightOut`: `{id, category sales|inventory|dues|cashFlow|alerts, title, description, period, recommendation, explanation, priority, generated_at, supporting_metric, is_estimate}`.

`ForecastOut`: `{days, expected_collections_paisa, expected_cash_sales_paisa, upcoming_supplier_payments_paisa, expected_requirement_paisa, available_cash_paisa, available_cash_known, shortfall_paisa, confidence, is_estimate, method}`.

Each AI call is recorded in `ai_processing_records` with the model name, input hash, output or error, and duration.

## Notifications (FR-NOTIF-01..04)

| Method | Path | Auth | Response |
|---|---|---|---|
| GET | `/notifications?refresh=true` | Shop | `NotificationOut[]`: `{id, type, target_id, target_name, amount_paisa, created_at, read_at}` |
| POST | `/notifications/{id}/read` | Shop | `NotificationOut` |

- **Types:** `low_stock`, `customer_due`, `supplier_outstanding` (a balance reminder, since there are no due dates, Q-04) and `cash_flow` (shortfall in the 7-day estimate).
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
| **OCR Confirm Wiring** | Flutter `InvoiceVerificationScreen` should call `POST /invoices/{id}/confirm` directly when online (or attach `invoice_id` in sync) rather than leaving `invoice_records.status == 'EXTRACTED'`. | Closes `AMB-34`. |
| **Shop Logo Upload** | Add `POST /shop/logo` (or multipart on `/shop`) and return `logo_url` on `ShopOut`. | Completes `FR-SHOP-01/02`. |
| **Admin Platform Config & Monitoring** | Add `GET/PATCH /admin/config`, `GET /admin/health` (DB, Whisper, Tesseract, sync failure metrics), `GET /admin/registrations` monitoring, and `shop_member_status` on `AdminUserOut`. | Completes `AR-ADM-02`, `AR-ADM-03`, and `AR-ADM-07`. |
| **Server Backup Status** | Add `GET /backup/status` for Owner `DataBackupScreen`. | Completes `FR-SEC-02`. |
| **User Settings Persistence** | Persist `ai_consent` and `preferred_locale` via `PATCH /auth/me/preferences` (or user settings endpoint). | Completes `NFR-05.4` & `GAP-14`. |
