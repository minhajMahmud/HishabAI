# Requirement Ambiguity & Gap Report

Source: `docs/SRS.pdf` (SRS Draft-1). No requirement has been removed or changed. Each item lists a **proposed working assumption** that later phases use until a stakeholder decides otherwise. Assumptions are marked so they can be reversed.

## 1. Reviewer annotations found in the SRS PDF (RA)

The PDF has red highlights, yellow highlights and handwritten blue notes (Banglish). **The SRS does not explain what the colours mean.** The notes mention behaviour that is "currently" present (e.g. "now there is only a 'say again' option"). That suggests a reviewer tested an existing prototype that is **not in this repository**.

Working assumption: every highlighted requirement **stays in scope**. Blue notes are treated as UI clarifications. Q-01 asks the stakeholder to confirm the colour meaning.

| ID | Location | Mark | Text marked / note (English translation) | Working interpretation |
|---|---|---|---|---|
| RA-01 | FR-AUTH-03 | Yellow | Whole requirement | Keep. Reset channel still open (AMB-03) |
| RA-02 | FR-SHOP-01 | Red | "Shop description" | Keep, as an optional field (Shop table already marks it optional) |
| RA-03 | FR-TRANS-04 | Red + note | Red: "Search transactions", "Filter by transaction type", "Filter by product". Note: 1) If the customer has an account, record the transaction with the customer's name. 2) For a normal (walk-in) transaction, don't add a customer name; just show the transaction. 3) If the customer has an account, view the transaction details from their khata. 4) Normal transactions are viewed only in the "লেনদেন দেখুন" (View transactions) frame; no further detail, since they don't form a sequence in one account. | Keep all filters. Two sale flows: **customer sale** (linked to khata) and **walk-in sale** (`customer_id` NULL). Customer transaction details open from SCR-CUST-04; walk-in details stay in SCR-TRANS-01/04 |
| RA-04 | FR-TRANS-05 | Red | "correct or" | Keep both correct and cancel; rules in AMB-10 |
| RA-05 | FR-TRANS-06 | Yellow ×3, Red ×1 + note | Red: "If the required information is missing system will ask for clarification". Note: right now there is only an "আবার বলুন" (Say again) option; the AI doesn't ask the merchant to repeat. This must be added, conditionally. | SCR-AI-02 shows a **field-specific clarification prompt** when a required field is missing, plus "Say again" when audio is unclear |
| RA-06 | FR-INV-01 | Red | "Category" | Keep; category required per Product table (AMB/GAP-05 enum) |
| RA-07 | FR-INV-05 | Red | "adjustment reason…", "adjustment history…" | Keep both |
| RA-08 | FR-INV-06 | Note | "Update product price must be added." | SCR-INV-03 edit mode supports price update; each change writes price history |
| RA-09 | FR-OCR-02 | Note | "Add a frame: after scanning, the product list, quantity and purchase price (ক্রয় মূল্য) appear, and it asks for the selling price (বিক্রয় মূল্য)." | SCR-AI-04 shows extracted line items with purchase price and asks for the selling price of each (required for new products, pre-filled for existing ones) |
| RA-10 | FR-SUP-01 | Note | "An 'Add new supplier' page is needed." "Suppliers also have history; manage their khata like customers." | SCR-SUP-02 Add Supplier; SCR-SUP-03 supplier khata mirrors the customer ledger |
| RA-11 | FR-SUP-02 | Note | "Supplier transactions will appear on the main transaction page." | SCR-TRANS-01 lists supplier purchases and payments, with a filter |
| RA-12 | FR-PAY-07 | Red | Whole requirement | Keep; see AMB-11 |
| RA-13 | FR-NOTIF-04 | Red | "Upcoming product demands for any specific trends (Example. Event calendar, prior event trends)" | Keep; data source is GAP-10. Deferred to P05 |
| RA-14 | FR-REPORT-02, -03, -06 | Red | Whole requirements | Keep |
| RA-15 | FR-CUST-02 | Red | "edit" | Keep edit |
| RA-16 | FR-SUP-04 | Yellow | Whole requirement | Keep; table missing (GAP-06) |

## 2. Ambiguities and conflicts (AMB)

