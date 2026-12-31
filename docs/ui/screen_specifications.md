# Screen Specifications

Each screen has the 21 required fields. Fields marked **default** use the rules in §0. Error IDs refer to the SRS Error Message Mapping Matrix. API paths are **planned** (backend phase), prefixed `/api/v1`.

## 0. Defaults (apply unless a screen overrides)

- **Role / Panel:** Merchant / Merchant Panel (ADR-003).
- **Permissions:** authenticated merchant; data scoped to own `shop_id` (NFR-04.5).
- **Loading:** skeleton via `StateView`; long AI operations show progress text.
- **Empty:** `StateView` empty with illustration, Bangla message, primary action.
- **Error:** `StateView` error with matrix message + Retry; field errors inline (NFR-18.3); unknown → ERR-SEC-006.
- **Offline:** reads from local store with `OfflineBanner` (NFR-02.2); writes queued with client UUID and `SyncBadge` (NFR-03, NFR-16.1). Screens that need the server say so.
- **Responsive:** phone portrait; ≥ 600 dp two-pane where list/detail; text scale 1.3× safe.
- **Input conventions:** amounts via `AmountField` (Decimal 12,2, ≥ 0 unless stated); mobile `^01[3-9]\d{8}$`; names trimmed.

---

## Shared entry (pre-login): shared system components

### SCR-AUTH-01 Login
1. ID: SCR-AUTH-01 · 2. Role: Merchant (unauthenticated) · 3. Panel: Shared entry · 4. Name: Login
5. Purpose: one login for every account type (customer, shop keeper / merchant, worker, admin). No role choice: the server's `user.role` decides which portal opens. 6. SRS: FR-AUTH-02, NFR-04.1, NFR-04.2
7. Entry: app start without session; after logout/registration/reset.
8. Layout: logo, title, two fields, primary button, links below.
9. Widgets: AppTextField ×2, AppButton, text links, language toggle.
10. Actions: log in; go to registration; forgot password; switch bn/en.
11. Inputs: mobile or email; password.
12. Validation: identifier required and valid mobile or email (ERR-AUTH-003/004/006); password required (ERR-AUTH-008).
13. Permissions: public.
14. Data: none locally; stores session token in secure storage.
15. API: `POST /auth/login`.
16. Loading: button spinner, inputs disabled. 17. Empty: n/a.
18. Error: ERR-AUTH-012, -013, inactive account "This account is inactive.", ERR-SYNC-002 when offline.
19. Offline: login needs the server; show ERR-SYNC-002. (Re-open with a valid cached session works offline.)
20. Responsive: centred card max 420 dp.
21. Acceptance: valid credentials reach Shell (or Shop setup if no shop); invalid shows ERR-AUTH-012; no password logged or stored in plaintext.

### SCR-AUTH-02 Registration
1. SCR-AUTH-02 · 2. Merchant (unauthenticated) · 3. Shared entry · 4. Registration
5. Create an account. One form with an **Account type** dropdown (icon, name, description): Customer, Shop Keeper, Merchant. Fields appear after a type is chosen; typed values stay when the type changes. Shop Keeper (`role: owner`) also enters shop name, address and category; the app creates the shop with `POST /shops` right after `POST /auth/register`, so the setup wizard (SCR-SHOP-01) is skipped (if that create fails, the wizard opens as before). Merchant (`role: merchant`) is a supplier: no shop fields, and they get the Customer Portal screens read-only, fed from `/api/v1/merchant/shops*`: the shops that saved their mobile number as a supplier, what each bought from them, payments, and what each still owes them ("This shop owes you"; no online payment tile). Workers still join with an invitation code. The server accepts only `owner`, `customer` or `merchant` as `role` (422 otherwise). 6. FR-AUTH-01, NFR-04.3
7. Entry: Login → "Create account".
8. Layout: scrollable form, primary button, "Already have an account" link.
9. AppTextField ×5, password strength hint, AppButton.
10. Submit; back to login.
11. Full name; mobile; email (optional); password; confirm password.
12. Name `^[\p{L} .'-]{1,100}$` (ERR-AUTH-001/002); mobile required, valid, unique (ERR-AUTH-003/004/005); email valid, unique (ERR-AUTH-006/007); password 8–128 with upper, lower, digit, special (ERR-AUTH-008/009/010, AMB-06); match (ERR-AUTH-011).
13. Public. 14. None. 15. `POST /auth/register`.
16. Button spinner. 17. n/a. 18. Field errors inline; duplicate errors on the field.
19. Needs server; ERR-SYNC-002. 20. Centred max 480 dp.
21. Valid input creates an account and goes to Login (or straight to Shop setup if auto-login is chosen); every invalid case shows its matrix message next to the field.

### SCR-AUTH-03 Forgot password
1. SCR-AUTH-03 · 2. Merchant (unauthenticated) · 3. Shared entry · 4. Forgot password
5. Start recovery. 6. FR-AUTH-03 (AMB-03)
7. Entry: Login → "Forgot password".
8. Single field + button + explanation text.
9. AppTextField, AppButton.
10. Request reset code.
11. Mobile or email.
12. Required, valid format; unknown → ERR-AUTH-014.
13. Public. 14. None. 15. `POST /auth/password-reset/request`.
16–17. Button spinner; n/a. 18. ERR-AUTH-014. 19. Needs server. 20. Centred.
21. Known account moves to SCR-AUTH-04; unknown shows ERR-AUTH-014.

### SCR-AUTH-04 Password reset
1. SCR-AUTH-04 · 2. Merchant (unauthenticated) · 3. Shared entry · 4. Password reset
5. Set new password. 6. FR-AUTH-03
7. Entry: after SCR-AUTH-03.
8. Code field, two password fields, button.
9. AppTextField ×3, AppButton, resend link.
10. Submit; resend code.
11. Verification code; new password; confirm.
12. Code required; password rules as SCR-AUTH-02; match (ERR-AUTH-011); invalid/expired → ERR-AUTH-015.
13. Public. 14. None. 15. `POST /auth/password-reset/confirm`.
16–17. Spinner; n/a. 18. ERR-AUTH-015. 19. Needs server. 20. Centred.
21. Valid code and password update credentials and return to Login with a success message.

---

## Merchant Panel: operations

### SCR-DASH-01 Dashboard
1. SCR-DASH-01 · 2–3. default · 4. Dashboard (Home tab)
5. Show today's financial position and primary actions. 6. FR-FIN-01, FR-INV-03, FR-AI-01, NFR-06.2, NFR-01.1
7. Entry: Shell tab 1 (default after login).
8. App bar (shop name, sync badge, bell) · 5 quick-action tiles · stat grid · low-stock strip · insight card.
9. StatCard ×7, quick tiles, MoneyText, insight card, SyncBadge, notification bell with count.
10. Open Sale/Purchase/Expense entry, Customer Due, Inventory, notifications, insight, pull-to-refresh.
11. None. 12. n/a. 13. default.
14. Today's sales, today's expenses, cash received, credit sales, outstanding customer dues, cash balance (AMB-12), upcoming supplier payments (GAP-04), low-stock products, latest insight.
15. `GET /dashboard/summary?date=`.
16. Skeleton cards. 17. New shop: zero values plus "Record your first sale" CTA.
18. ERR-FIN-001 on the card area; other cards still show.
19. Computed from local store; banner "Offline: figures include unsynced entries".
20. Grid 2 columns phone, 4 columns tablet.
21. All seven FR-FIN-01 values match recorded data; five NFR-06.2 functions reachable in one tap; loads ≤ 3 s online.

### SCR-CUST-01 Customer list
1. SCR-CUST-01 · 2–3. default · 4. Customer list (Khata tab)
5. Find customers and see dues. 6. FR-CUST-02, FR-SYNC-01
7. Shell tab 4; dashboard "Customer Due" tile.
8. Search bar · total due header · list · FAB "+".
9. SearchBar, StatCard (total due), list rows (name, mobile, due MoneyText), filter chip active/inactive.
10. Search, open details, add customer, toggle inactive.
11. Search text. 12. Empty search on submit → ERR-CUST-008.
13. default. 14. Customers with computed due.
15. `GET /customers?q=&active=`.
16. default. 17. "No customers yet" + Add. No result → ERR-CUST-009.
18. default. 19. Local list readable offline (FR-SYNC-01). 20. Two-pane list/details on tablet.
21. Search by name or mobile works including Bangla names; dues shown equal ledger totals.

### SCR-CUST-02 Add / edit customer
1. SCR-CUST-02 · 2–3. default · 4. Add / edit customer
5. Create or update a customer record. 6. FR-CUST-01, FR-CUST-02
7. Customer list "+"; details "Edit"; EntityPicker "Add new".
8. Form + save button.
9. AppTextField ×3, AmountField (opening due, create only).
10. Save, cancel.
11. Name; mobile (optional); address (optional); opening due (create only, AMB-08).
12. Name required/valid (ERR-CUST-001/002); mobile valid (ERR-CUST-003), unique in shop (ERR-CUST-004); address ≤ 255 (ERR-CUST-005, AMB-07); opening due number ≥ 0 (ERR-CUST-006/007).
13. default. 14. Customer.
15. `POST /customers`, `PATCH /customers/{id}`.
16. Button spinner. 17. n/a. 18. Inline field errors; save fail ERR-SEC-005.
19. Saved locally with PENDING badge. 20. Single column, max 600 dp.
21. Valid customer appears in list; opening due becomes the first ledger entry; edits audited.

### SCR-CUST-03 Customer details
1. SCR-CUST-03 · 2–3. default · 4. Customer details
5. Show profile, due and full history. 6. FR-CUST-02, FR-CUST-03
7. Customer list row.
8. Header (name, mobile tap-to-call, due) · actions row · history list.
9. MoneyText, AppButton row (Receive payment, New sale, Khata, Edit), list.
10. Edit, deactivate/reactivate (ConfirmDialog), receive payment, new credit sale, open khata.
11. None. 12. Deactivate blocked if due > 0 (ERR-CUST-011).
13. default. 14. Customer, transactions, payments.
15. `GET /customers/{id}`, `GET /customers/{id}/transactions`, `POST /customers/{id}/deactivate`.
16. default. 17. "No transactions yet". 18. ERR-CUST-010 if deleted/not found.
19. Local data offline. 20. Detail pane on tablet.
21. History shows every transaction and payment for this customer, newest first; deactivation rule enforced.