| ID | Requirement(s) | Issue | Working assumption |
|---|---|---|---|
| AMB-01 | FR-PAY-03 | "record payments **received from** supplier". Merchants pay suppliers | Treat as payment **made to** supplier (`payment_type = SUPPLIER_PAYMENT`) |
| AMB-02 | FR-PAY-04 | Titled "Supplier Due Update" but text says "customer's outstanding due" | Treat as supplier outstanding update |
| AMB-03 | FR-AUTH-03 | Recovery channel (SMS OTP, email link) not specified | UI supports identifier entry → code verification → new password; channel decided in backend phase |
| AMB-04 | FR-AUTH-04, NFR-02.3 | Logout effect on unsynced local data not specified | Logout keeps unsynced records and warns if any are pending |
| AMB-05 | FR-AUTH-01 vs User fields | FR says mobile **or** email; User table marks mobile Required = Yes, email Conditional | Mobile required, email optional (data table is more specific) |
| AMB-06 | User `password` vs ERR-AUTH-010 | Field rule: upper + lower + digit + special; error message: "at least one letter and one number" | Apply stricter field rule; update ERR-AUTH-010 text to match |
| AMB-07 | Field tables vs error matrix | Shop name 100 vs ERR-SHOP-003 150; shop address 255 vs ERR-SHOP-008 500; shop description 500 vs ERR-SHOP-015 1000; customer address 255 vs ERR-CUST-005 500; supplier address 255 vs ERR-SUP-005 500 | Use field-table limits (DB-level); fix error texts |
| AMB-08 | FR-CUST-01 vs NFR-10.4 | "Current outstanding due" entered on customer form, but due must be computed from records; ERR-CUST-006/007 say "Opening Due" | Form field = **opening due**, saved as first ledger entry; current due always computed |
| AMB-09 | FR-TRANS-02, Transaction `transaction_type` | Enum values never listed (examples: CREDIT_SALE, SALE). "Payment received" overlaps the Payment entity | Proposed enum: `SALE`, `CREDIT_SALE`, `PURCHASE`, `CREDIT_PURCHASE`, `EXPENSE`; "Payment received" goes through the Payment flow (SCR-PAY-01), linked from the transaction type picker |
| AMB-10 | FR-TRANS-05 | "where permitted" not defined | Correction = cancel + re-enter (reversing entries); allowed same day and while not causing negative stock; full audit |
| AMB-11 | FR-PAY-07 | "in authorized way", but only one role exists | Require password/PIN re-entry before saving an adjustment |
| AMB-12 | FR-FIN-01, Cash Flow 4.6 | "Current cash balance… calculated from defined cash-in/cash-out rules"; rules and opening cash not defined | Cash balance = opening cash + cash sales + customer payments − cash purchases − supplier payments − expenses (method CASH). Opening cash captured in shop setup (GAP-17) |
| AMB-13 | FR-FIN-03 | COGS method not defined | COGS = Σ(sold qty × product purchase price effective at sale date), using price history |
| AMB-14 | FR-INV-03 vs FR-NOTIF-01 | "falls below" vs "reaches or falls below" | Use ≤ for both |
| AMB-15 | FR-SYNC-05, NFR-05.3, AS-08, AI Processing `model_name` example "Gemini-…" | Offline voice→JSON needs on-device STT and parsing; example names a cloud model; architecture diagram says "Local AI Processing" | Offline: store audio/transcript locally, mark PENDING, parse when online, unless an on-device model ships. Decide in P05 (ADR) |
| AMB-16 | FR-SEC-02 | Backup frequency, retention, merchant-visible restore unspecified | Server-side daily backup; SCR-DATA-01 shows last backup status only |
| AMB-17 | NFR-04.4 | Timeout value not configured | 30 min inactivity → re-authentication (configurable) |
| AMB-18 | NFR-05.4 | How "authorization" for external AI is captured | Explicit consent toggle in settings, off by default |
| AMB-19 | NFR-14.1 | Minimum Android version not set | Flutter default minSdk until the team decides |
| AMB-20 | Product `selling_price` vs ERR-INV-009 | ≥ 0 vs > 0 | > 0 (error matrix is the business rule) |
| AMB-21 | OCR Record `image_format` vs ERR-OCR-002 | JPG/JPEG/PNG/WEBP vs "JPG, PNG, or PDF" | Accept JPG, JPEG, PNG, WEBP; PDF pending decision |
| AMB-22 | Inventory Transaction | `quantity_change > 0` with movement `ADJUSTMENT` cannot express decrease | Add direction (IN/OUT) or allow signed adjustment; decide with GAP-07 |
| AMB-23 | Shop `owner_user_id` | One user may own several shops? §1.7.8 excludes enterprise multi-business | One shop per merchant in v1 |
| AMB-24 | Voice Input `user_id` "must belong to the shop" | Implies several users per shop; none defined | Only the owner belongs to the shop |
| AMB-25 | ERR-PAY-006 / -007 | Payment cannot exceed due, so advance payments are impossible | Keep rule; advance payment out of scope |
| AMB-27 | Name regex `^[\p{L} .'-]{1,100}$` (User, Shop owner, Customer, Supplier contact) | `\p{L}` excludes Bangla vowel signs (category M), so "রহিম" fails | Implementation adds `\p{M}` (and `\p{N}` for shop names already allowed). Same fix needed server-side |
| AMB-28 | ERR-AUTH-012 vs ERR-AUTH-013 | Separate "account not found" on login reveals which mobiles are registered | Login returns ERR-AUTH-012 for both. ERR-AUTH-013 unused |
| AMB-26 | Document structure | §1.9 persona after §2; data-field section numbers repeat (2.1, 3.1…); AS-16 missing; "5.9 OCR Verification" table holds offline-sync fields; FR-SYNC-05 heading prefixed by "." | Editorial only. This analysis references tables by title |

## 3. Gaps (GAP)

| ID | Gap | Impact | Handling |
|---|---|---|---|
| GAP-01 | No customer accounts, login or self-service | No Customer Panel can be built from SRS evidence | Prompt 02 does not build a Customer Panel (ADR-005). Needs a new SRS requirement first |
| GAP-02 | No Admin role (who deactivates users `is_active`, views audit logs, handles support) | No admin panel | Not built. Ops tasks are done directly on the server until specified |
| GAP-03 | No staff / multi-user per shop | Single-user app | Not built |
| GAP-04 | No due date / payment terms on credit sales or supplier purchases | "Overdue" (FR-NOTIF-02, FR-AI-01) and "upcoming supplier payments" (FR-FIN-01, FR-NOTIF-03) can't be computed exactly | Proposed: optional `due_date` on credit transactions; until then "outstanding" is used |
| GAP-05 | Enums undefined: business_type, category, unit, transaction_type, notification_type, insight_type, adjustment reasons, expense categories | Validation lists unknown | Seed lists proposed in P02/P03, stored as config not hard-coded in screens |
| GAP-06 | No supplier ledger table (FR-SUP-04) | — | Mirror Customer Ledger 4.3 with `supplier_id` |
| GAP-07 | No stock adjustment record (reason, history) for FR-INV-05 | — | Inventory Transaction + `reason`, `note`, direction |
| GAP-08 | No price history table for FR-INV-06 | — | `product_price_history(product_id, purchase_price, selling_price, effective_from, changed_by)` |
| GAP-09 | No due adjustment record for FR-PAY-07 | — | Ledger entry type `ADJUSTMENT` + reason |
| GAP-10 | Event calendar data source for demand alerts (FR-NOTIF-04) | — | Deferred to P05; needs a data-source decision |
| GAP-11 | Audit Fields table lacks the `action_type` and entity fields that NFR-17.2 requires | — | Separate `audit_log(user_id, action_type, entity, entity_id, timestamp, diff)` |
| GAP-12 | ERR-REPORT-007 "export failed" but no export FR or format | — | Export not built until specified |
| GAP-13 | Expense transactions have no product; expense category/payee fields missing | Manual expense form incomplete | Expense = amount + category + note + method |
| GAP-14 | Language switch implied by NFR-07.3 ("selected language") but no settings FR | — | SCR-SET-01 language toggle (bn/en) |
| GAP-15 | Notification delivery (in-app vs push) undefined | — | In-app notification center first; push decided later |
| GAP-16 | Customer/supplier/product reactivation flow not described | — | Reactivate action on detail screens |
| GAP-17 | No opening cash balance field | Cash balance (FR-FIN-01) needs a starting point | Optional field in shop setup |

## 4. Questions for the stakeholder (blocking for later phases)