### SCR-CUST-04 Customer ledger (khata)
1. SCR-CUST-04 · 2–3. default · 4. Customer ledger
5. Show the running ledger. 6. FR-CUST-04, FR-PAY-02, FR-PAY-05; RA-03
7. Customer details "Khata".
8. Summary card (total transaction, total paid, outstanding, last transaction) · ledger rows (date, type, debit, credit, balance) · bottom actions.
9. StatCard ×4, LedgerRow list, AppButton (Receive payment, Adjust due).
10. Receive payment → SCR-PAY-01; adjust → SCR-PAY-03; open row → SCR-TRANS-04.
11. Date range filter. 12. End ≥ start (ERR-REPORT-003).
13. Read only. 14. Customer Ledger 4.3 entries.
15. `GET /customers/{id}/ledger`.
16. default. 17. "No entries". 18. default.
19. Local entries plus pending ones with SyncBadge. 20. Table layout ≥ 600 dp.
21. Totals equal the sums of the entries; `balance_after` is continuous; the FR-PAY-02 example (4,000 − 2,000 = 2,000) reproduces.

### SCR-TRANS-01 Transaction list
1. SCR-TRANS-01 · 2–3. default · 4. Transaction list ("লেনদেন দেখুন")
5. Browse and filter all transactions. 6. FR-TRANS-04, FR-SUP-02; RA-03, RA-11
7. Shell tab 2.
8. Search · filter chips (date, type, customer, supplier, product) · grouped-by-day list.
9. SearchBar, filter sheet, list rows (type icon, party or "Walk-in", amount, SyncBadge).
10. Search, filter, clear filters, open details.
11. Search text; date range; type; customer; supplier; product.
12. Date range valid (ERR-REPORT-001..003).
13. Read only. 14. Transactions (customer, supplier, walk-in).
15. `GET /transactions?q=&from=&to=&type=&customer_id=&supplier_id=&product_id=&page=`.
16. default. 17. "No transactions" / ERR-REPORT-005 for empty filters. 18. default.
19. Local + pending. 20. Two-pane on tablet.
21. Every filter works alone and combined; supplier transactions included; 1,000 rows ≤ 3 s (NFR-01.2).

### SCR-TRANS-02 Manual transaction
1. SCR-TRANS-02 · 2–3. default · 4. Manual transaction
5. Enter a sale, purchase, expense or credit transaction. 6. FR-TRANS-02, FR-SYNC-01, NFR-03.1, NFR-06.1, NFR-10.1/10.2; AMB-09, GAP-13
7. Dashboard tiles (type preset); Transactions "+"; SCR-AI-02 fallback (pre-filled, NFR-15.4).
8. Type segmented control · party picker · item lines · totals · paid · method · Next.
9. Segmented control, EntityPicker (customer/supplier, optional for walk-in), item line (product picker, qty, unit price, line total), AmountField, payment method chips, DateField, notes.
10. Add/remove line, pick or add customer/product, Next → SCR-TRANS-03. "Payment received" opens SCR-PAY-01.
11. Type; customer (credit/customer sale) or supplier (purchase); items (product, qty, unit price); paid amount; method; date; notes. Expense: amount, category, note.
12. Type required (ERR-TRANS-001); product required (ERR-TRANS-002/003); customer required for credit sale (ERR-TRANS-004/005); qty > 0 (ERR-TRANS-006/007/008); unit price ≥ 0 (ERR-TRANS-009); total valid (ERR-TRANS-010); paid ≥ 0 and ≤ total (ERR-TRANS-011/012); date valid (ERR-TRANS-014); sale qty ≤ stock (ERR-TRANS-019); inactive customer/product rejected. Due computed, read-only.
13. default. 14. Products, customers, suppliers, stock.
15. none here (submit happens on SCR-TRANS-03).
16. n/a. 17. No products → "Add a product first" CTA. 18. Inline.
19. Fully works offline (local product/customer data). 20. Single column; item lines become a table ≥ 600 dp.
21. Each FR-TRANS-02 type can reach confirmation with only the needed fields; walk-in sale needs no customer; due = total − paid.

### SCR-TRANS-03 Transaction confirmation
1. SCR-TRANS-03 · 2–3. default · 4. Transaction confirmation
5. Verify before permanent save. 6. FR-TRANS-03, FR-TRANS-01, NFR-06.5, NFR-09.1, NFR-01.3
7. From SCR-TRANS-02 or SCR-AI-02.
8. Summary card (type, party, items, total, paid, due, method, date, source badge MANUAL/VOICE) · Confirm · Edit · Cancel.
9. Summary list, MoneyText, AppButton ×3, source badge.
10. Confirm (save), Edit (back with data), Cancel (discard).
11. None. 12. Server re-validation; duplicate → ERR-TRANS-020.
13. default. 14. Draft transaction.
15. `POST /transactions` with client UUID (idempotency, NFR-11.2).
16. Confirm spinner. 17. n/a. 18. ERR-TRANS-016; ERR-VOICE-010 on cancel.
19. Saved locally as PENDING, success shown, synced later. 20. Centred card.
21. Nothing persists before Confirm; one Confirm creates exactly one transaction, even on retry; stock, ledger and due update together; success message shows the new due.

### SCR-TRANS-04 Transaction details
1. SCR-TRANS-04 · 2–3. default · 4. Transaction details
5. Show one transaction; correct or cancel it. 6. FR-TRANS-04, FR-TRANS-05; AMB-10, RA-04
7. Transaction list, ledger rows.
8. Header (type, date, source, sync status) · items · amounts · audit trail · actions.
9. Detail list, SyncBadge, AppButton (Correct, Cancel transaction), ConfirmDialog.
10. Correct (cancel + pre-filled new entry), cancel (ConfirmDialog).
11. Cancel reason. 12. Not permitted → ERR-TRANS-018; not found → ERR-TRANS-017.
13. Restricted: correction only when the rule allows it.
14. Transaction, items, audit entries.
15. `GET /transactions/{id}`, `POST /transactions/{id}/cancel`.
16. default. 17. n/a. 18. ERR-TRANS-017/018.
19. Cancel of a PENDING local record removes it from the queue; a synced record's cancel is queued.
20. Detail pane on tablet.
21. Cancel reverses stock and ledger effects; the original record stays visible as cancelled; the audit entry shows user, action, time.

### SCR-INV-01 Inventory dashboard
1. SCR-INV-01 · 2–3. default · 4. Inventory dashboard
5. Stock overview, low stock, dead stock. 6. FR-INV-02, FR-INV-03, FR-INV-04
7. Dashboard tile; More → Inventory.
8. Stat cards (products, low, dead, stock value) · tabs Low stock / Dead stock / All.
9. StatCard, tabs, product rows with stock and minimum, dead-stock rows with days since last sale.
10. Open product, adjust stock, go to product list, add product.
11. None. 12. n/a. 13. Read only.
14. Products with stock; low = stock ≤ minimum (AMB-14); dead = no sale ≥ 21 days (AS-15).
15. `GET /inventory/summary`.
16. default. 17. "No products". 18. default. 19. Local. 20. Two-pane on tablet.
21. The FR-INV-02 oil example shows 7 bottles; low and dead lists match the rules.

### SCR-INV-02 Product list
1. SCR-INV-02 · 2–3. default · 4. Product list
5. Browse products. 6. FR-INV-01, FR-SYNC-01
7. Inventory dashboard "All products".
8. Search · category filter · list · FAB.
9. SearchBar, category chips, rows (name, unit, stock, selling price, status).
10. Search, filter, open, add.
11. Search; category; active toggle. 12. n/a.
13. default. 14. Products. 15. `GET /products?q=&category=&active=`.
16–18. default; ERR-INV-016 on missing record. 19. Local. 20. Two-pane.
21. Bangla and English names searchable; inactive products hidden by default.

### SCR-INV-03 Add / edit product
1. SCR-INV-03 · 2–3. default · 4. Add / edit product
5. Create product; update details and prices. 6. FR-INV-01, FR-INV-06; RA-08
7. Product list "+"; product details "Edit"; EntityPicker "Add new"; SCR-AI-04 new item.
8. Form + save.
9. AppTextField, category picker, unit picker, AmountField ×2, quantity field (minimum stock), status switch, opening stock (create only).
10. Save, cancel.
11. Name; category; unit; purchase price; selling price; minimum stock; status; opening stock (create only, becomes an ADJUSTMENT movement).
12. Name required/valid/unique (ERR-INV-001/002/003); category (ERR-INV-004); unit (ERR-INV-005); purchase price ≥ 0 (ERR-INV-006/007); selling price > 0 (ERR-INV-008/009, AMB-20); minimum stock ≥ 0 (ERR-INV-010/011); status (ERR-INV-012).
13. default. 14. Product, price history.
15. `POST /products`, `PATCH /products/{id}` (price change writes history).
16–18. default. 19. Local + PENDING. 20. Single column.
21. Current stock is never editable here; any price change adds a price-history row with an effective date.

### SCR-INV-04 Product details
1. SCR-INV-04 · 2–3. default · 4. Product details
5. Stock, movements and price history for one product. 6. FR-INV-02, FR-INV-05, FR-INV-06
7. Product list; inventory dashboard rows.
8. Header (stock, status, prices) · tabs Movements / Price history / Adjustments.
9. StatCard, tabbed lists, AppButton (Adjust stock, Edit).
10. Adjust stock, edit, deactivate/reactivate.
11. None. 12. n/a. 13. default.
14. Inventory Transactions, price history, adjustments.
15. `GET /products/{id}`, `/products/{id}/movements`, `/products/{id}/price-history`.
16–18. default. 19. Local. 20. Detail pane.
21. Current stock = sum of movements; every movement links to its transaction or adjustment.

### SCR-INV-05 Stock adjustment
1. SCR-INV-05 · 2–3. default · 4. Stock adjustment
5. Set actual counted stock. 6. FR-INV-05; RA-07, GAP-07, AMB-22
7. Product details; inventory dashboard row action.
8. Current stock display · new actual stock · computed difference · reason · note · save.
9. Quantity field, reason chips + "Other" text, AppTextField, AppButton, ConfirmDialog.
10. Save adjustment.
11. Actual stock; reason (damaged, expired, lost, count correction, other); note.
12. Quantity valid (ERR-INV-013); reason required (ERR-INV-014); result ≥ 0 (ERR-INV-015).
13. default (audited). 14. Product stock. 15. `POST /products/{id}/adjustments`.
16–18. default. 19. Local + PENDING. 20. Single column.
21. Stock becomes the entered value; history shows reason, difference, user, time.