1. **Q-01:** What do the red and yellow highlights in SRS Draft-1 mean (remove, change, not yet built, priority)?
2. **Q-02:** Is a customer-facing panel wanted? If so, the SRS needs FRs for customer accounts (GAP-01).
3. **Q-03:** Will there be staff or admin users (GAP-02, GAP-03)?
4. **Q-04:** Should credit transactions carry a due date (GAP-04)?
5. **Q-05:** Which channel should password reset use: SMS OTP or email (AMB-03)?
6. **Q-06:** Can offline voice wait for connectivity to be parsed, or must parsing work on-device (AMB-15)?
7. **Q-07:** Where is the prototype the reviewer tested (RA-05 note)? Should any of its code be reused?

## 5. Customer Panel scope request (Part 02, 2026-12-02): BLOCKED

**Verification result:** SRS Draft-1 defines a *Customer record managed by the Merchant* (FR-CUST-01..04, Customer fields §3.1). It does **not** define a Customer who logs into HishabAI. Part 02 (Customer Panel UI) is therefore stopped until the stakeholder approves added scope.

Requirements missing from the SRS that a Customer Panel would need:

| # | Missing requirement | Why needed |
|---|---|---|
| CP-01 | Customer account entity and its link to merchant-held Customer records (one person may be a customer of several shops) | Identity: Customer table has no `user_id`/credentials |
| CP-02 | Customer registration, login, password reset, logout FRs | FR-AUTH-01..04 name only the merchant |
| CP-03 | Customer-side permissions: which records are visible (ledger, transactions, payments, invoices/receipts) and which are editable (profile?) | No customer column in any FR |
| CP-04 | Merchant consent / opt-in to share ledger data with the customer | NFR-05.2 forbids exposing customer data to other parties; sharing rules undefined |
| CP-05 | Linking/verification flow (e.g. mobile OTP matches the merchant's customer mobile) | Prevents a person claiming someone else's khata |
| CP-06 | Customer-facing notifications (due reminders sent *to* the customer) and channel | FR-NOTIF-02 notifies the **merchant** only; Notification `user_id` → User |
| CP-07 | Invoice/receipt entity for sales | SRS invoices are supplier invoices (FR-OCR); no sales-receipt entity |
| CP-08 | Customer-panel NFRs (performance, privacy, offline expectations) | NFR-01..19 target the merchant app |

Options: (a) keep Customer Panel out of scope and run Prompt 02 as re-scoped in ADR-005 (foundation/auth/shop for Merchant); (b) stakeholder writes CP-01..08 into the SRS, then Part 02 resumes.

---

## 6. Updated Role, RBAC, Financial & Sync Ambiguity & Risk Report (2026-12-03)

> **Context:** Following the implementation of Phase 08, Phase 3 (Customer Portal prototype), and Alembic `0003..0004` (Worker + Admin prototype), a full architecture and code audit identified the following **new ambiguities, data-isolation risks, and technical gaps** against the Part 01 target specification.

### 6.1 Security & Data-Isolation Risks (`RISK-*`)

| ID | Area | Observed Risk in Current Codebase | Severity | Mitigation Required |
|---|---|---|---|---|
| **RISK-01** | **Backend Read-Permission Bypass** | `backend/app/api/customers.py`, `products.py`, and `transactions.py` (`GET /customers*`, `GET /suppliers*`, `GET /products*`, `GET /transactions*`, `GET /payments`) use `CurrentStaffShop` with **no permission check**. Any active worker—even with `permissions = []`—can read full transaction lists, customer/supplier ledgers, and product purchase-price history (`price_history`). | **High** | Enforce granular `*.view` permissions (`transaction.view`, `customer.view`, `inventory.view`, `supplier.view`, `payment.record`) on all read endpoints. |
| **RISK-02** | **Push-Only Sync (Multi-Device Divergence)** | `SyncService` (`POST /sync/operations`) only uploads operations from device → server; there is **no pull/delta sync** (`GET /sync/pull`). A Shop Worker and Shop Owner on separate devices never see each other's offline/online sales, payments, or stock movements in local SQLite, risking overselling and stale dues. | **High** | Design and implement authenticated, shop-scoped pull/delta sync + initial device bootstrap in Part 09, scoped to the caller's permitted entities. |
| **RISK-03** | **Offline Cache & Revoked Worker Access** | `SqfliteMerchantOperationsRepository` caches shop records locally by `shop_id`. If a worker is deactivated (`ShopMember.status='inactive'`) or removed, or a shop is suspended, the worker's device still holds cached local shop data and can queue offline mutations until the next network call. | **Medium** | Clear/lock shop-scoped local cache when the backend returns `401`, `403 ERR-SHOP-403`, or `404 ERR-SHOP-404` on `/shop`, and enforce local `MerchantOperationsController` permission checks on all write methods. |
| **RISK-04** | **Unconsented Re-attachment of Detached Worker** | In `backend/app/services/shops.py:135-138`, if a `worker` user has no current `ShopMember` row, any Shop Owner who knows their mobile number can attach them as `status="active"` immediately without an invitation code or worker consent. | **Medium** | Require explicit worker invitation acceptance (or opt-in consent) even when attaching an existing unattached `worker` account. |
| **RISK-05** | **Customer Portal Cross-Shop Linking Privacy** | `backend/app/api/customer_portal.py` links a Customer account to any shop where `customers.phone == user.mobile` without Shop Owner opt-in (`CP-04`) or shop-side phone verification (`CP-05`). A clerk mistyping a phone number exposes that customer's khata to another person. | **High (if Customer Portal kept)** | Either disable Customer registration/portal per Part 01 §2.E, or add shop-side verification/consent before linking (`CP-04`, `CP-05`). |
| **RISK-06** | **In-Memory Session Tokens & Plaintext Local SQLite** | `ApiClient` (`api_client.dart`) keeps JWT access and refresh tokens in memory only; closing the app forces re-login and prevents offline-first startup with a cached session. Conversely, local SQLite (`hishab_ai.db`) has no OS-level encryption. | **Medium** | Store tokens in platform secure storage (`flutter_secure_storage`) and bind cached offline unlock to local PIN/biometric or timeout policy. |
| **RISK-07** | **Expense Bundled Under Purchase Permission** | `backend/app/api/transactions.py:26` and `sync.py:89` map both `purchase` and `expense` to `"purchases"`, and `ManualTransactionScreen` exposes Expense whenever `purchases` is granted. Workers permitted only to receive stock can record cash expenses. | **Medium** | Separate `expense.manage` (or granular `transaction.create` + `purchase.manage`) from supplier purchases. |
| **RISK-08** | **Missing Worker Attribution in Transaction/Payment UI** | `Transaction.created_by` and `Payment.created_by` exist in PostgreSQL, but `TransactionOut` and `PaymentOut` schemas do not return `created_by` / actor name, and local SQLite `transactions`/`payments` tables do not store `created_by`. Owners cannot see which worker recorded an entry. | **Medium** | Add `created_by` / `actor_name` to API responses and local SQLite schema v4. |

### 6.2 Ambiguities & Unresolved Product Decisions (`AMB-29..36`, `Q-08..14`)

| ID | Area | Ambiguity / Conflict | Proposed Resolution / Options |
|---|---|---|---|
| **AMB-29** | **Customer Portal Conflict (`§2.E` vs Phase 3)** | Part 01 §2.E instructs *not* to build a Customer login portal unless the original SRS requires one (SRS Draft-1 does not). However, Phase 3 already built `CustomerShell` and `/customer/*`. | **Decision needed (`Q-08`):** (a) Ratify Customer Portal via formal SRS amendment (`CP-01..08`) and add owner consent, OR (b) disable Customer self-registration in `RegistrationScreen` and `/auth/register`. |
| **AMB-30** | **Merchant Phone Verification** | Part 01 §6 specifies `Registration → Account verification → Shop creation`. Currently, `PhoneVerificationScreen` runs only for `customer`, not `owner`. | **Decision needed (`Q-09`):** Require OTP verification for Merchants before `ShopSetupScreen` (depends on SMS provider `Q-05`), or keep immediate shop setup. |
| **AMB-31** | **Granular Permissions vs Coarse 10-Permission Model** | Part 01 §4 lists 15 granular permissions (`transaction.view/create/edit/delete`, `customer.view/create/edit`, `inventory.view/manage`, `purchase.manage`, `payment.record`, `report.view`, `finance.view`, `worker.manage`, `shop.settings.manage`), while code uses 10 coarse module strings. | Adopt the granular permission taxonomy in Part 09, keep `worker.manage` & `shop.settings.manage` Owner-only, and migrate existing `shop_members.permissions` deterministically. |
| **AMB-32** | **Worker Access to Sensitive Finance / Cancel / Due Adjust** | Part 01 §4 marks `Financial overview` as "Restricted" for workers and includes `transaction.edit`/`transaction.delete`. Current backend hardcodes cancel, correct, due adjustment, P&L, dashboard, insights, and forecast as `CurrentShop` (Owner-only). | Keep `due.adjust` and `finance.view` off by default for workers; allow `transaction.edit` / `transaction.delete` only if explicitly granted by the owner (with mandatory reason + audit). |
| **AMB-33** | **Offline Conflict Resolution for Multi-Device Edits** | When Owner and Worker both work offline and sync later: e.g., two workers sell the last 5 units of rice (`ERR-TRANS-019`), or a worker records a payment against a due that was adjusted offline (`ERR-PAY-006`). | Server already returns `retryable: false/true` `FAILED` per op, **but** Flutter `SyncStatusScreen` lacks conflict-resolution UI (e.g., edit/retry/discard failed outbox items). |
| **AMB-34** | **OCR Purchase Confirmation Flow** | Flutter `InvoiceVerificationScreen` sends confirmed OCR purchases to `TransactionConfirmationScreen` (saved as `transaction.create` manual/sync), leaving server `invoice_records.status == 'EXTRACTED'` instead of calling `POST /invoices/{id}/confirm`. | Wire online OCR confirmation to `POST /invoices/{id}/confirm` (or include `invoice_id` in `transaction.create` sync payload) so `invoice_records` transitions to `CONFIRMED`. |
| **AMB-35** | **Customer Due Calculation & Rounding** | Line totals round half-up per line (`ROUND_HALF_UP`), and customer/supplier dues are summed from `ledger_entries`. Discount/return/partial-refund flows are not specified in SRS Draft-1. | Keep no-refund rule (cancellation only per FR-TRANS-05) unless stakeholder adds partial returns/discounts. |
| **AMB-36** | **Admin Exceptional Support Access** | Part 01 §2.D states exceptional admin access to shop records (if ever needed) must be authorized, limited, and auditable. Currently admin has **zero** financial access. | Keep zero financial access in v1; if future support debugging requires read access, design a time-bound, owner-consented support-token flow logged in `audit_logs`. |

### 6.3 Updated Stakeholder Questions (`Q-08..14`, supplementing `Q-01..07`)

8. **Q-08 (Blocking Part 02 / Auth):** Should the already-prototyped **Customer Portal** (`CustomerShell`, `/customer/*`, customer registration toggle) be formally ratified into the SRS with consent rules (`CP-04/05`), or disabled to strictly match SRS Draft-1 and Part 01 §2.E?
9. **Q-09 (Blocking Part 03):** Must newly registered **Merchants** verify their mobile number via OTP (`PhoneVerificationScreen`) *before* creating a shop (`AR-REG-01`), or remain unverified until `Q-05` SMS integration is ready?
10. **Q-10 (Blocking Part 04/09):** Should **Shop Workers** be allowed to receive `finance.view`, `ai.insights.view`, `transaction.edit`, and `transaction.delete` permissions if explicitly toggled on by the Shop Owner, or should those remain permanently Owner-only?
11. **Q-11 (Blocking Part 06/09):** Does the **Admin Portal** require live Platform Configuration (feature flags, global timeouts, seed categories) and System Health Monitoring (AI model status, sync failure rates) in v1, or only User/Shop status & Audit Logs?
12. **Q-12 (Blocking Part 04/09):** How should **multi-device offline sync conflicts** (e.g., concurrent stock depletion or stale due balance between Owner and Worker devices) be resolved in the UI (`SyncStatusScreen`)?
13. **Q-13 (Blocking Part 03/04):** Should Shop Owners see **which worker (`created_by`)** recorded each transaction, payment, and stock adjustment in the Flutter UI and reports?
14. **Q-14 (Blocking Part 04):** For `ManualTransactionScreen`, when should multi-line item entry (supported by backend `TransactionIn.items[]`) be added to the Flutter UI?