### SCR-SUP-01 Supplier list
1. SCR-SUP-01 · 2–3. default · 4. Supplier list
5. Find suppliers and see payables. 6. FR-SUP-01, FR-SUP-03
7. More → Suppliers.
8. Search · total payable header · list · FAB.
9. SearchBar, StatCard, rows (name, contact, outstanding).
10. Search, open ledger, add.
11. Search. 12. n/a. 13. default. 14. Suppliers + outstanding.
15. `GET /suppliers?q=&active=`.
16–18. default; ERR-SUP-007. 19. Local. 20. Two-pane.
21. Outstanding per supplier equals the supplier ledger.

### SCR-SUP-02 Add / edit supplier
1. SCR-SUP-02 · 2–3. default · 4. Add / edit supplier
5. Create or update a supplier. 6. FR-SUP-01; RA-10
7. Supplier list "+"; ledger "Edit"; SCR-AI-04 unknown supplier.
8. Form + save.
9. AppTextField ×5.
10. Save, cancel, deactivate/reactivate.
11. Supplier name; contact person; mobile; email; address.
12. Name required/valid (ERR-SUP-001/002); mobile (ERR-SUP-003); email (ERR-SUP-004); address ≤ 255 (ERR-SUP-005, AMB-07); duplicate (ERR-SUP-006).
13. default. 14. Supplier. 15. `POST /suppliers`, `PATCH /suppliers/{id}`.
16–18. default. 19. Local + PENDING. 20. Single column.
21. Valid supplier is listed; duplicates rejected.

### SCR-SUP-03 Supplier ledger (khata)
1. SCR-SUP-03 · 2–3. default · 4. Supplier ledger
5. Purchases, payments and outstanding per supplier. 6. FR-SUP-02, FR-SUP-03, FR-SUP-04, FR-PAY-04; RA-10, GAP-06
7. Supplier list row.
8. Header (contact) · summary (total transaction, total paid, outstanding, last transaction) · ledger rows · Pay button.
9. StatCard ×4, LedgerRow list, AppButton.
10. Pay supplier → SCR-PAY-01; open row; edit supplier.
11. Date filter. 12. ERR-REPORT-003. 13. Read only.
14. Supplier ledger. 15. `GET /suppliers/{id}/ledger`.
16–18. default. 19. Local + pending. 20. Table ≥ 600 dp.
21. Mirrors the customer ledger rules; a payment reduces outstanding by the paid amount.

### SCR-PAY-01 Record payment
1. SCR-PAY-01 · 2–3. default · 4. Record payment
5. Record a customer receipt or a supplier payment. 6. FR-PAY-01, FR-PAY-03, FR-PAY-06, NFR-03.1; AMB-01
7. Customer details/ledger; supplier ledger; transaction type "Payment received".
8. Direction toggle (Receive from customer / Pay supplier) · party picker · current due · amount · method · date · reference · note · save.
9. Segmented control, EntityPicker, MoneyText, AmountField, method chips, DateField, AppTextField.
10. Save; after success show confirmation with new due (FR-PAY-06).
11. Party; amount; method (CASH, BANK, MOBILE_BANKING, OTHER); date; reference no. (optional); note.
12. Party (ERR-PAY-001/002); amount required, valid, > 0 (ERR-PAY-003/004/005); ≤ due (ERR-PAY-006/007); date (ERR-PAY-008); method (ERR-PAY-009); duplicate (ERR-PAY-013).
13. default. 14. Current due/outstanding.
15. `POST /payments` with client UUID.
16. Spinner. 17. n/a. 18. ERR-PAY-012.
19. Local + PENDING; the due shown includes pending entries. 20. Single column.
21. 4,000 due − 2,000 payment shows 2,000 remaining; exactly one payment is created on retry.

### SCR-PAY-02 Payment history
1. SCR-PAY-02 · 2–3. default · 4. Payment history
5. All customer and supplier payments. 6. FR-PAY-05
7. More → Payments.
8. Filter chips (customer/supplier, party, date) · list.
9. Filter sheet, rows (party, direction, amount, method, date, SyncBadge).
10. Filter, open related ledger.
11. Filters. 12. Date range (ERR-REPORT-001..003). 13. Read only.
14. Payments. 15. `GET /payments?type=&party_id=&from=&to=`.
16–18. default. 19. Local. 20. default.
21. Every recorded payment appears once with its direction.

### SCR-PAY-03 Due adjustment
1. SCR-PAY-03 · 2–3. default · 4. Due adjustment
5. Increase or decrease a customer due with a reason. 6. FR-PAY-07; RA-12, AMB-11, GAP-09
7. Customer ledger "Adjust due".
8. Current due · increase/decrease toggle · amount · reason · resulting due · confirm (password re-entry).
9. Segmented control, AmountField, AppTextField, MoneyText, ConfirmDialog with password field.
10. Save adjustment.
11. Direction; amount; reason; password (authorization).
12. Amount valid > 0 (ERR-PAY-010); reason required (ERR-PAY-011); decrease ≤ current due; password correct.
13. Restricted (re-authentication; audited).
14. Customer ledger. 15. `POST /customers/{id}/due-adjustments`.
16–18. default. 19. Queue offline; re-authentication checks the cached credential hash only if the backend allows it (otherwise online-only; decided in P06). 20. Single column.
21. Adjustment appears in the ledger with its reason; history lists all adjustments; the audit entry exists.

### SCR-SYNC-01 Sync status
1. SCR-SYNC-01 · 2–3. default · 4. Sync status
5. Show the offline queue; retry or cancel failed items. 6. FR-SYNC-03, FR-SYNC-04, FR-SYNC-05, NFR-03.4, NFR-11.3, NFR-11.4, NFR-16.4
7. SyncBadge / OfflineBanner tap; More → Sync status.
8. Connection state · counts (Pending / Syncing / Synced / Failed) · list grouped by status · "Sync now".
9. StatCard ×4, list rows (type, created_offline_at, retry_count, error), AppButton.
10. Sync now, retry item, cancel item (ConfirmDialog), view conflict detail.
11. None. 12. Cancel needs confirmation (NFR-18.2).
13. default. 14. Offline record fields (5.9), Sync Conflict (6.5).
15. `POST /sync/batch` (idempotent by client UUID).
16. Per-row spinner. 17. "Everything is synced". 18. ERR-SYNC-001..010 per row.
19. Core purpose; works offline (shows queued state). 20. default.
21. Failed items show the reason and can be retried or cancelled; synced items never duplicate; order is chronological.

---

## Merchant Panel: owner-level section

### SCR-SHOP-01 Shop setup
1. SCR-SHOP-01 · 2. Merchant (shop owner capacity) · 3. Merchant Panel (owner-level) · 4. Shop setup
5. Create the shop profile on first login. 6. FR-SHOP-01; GAP-17
7. Route guard: authenticated user with no shop.
8. Stepper: Basic info → Contact → Hours & logo.
9. AppTextField, business type picker, time pickers, image picker, AmountField (opening cash, optional).
10. Next, back, finish.
11. Shop name; owner name (pre-filled from user); mobile (pre-filled); email; address; business type; logo; opening time; closing time; description; opening cash.
12. ERR-SHOP-001..015 (limits per AMB-07): name 1–100; owner name; mobile; email; address required ≤ 255; business type required; logo JPG/JPEG/PNG/WEBP ≤ 5 MB; times HH:MM; closing > opening; description ≤ 500.
13. Authenticated; only when no shop exists.
14. User profile. 15. `POST /shops`, `POST /shops/{id}/logo`.
16. Finish spinner. 17. n/a. 18. Inline.
19. Needs server (first-run shop identity). 20. Single column, max 600 dp.
21. Valid input creates exactly one shop owned by the user (currency BDT) and opens the Shell.

### SCR-SHOP-02 Shop profile
1. SCR-SHOP-02 · 2. Merchant (shop owner capacity) · 3. Owner-level · 4. Shop profile
5. View and update shop information. 6. FR-SHOP-02
7. More → Shop profile.
8. Header (logo, name, type) · details · Edit (same form as SCR-SHOP-01 in one page).
9. Detail list, AppButton, form widgets as SCR-SHOP-01.
10. Edit, save, change logo.
11–12. As SCR-SHOP-01.
13. Own shop only. 14. Shop. 15. `GET/PATCH /shops/{id}`.
16–18. default. 19. View offline; edits queued. 20. default.
21. Saved changes persist; `updated_at` changes; the change is audited.

### SCR-FIN-02 Profit & loss
1. SCR-FIN-02 · 2–3. default (owner-level) · 4. Profit & loss
5. Revenue, COGS, expenses, gross and net profit. 6. FR-FIN-03; AMB-13
7. More → Finance → P&L.
8. Period selector · statement (Revenue, COGS, Gross profit, Expenses, Net profit) · bar comparison to previous period.
9. Period chips + DateField range, statement rows, MoneyText, simple bar chart.
10. Change period.
11. Period / date range. 12. ERR-REPORT-001..003.
13. Read only. 14. Sales, purchases (price history), expenses.
15. `GET /finance/profit-loss?from=&to=`.
16. default. 17. "No data for this period" (ERR-REPORT-005). 18. ERR-FIN-002, ERR-FIN-003.
19. Local computation, marked as provisional while records are pending. 20. default.
21. Gross = revenue − COGS; net = gross − expenses; figures match the reports.

### SCR-REP-01 Reports hub & analytics
1. SCR-REP-01 · 2–3. default (owner-level) · 4. Reports
5. Entry to all reports plus analytics summary. 6. FR-REPORT-01..06; RA-14
7. More → Reports.
8. Period selector · analytics summary cards (sales, expenses, inventory, customer dues, supplier payments) · report tiles.
9. StatCard ×5, tiles: Sales, Expenses & purchases, Inventory, Customer dues, Supplier outstanding.
10. Change period, open a report.
11. Period. 12. ERR-REPORT-001..004.
13. Read only. 14. Aggregates. 15. `GET /reports/summary?from=&to=`.
16–18. default; ERR-REPORT-006. 19. Local aggregates (provisional). 20. Grid.
21. Each FR-REPORT area reachable; summary totals equal the detailed reports.

### SCR-REP-02 Report viewer
1. SCR-REP-02 · 2–3. default (owner-level) · 4. Report viewer
5. Show one report. 6. FR-REPORT-01..05
7. Report tile on SCR-REP-01.
8. Title · period control (daily/weekly/monthly/custom for sales) · totals · table/list.
9. Segmented period control, DateField range, table, MoneyText.
10. Change period/filter. (Export not built, GAP-12.)
11. Period; filters per report. 12. ERR-REPORT-001..004.
13. Read only. 14. Report rows. 15. `GET /reports/{type}?from=&to=&group=`.
16–18. default; ERR-REPORT-005/006. 19. Local (provisional). 20. Table scrolls horizontally on phone.
21. Daily, weekly, monthly and custom sales work; the other four reports show their FR content.

### SCR-NOTIF-01 Notification center
1. SCR-NOTIF-01 · 2–3. default · 4. Notifications
5. Show alerts and reminders. 6. FR-NOTIF-01..04; GAP-15
7. Dashboard bell.
8. Filter chips (All, Stock, Dues, Supplier, Business) · list (unread bold).
9. Chips, rows (icon, title, message, time), "Mark all read".
10. Open target (product, customer, supplier, insight), mark read.
11. None. 12. n/a. 13. Read only (mark read).
14. Notification 6.6. 15. `GET /notifications`, `POST /notifications/{id}/read`.
16. default. 17. "No notifications". 18. ERR-NOTIF-001..004.
19. Local low-stock notifications are generated on device; others arrive on sync. 20. default.
21. Low stock, customer due, supplier payment and business alert types appear and open their target; `read_at` set on read.

### SCR-SET-01 Settings
1. SCR-SET-01 · 2–3. default · 4. Settings
5. Language, AI consent, account, logout. 6. FR-AUTH-04, NFR-07.3, NFR-05.4; GAP-14, AMB-18, AMB-04
7. More → Settings.
8. Sections: Language · Privacy (external AI consent) · Account (name, mobile, change password) · Logout.
9. Radio list, Switch, list tiles, ConfirmDialog.
10. Change language; toggle consent; log out.
11. Language; consent. 12. Logout with pending sync items → warning dialog.
13. default. 14. Local preferences, session.
15. `POST /auth/logout`, `PATCH /users/me`.
16–18. default. 19. Language works offline; logout offline clears the session locally and keeps the queue. 20. default.
21. Language switches the whole UI immediately; logout ends the session and keeps unsynced data.

### SCR-DATA-01 Data & backup
1. SCR-DATA-01 · 2–3. default (owner-level) · 4. Data & backup
5. Show backup status. 6. FR-SEC-02; AMB-16
7. More → Data & backup.
8. Last backup time and status · local storage usage · pending sync count link.
9. StatCard, list tiles.
10. View status; open sync status.
11. None. 12. n/a. 13. Read only.
14. Backup status. 15. `GET /backups/status`.
16–17. default. 18. ERR-SEC-007. 19. Shows the last known status. 20. default.
21. Shows the last successful backup time; a failure shows ERR-SEC-007.

---

## AI interface (inside Merchant Panel)

### SCR-AI-01 Voice transaction capture
1. SCR-AI-01 · 2. Merchant · 3. Merchant Panel (AI interface) · 4. Voice transaction
5. Record Bangla speech for a transaction. 6. FR-TRANS-01, FR-TRANS-06, FR-SYNC-05, NFR-07.1, NFR-15.2, NFR-01.4
7. Shell centre FAB.
8. Large mic button · live level meter · example phrase hint · timer · stop/cancel.
9. Mic button (hold or tap), waveform, hint text, AppButton.
10. Start, stop, cancel, retry.
11. Audio (bn-BD).
12. No audio → ERR-VOICE-001; poor audio → ERR-VOICE-002 + "আবার বলুন" (Say again); model unavailable → NFR-15.2 message with "Enter manually".
13. default; needs microphone permission.
14. none. 15. AI: transcription + parse via backend `POST /voice/transactions` (P05); offline path per AMB-15.
16. "Processing…" with progress after stop. 17. n/a.
18. ERR-VOICE-001..004.
19. Offline: store audio/JSON locally as VOICE_TRANSACTION, PENDING (FR-SYNC-05); show "Will finish when online" unless an on-device model exists. 20. Centred.
21. Clear speech reaches SCR-AI-02 within 10 s; unclear speech asks for a retry; raw audio is not kept after processing unless needed (§1.7.5).

### SCR-AI-02 Voice review
1. SCR-AI-02 · 2. Merchant · 3. AI interface · 4. Voice review
5. Show the transcript and the extracted draft; let the merchant fix it. 6. FR-TRANS-01, FR-TRANS-06, NFR-08.1..3, NFR-09.1, NFR-09.4, NFR-15.3, NFR-15.4; RA-05
7. After SCR-AI-01.
8. Transcript card · extracted fields with confidence chips · warnings · clarification prompt · actions.
9. Transcript text, editable field rows (customer, product, quantity, unit, type, unit price, total, paid, due, method), confidence chip, warning banner, AppButton (Continue, Say again, Enter manually).
10. Edit any field, answer clarification (speak or type the missing field), say again, continue → SCR-TRANS-03, switch to manual (pre-filled).
11. Editable extracted fields.
12. Missing required field → clarification prompt naming the field (ERR-VOICE-005); low confidence → Continue disabled until reviewed (ERR-VOICE-006); unknown product/customer → warning with "Add new" / pick (ERR-VOICE-007/008); invalid values → ERR-VOICE-009; same rules as SCR-TRANS-02.
13. default. 14. AI Processing record, extracted JSON 5.4, products/customers for matching.
15. Response of `POST /voice/transactions`; `POST /voice/{id}/clarify` (P05).
16. n/a. 17. n/a. 18. ERR-VOICE-004..009.
19. Pending offline drafts reopen here after sync parses them. 20. Single column.
21. No draft is saved without SCR-TRANS-03 confirmation; each FR-TRANS-06 condition shows its behaviour; edits are kept in `edited_data`.

### SCR-AI-03 Invoice capture
1. SCR-AI-03 · 2. Merchant · 3. AI interface · 4. Invoice capture
5. Capture or upload a supplier invoice. 6. FR-OCR-01, NFR-14.2
7. More → Scan invoice; Purchase tile secondary action.
8. Camera preview with frame guide · capture · gallery · flash.
9. Camera view, AppButton, image preview with retake/use.
10. Capture, pick from gallery, retake, use photo.
11. Image.
12. No file (ERR-OCR-001); type JPG/JPEG/PNG/WEBP (ERR-OCR-002, AMB-21); ≤ 10 MB (ERR-OCR-003).
13. default; camera permission. 14. none. 15. `POST /invoices/ocr` (P05).
16. "Reading invoice…" up to 15 s. 17. n/a. 18. ERR-OCR-004/005; model unavailable (NFR-15.2).
19. Offline: image kept locally, processed when online (unless on-device OCR). 20. Full-screen camera.
21. Camera and gallery both reach SCR-AI-04; invalid files are rejected with the right message.

### SCR-AI-04 Invoice verification
1. SCR-AI-04 · 2. Merchant · 3. AI interface · 4. Invoice verification
5. Verify OCR output, then record the purchase. 6. FR-OCR-02, FR-OCR-03, NFR-08.4, NFR-09.2, NFR-09.4, NFR-06.5; RA-09
7. After SCR-AI-03.
8. Image thumbnail · supplier (matched or new) · invoice no./date · item table (product match, qty, purchase price, **selling price**, line total) · totals · paid now · Confirm / Reject.
9. EntityPicker (supplier, product), editable item rows, confidence chips, AmountField, AppButton ×2.
10. Edit/match each line, add new product inline (SCR-INV-03), add supplier (SCR-SUP-02), set selling price, confirm, reject.
11. Supplier; invoice number; invoice date; items; paid amount; method.
12. Supplier required (5.8); date valid (ERR-OCR-007); invoice number format (ERR-OCR-006); ≥ 1 item; product matched or created (ERR-OCR-008); qty valid (ERR-OCR-009); unit price valid (ERR-OCR-010); selling price > 0 for new products; missing fields flagged (ERR-OCR-011).
13. default. 14. OCR record, products, suppliers.
15. `POST /invoices/{id}/confirm` → creates purchase transaction (source OCR).
16. Confirm spinner. 17. n/a. 18. ERR-OCR-011/012.
19. Confirm offline creates a local PENDING purchase. 20. Item table scrolls on phone; two-pane with image on tablet.
21. Confirm creates one purchase, increases stock per line, updates supplier due, writes price history for changed prices; Reject saves nothing (ERR-OCR-012).

### SCR-AI-05 Business insights
1. SCR-AI-05 · 2. Merchant · 3. AI interface · 4. Insights
5. List AI insights, alerts and recommendations in Bangla. 6. FR-AI-01, FR-AI-02, FR-AI-03, FR-INV-04, NFR-07.3, NFR-19.4
7. Dashboard insight card; More → Insights.
8. Disclaimer line · filter chips (Sales trend, Stock, Dues, Cash flow) · insight cards.
9. Insight card (icon, message, generated time, "Why?"), EstimateLabel where predictive.
10. Open explanation, open related entity.
11. None. 12. n/a. 13. Read only.
14. AI Insight 6.9. 15. `GET /insights`.
16. default. 17. ERR-AI-002 (not enough data). 18. ERR-AI-001/003.
19. Shows last cached insights with their time. 20. default.
21. Insights display in the selected language; each card links to its explanation.

### SCR-AI-06 Insight explanation
1. SCR-AI-06 · 2. Merchant · 3. AI interface · 4. Insight explanation
5. Show why a recommendation was made. 6. FR-AI-04, NFR-19.4
7. "Why?" on SCR-AI-05.
8. Message · supporting numbers (from `data_reference`) · small chart · disclaimer · related action.
9. MoneyText, mini chart, AppButton (e.g. "View product").
10. Navigate to the related screen.
11. None. 12. n/a. 13. Read only.
14. Insight + referenced data. 15. `GET /insights/{id}`.
16. default. 17. n/a. 18. ERR-AI-004. 19. Cached. 20. default.
21. Every recommendation shows the data behind it and the "review before acting" disclaimer.

### SCR-FIN-01 Cash-flow estimate
1. SCR-FIN-01 · 2. Merchant · 3. AI interface (owner-level finance) · 4. Cash-flow estimate
5. Show estimated cash needs versus available cash. 6. FR-FIN-02, NFR-19.1, NFR-19.2, NFR-19.3; AS-15
7. More → Finance; dashboard warning card.
8. "Estimate" header with period · cards (expected collections, upcoming supplier payments, expected requirement, available cash, estimated shortfall) · explanation · confidence.
9. EstimateLabel, StatCard ×5, explanation text, confidence indicator.
10. Change forecast period (e.g. 3 / 7 days).
11. Period. 12. n/a. 13. Read only.
14. Cash Flow Prediction 4.8. 15. `GET /finance/cash-flow-forecast?days=`.
16. default. 17. ERR-FIN-004 (insufficient data). 18. ERR-FIN-005.
19. Last cached estimate with its time. 20. default.
21. Every figure is labelled as an estimate ("আনুমানিক"); wording never states certainty; the example "Estimated supplier payment requirement within the next 3 days: ৳10,000" renders correctly.
