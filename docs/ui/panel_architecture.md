# Role-wise Panel Architecture & Screen Inventory

> **Sources:** [`../requirements/role_analysis_and_access_control.md`](../requirements/role_analysis_and_access_control.md), [`../requirements/srs_requirements_analysis.md`](../requirements/srs_requirements_analysis.md), [`../requirements/srs_amendment_roles.md`](../requirements/srs_amendment_roles.md).
> **Detailed per-screen field specs:** [`screen_specifications.md`](./screen_specifications.md).
> **Codebase Snapshot:** Verified against `frontend/flutter_app/lib/` and `backend/app/api/` as of `2026-12-03`.

---

## 1. Portal Summary & Verified Routing

| Portal | Account Role | Shell / Entry | Core Responsibility | Status (2026-12-03) |
|---|---|---|---|---|
| **Public Auth & Onboarding** | Unauthenticated (`—`) | `LoginScreen`, `RegistrationScreen`, `AcceptInviteScreen`, `ForgotPasswordScreen`, `PasswordResetScreen`, `PhoneVerificationScreen` | Account login, Merchant registration, Worker invitation acceptance, password reset, OTP verification | **Implemented** (Merchant phone verification step currently bypassed) |
| **Shop Owner Portal** | `owner` (`AppRole.shopOwner`) | `ShopSetupScreen` → `HomeShell(role: shopOwner)` | Shop profile/settings, worker management, owner dashboard/P&L/forecast, reports, AI insights, data/backup, plus full daily operations & cancel/correct/due adjustment | **Implemented** (missing logo upload, transaction correction UI, multi-line items) |
| **Shop Worker Portal** | `worker` (`AppRole.worker`) | `waitingForOwner` gate → `HomeShell(role: worker)` | Permission-filtered daily operations (`WorkerHomeScreen`, transactions, khata, inventory, suppliers, payments, authorized voice/OCR/reports/notifications, sync) | **Prototype Implemented** (coarse permissions; pull sync & read-RBAC gaps) |
| **Admin Portal** | `admin` (`AppRole.admin`) | `AdminShell` | Platform overview, user/owner/worker status management, shop status management, admin audit logs. Zero routine access to private shop financial data. | **Core Implemented** (missing Admin Settings/locale toggle, Platform Config, System Monitoring) |
| **Customer Portal (Conditional)** | `customer` (`AppRole.customer`) | `PhoneVerificationScreen` → `CustomerShell` | **Conflict:** Not in SRS Draft-1 (`GAP-01`, §2.E). Built in Phase 3 as prototype (`CustomerHome`, `Purchases`, `PurchaseDetail`, `Ledger`, `Profile`; online payment disabled). | **Prototype Implemented — Pending Ratification (`Q-08`)** |

---

## 2. Navigation Architecture & Route Guards

```text
App start (AppRouter.gate)
 ├─ no session ──► SCR-AUTH-01 Login
 │                   ├─► SCR-AUTH-02 Registration (role=owner; customer toggle conditional)
 │                   ├─► SCR-AUTH-05 Accept Invite (worker mobile + 8-digit code + password)
 │                   └─► SCR-AUTH-03 Forgot Password ─► SCR-AUTH-04 Reset Password
 └─ session (verified server-side UserOut.role)
     ├─ role == admin ──► AdminShell (Overview | Users | Shops | Audit Log)
     ├─ role == customer (conditional) ──► PhoneVerification (if unverified) ─► CustomerShell
     ├─ role in (owner, worker) ─► GET /shop
     │    ├─ load error ──► Retry StateView (ERR-SYNC-002)
     │    ├─ shop == null && worker ──► Waiting-for-Owner StateView (ERR-SHOP-404)
     │    ├─ shop == null && owner  ──► SCR-SHOP-01 Shop Setup ─► HomeShell
     │    └─ shop != null ──► HomeShell(role, shop.permissions)
     │         ├─ Owner tabs:  Home (Dashboard) | Transactions | Voice | Khata | More
     │         └─ Worker tabs: Home (WorkerHome) | Transactions | Khata | Inventory | More
```

**Security Rule:** Route guards and `RoleNavigation` menus are client-side UX only. Every sensitive read, write, and sync operation must be verified by the backend against the authenticated session's role and shop permissions.

---

## 3. Portal-Wise Screen Inventory

### 3.1 Public Registration and Authentication

| ID | Screen Name (`File`) | Purpose | Intended Role | Main Components | Available Actions | Required Permissions | Related API Requirements | SRS / Amendment IDs | Current Status |
|---|---|---|---|---|---|---|---|---|---|
| `SCR-AUTH-01` | **Login** (`login_screen.dart`) | Authenticate existing Owner, Worker, Admin, (Customer) | Public (`—`) | Logo, `AppTextField` ×2, `FormError`, `AppButton`, links | Submit login, go to Register, go to Forgot Password, go to Accept Invite | Public | `POST /auth/login` | FR-AUTH-02, NFR-04.1/04.2 | **Implemented** (API + Mock) |
| `SCR-AUTH-02` | **Registration** (`registration_screen.dart`) | Public Merchant account creation (also has Customer toggle) | Public (`—`) → Merchant (`owner`) | Account-type `SegmentedButton`, `AppTextField` ×5, `FormError`, `AppButton` | Register as Shop Owner (or Customer if enabled), return to Login | Public | `POST /auth/register` | FR-AUTH-01, AR-REG-01, NFR-04.3 | **Implemented** (Customer toggle pending `Q-08`) |
| `SCR-AUTH-03` | **Forgot Password** (`forgot_password_screen.dart`) | Initiate password recovery | Public (`—`) | `AppTextField` (mobile/email), `AppButton`, `FormError` | Request 6-digit recovery code | Public | `POST /auth/password-reset/request` | FR-AUTH-03, AMB-03 | **Implemented** (503 in prod until `Q-05` SMS/email) |
| `SCR-AUTH-04` | **Password Reset** (`password_reset_screen.dart`) | Confirm code and set new password | Public (`—`) | `AppTextField` ×3 (code, password, confirm), `AppButton`, resend link | Submit reset, resend code | Public | `POST /auth/password-reset/confirm` | FR-AUTH-03 | **Implemented** (Mock code `123456`) |
| `SCR-AUTH-05` | **Accept Invite** (`accept_invite_screen.dart`) | Shop Worker completes invited account setup with own password | Invited Worker | `AppTextField` ×4 (mobile, 8-digit code, password, confirm), `AppButton` | Activate worker membership & sign in | Public (valid one-time invite) | `POST /auth/invitations/accept` | AR-WORK-02 | **Implemented** (Server mode only) |
| `SCR-AUTH-06` | **Account / Phone Verification** (`phone_verification_screen.dart`) | Verify mobile number via 6-digit OTP | Newly registered Merchant (`owner`) / Customer | Code input, resend button, verify button, logout action | Request OTP, confirm OTP, logout | Authenticated | `POST /auth/phone-verification/request`, `POST /auth/phone-verification/confirm` | AR-REG-01, AR-CUST-01 | **Implemented for Customer only**; gap for Merchant (`Q-09`) |

### 3.2 Shop Owner Workspace

*(Shop Owner retains access to all Shop Worker operational screens below with full permissions, plus the Owner-exclusive workspace screens listed here.)*

| ID | Screen Name (`File`) | Purpose | Intended Role | Main Components | Available Actions | Required Permissions | Related API Requirements | SRS / Amendment IDs | Current Status |
|---|---|---|---|---|---|---|---|---|---|
| `SCR-SHOP-01` | **Shop Setup** (`shop_setup_screen.dart`) | Create owner's first shop profile after registration | Shop Owner | `ShopForm` (name, owner, mobile, email, address, type, hours, opening cash, description) | Submit shop creation → enter Owner Shell | `owner` + `shop.settings.manage` | `POST /shop` | FR-SHOP-01, AR-REG-01 | **Implemented** (single page; logo upload deferred) |
| `SCR-SHOP-02` | **Shop Profile** (`shop_profile_screen.dart`) | View and update shop profile & opening cash | Shop Owner | `ShopForm` (edit mode) | Edit & save shop details | `shop.settings.manage` | `GET /shop`, `PUT /shop` | FR-SHOP-02 | **Implemented** (logo upload deferred) |
| `SCR-SHOP-03` | **Shop Members / Workers** (`shop_members_screen.dart`) | Invite workers, assign permissions, toggle active status, remove workers | Shop Owner | Invite form (`AppTextField` ×2, permission `FilterChip`s), worker list (`_MemberCard`), invite-code dialog, permission sheet | Invite worker, view 8-digit code once, edit permissions, renew code, activate/deactivate, remove | `worker.manage` (Owner-only) | `GET/POST /shop/members`, `PATCH/DELETE /shop/members/{id}`, `POST .../invite` | AR-WORK-01..04, AR-PERM-01 | **Implemented** (uses 10 coarse permissions; needs granular migration) |
| `SCR-DASH-01` | **Owner Dashboard** (`dashboard_screen.dart`) | Real-time shop financial KPIs, quick actions, low-stock & insight cards | Shop Owner | Today's sales card, quick `ActionTile` grid, 6 `StatCard`s, low-stock list, insight shortcut, notification bell | Launch Sale/Purchase/Expense/Khata/Inventory, open Notifications/Insights, pull-to-refresh | `finance.view` (Owner) | `GET /finance/dashboard` *(currently reads local SQLite)* | FR-FIN-01, FR-INV-03, NFR-06.2, NFR-01.1 | **Implemented** (local SQLite; legacy payment warning) |
| `SCR-FIN-02` | **Profit & Loss** (`profit_loss_screen.dart`) | Calculate revenue, historical COGS, expenses, gross & net profit | Shop Owner | Period selector (day/week/month/custom), `StatCard`s, summary rows | Switch period, pick date range | `finance.view` (Owner) | `GET /finance/profit-loss` *(currently local SQLite)* | FR-FIN-03, AMB-13 | **Implemented** |
| `SCR-REP-01` | **Reports Hub** (`reports_screen.dart`) | Select analytical report & period | Shop Owner (or authorized Worker) | Period selector, report type cards, analytics summary | Open Sales, Expense, Purchase, Inventory, Customer Due, Supplier Payable reports | `report.view` | `GET /reports/{type}` *(currently local SQLite)* | FR-REPORT-01..06 | **Implemented** |
| `SCR-REP-02` | **Report Viewer** (`report_viewer_screen.dart`) | Render detailed rows and bar trends for chosen report | Shop Owner (or authorized Worker) | `BarChart`, total summary card, row list | Inspect report rows (export deferred, GAP-12) | `report.view` | `GET /reports/{type}` | FR-REPORT-01..05 | **Implemented** (no export) |
| `SCR-DATA-01` | **Data & Backup** (`data_backup_screen.dart`) | Show local DB usage & server backup readiness | Shop Owner | Storage size card, sync link, server backup status card | Open Sync Status, view backup info | `shop.settings.manage` (Owner) | *Missing:* `GET /backup/status` | FR-SEC-02, AMB-16 | **Implemented** (server backup status shown unavailable) |
| `SCR-PAY-03` | **Due Adjustment** (`due_adjustment_screen.dart`) | Authorized manual due increase/decrease with password re-entry | Shop Owner | Current due card, amount field, direction, reason field, password confirm | Re-authenticate and post due adjustment | `due.adjust` (Owner-only) | `POST /payments/due-adjustments` | FR-PAY-07, AMB-11 | **Implemented** (password re-auth + audit) |

### 3.3 Shop Worker Workspace

*(Primary daily operations interface. Screens are shared via `HomeShell`, with navigation tabs, action tiles, and mutation buttons dynamically filtered by assigned permissions; backend enforces the same permissions.)*

| ID | Screen Name (`File`) | Purpose | Intended Role | Main Components | Available Actions | Required Permissions | Related API Requirements | SRS / Amendment IDs | Current Status |
|---|---|---|---|---|---|---|---|---|---|
| `SCR-WORK-01` | **Worker Home** (`worker_home_screen.dart`) | Permission-gated operational launcher & recent activity | Shop Worker | Quick `ActionTile`s (Sale, Purchase, Expense, Khata, Products, Voice, Scan Invoice), low-stock & sync count cards, optional Today's Sales card, recent 5 transactions | Start permitted workflows, pull-to-refresh/sync, open transaction details | `worker` (individual tiles require `transaction.create`, `purchase.manage`, `voice.use`, `ocr.use`, `report.view`) | `GET /shop`, `POST /sync/operations` + *Missing:* `GET /sync/pull` | AR-WORK-06 | **Implemented** (Khata/Products tiles always shown; needs `customer.view`/`inventory.view` gating) |
| `SCR-TRANS-01` | **Transaction List** (`transaction_list_screen.dart`) | Browse, search, and filter shop transactions | Worker / Owner | `AppSearchField`, type/date/party filter chips, grouped `TransactionListItem`s, `+` FAB | Search, filter, open details, create manual transaction | `transaction.view` (list); `transaction.create`/`purchase.manage` (FAB) | `GET /transactions` *(needs `q`, `product_id` & `transaction.view` guard)* | FR-TRANS-04, FR-SUP-02, RA-03/11 | **Implemented** (backend lacks `transaction.view` check) |
| `SCR-TRANS-02` | **Manual Transaction** (`manual_transaction_screen.dart`) | Enter Sale, Purchase, or Expense manually | Worker / Owner | Kind selector, party picker, single product line (qty, unit price), paid/due preview, payment method, date, note | Select kind & party, validate amounts, proceed to confirmation | `transaction.create` (sale), `purchase.manage` (purchase), `expense.manage` (expense) | `—` (validates locally, submits on `SCR-TRANS-03`) | FR-TRANS-02, FR-SYNC-01, NFR-03.1 | **Partially Implemented** (1 product line only; expense bundled with `purchases`) |
| `SCR-TRANS-03` | **Transaction Confirmation** (`transaction_confirmation_screen.dart`) | Mandatory review before committing manual/voice/OCR transaction | Worker / Owner | Summary card (kind, party, items, total, paid, due, source), Confirm / Edit / Cancel buttons | Confirm (single-submit guarded), Edit, Cancel | Same as `SCR-TRANS-02` | `POST /transactions` (online) / `sync_outbox` (`transaction.create`) | FR-TRANS-03, NFR-06.5, NFR-11.2 | **Implemented** |
| `SCR-TRANS-04` | **Transaction Details** (`transaction_details_screen.dart`) | Inspect transaction breakdown and perform owner/authorized cancel | Worker / Owner | Summary card, line items list, sync status, cancel reason + button (when `ownerActions`) | View details; Cancel transaction (with `ConfirmDialog` & reason). *Missing:* Correct UI. | `transaction.view` (view); `transaction.delete` (cancel); `transaction.edit` (correct) | `GET /transactions/{id}`, `POST /transactions/{id}/cancel`, `POST /transactions/{id}/correct` | FR-TRANS-04, FR-TRANS-05 | **Partially Implemented** (Correct UI missing; cancel is Owner-only) |
| `SCR-CUST-01` | **Customer List (Khata)** (`customer_list_screen.dart`) | Search customers and view due balances | Worker / Owner | `AppSearchField`, due-only filter, total due `StatCard`, customer rows, `+` FAB | Search, sort, filter, open details, add customer | `customer.view` (list); `customer.create` (FAB) | `GET /customers` *(needs `customer.view` guard)* | FR-CUST-02, FR-SYNC-01 | **Implemented** |
| `SCR-CUST-02` | **Add / Edit Customer** (`add_customer_screen.dart`) | Create new customer (with opening due) or edit existing | Worker / Owner | `AppTextField` ×3, `AmountField` (opening due on create), `AppButton` | Validate & save customer | `customer.create` / `customer.edit` | `POST /customers`, `PUT /customers/{id}` | FR-CUST-01, FR-CUST-02 | **Implemented** |
| `SCR-CUST-03` | **Customer Details** (`customer_details_screen.dart`) | View customer due, quick Credit Sale / Got Payment actions, and menu | Worker / Owner | Customer header card, red "Gave on credit" & green "Got payment" buttons, recent ledger, overflow menu | Credit sale, record payment, view full ledger, edit, toggle active, adjust due (Owner) | `customer.view`; action gates on `transaction.create`, `payment.record`, `customer.edit`, `due.adjust` | `GET /customers/{id}`, `PUT /customers/{id}` | FR-CUST-02, FR-CUST-03 | **Implemented** |
| `SCR-CUST-04` | **Customer Ledger** (`customer_ledger_screen.dart`) | Full running debit/credit khata with `balance_after` | Worker / Owner | Summary stats, `LedgerRow` list, date filter | Inspect ledger entries | `customer.view` | `GET /customers/{id}/ledger` | FR-CUST-04, FR-PAY-02/05 | **Implemented** |
| `SCR-INV-01` | **Inventory Dashboard** (`inventory_dashboard_screen.dart`) | Stock overview (low stock, dead stock, out of stock) & product list entry | Worker / Owner | Summary stat cards, status filter chips, product list, `+` FAB | Filter low/dead/normal, open product details, open full list, add product | `inventory.view`; `inventory.manage` (FAB) | `GET /products` *(needs `inventory.view` guard)* | FR-INV-02..04 | **Implemented** |
| `SCR-INV-02` | **Product List** (`product_list_screen.dart`) | Search and manage all shop products | Worker / Owner | `AppSearchField`, active/inactive filter, product tiles, `+` FAB | Search, open product details, add product | `inventory.view`; `inventory.manage` (FAB) | `GET /products` | FR-INV-01, FR-SYNC-01 | **Implemented** |
| `SCR-INV-03` | **Add / Edit Product** (`add_product_screen.dart`) | Create product with opening stock or update prices/min stock | Worker / Owner | Product form fields (name, category, unit, purchase/selling price, min stock, opening stock) | Save product + write price history on price change | `inventory.manage` | `POST /products`, `PUT /products/{id}` | FR-INV-01, FR-INV-06 | **Implemented** |
| `SCR-INV-04` | **Product Details** (`product_details_screen.dart`) | View current derived stock, movements, and price history | Worker / Owner | Stock/price card, Adjust Stock & Edit buttons, movement list, price-history list | Adjust stock, edit product | `inventory.view` *(price history sensitive!)*; `inventory.manage` (buttons) | `GET /products/{id}`, `.../movements`, `.../price-history` | FR-INV-02, FR-INV-05, FR-INV-06 | **Implemented** |
| `SCR-INV-05` | **Stock Adjustment** (`stock_adjustment_screen.dart`) | Record physical stock count / adjustment with mandatory reason | Worker / Owner | Current stock card, actual stock / delta input, reason & note fields | Save reasoned inventory movement | `inventory.manage` | `POST /products/stock-adjustments` | FR-INV-05 | **Implemented** |
| `SCR-SUP-01` | **Supplier List** (`supplier_list_screen.dart`) | Browse suppliers and payable balances | Worker / Owner | `AppSearchField`, supplier rows with outstanding amount, `+` FAB | Search, open ledger, add supplier | `supplier.view`; `supplier.manage` (FAB) | `GET /suppliers` *(needs `supplier.view` guard)* | FR-SUP-01, FR-SUP-03 | **Implemented** |
| `SCR-SUP-02` | **Add / Edit Supplier** (`add_supplier_screen.dart`) | Create or update supplier record | Worker / Owner | Supplier form fields (name, contact, phone, email, address) | Save supplier | `supplier.manage` | `POST /suppliers`, `PUT /suppliers/{id}` | FR-SUP-01 | **Implemented** |
| `SCR-SUP-03` | **Supplier Ledger** (`supplier_ledger_screen.dart`) | View supplier purchases, payments, and outstanding balance | Worker / Owner | Outstanding header card, Record Payment button, purchase/ledger rows | Pay supplier, edit supplier | `supplier.view`; `payment.record` (pay); `supplier.manage` (edit) | `GET /suppliers/{id}/ledger`, `.../purchases`, `.../payments` | FR-SUP-02..04, FR-PAY-04 | **Implemented** |
| `SCR-PAY-01` | **Record Payment** (`record_payment_screen.dart`) | Record customer receipt or supplier payment | Worker / Owner | Party info, due cap display, `AmountField`, payment method chips, reference, note | Validate & save payment (<= due) | `payment.record` | `POST /payments` | FR-PAY-01, FR-PAY-03, FR-PAY-06 | **Implemented** |
| `SCR-PAY-02` | **Payment History** (`payment_history_screen.dart`) | Browse customer and supplier payment history | Worker / Owner | Direction filter, chronological payment list | Filter & inspect payments | `payment.record` or `transaction.view` *(backend GET unchecked!)* | `GET /payments` | FR-PAY-05 | **Implemented** |
| `SCR-NOTIF-01` | **Notification Center** (`notification_list_screen.dart`) | View low-stock, customer due, and supplier balance alerts | Worker / Owner | Notification list, unread indicator, tap-to-open target entity | Refresh alerts, mark read, jump to product/customer/supplier | `notification.view` | `GET /notifications`, `POST /notifications/{id}/read` | FR-NOTIF-01..04 | **Implemented** (in-app only; local SQLite in Flutter) |
| `SCR-SYNC-01` | **Sync Status** (`sync_status_screen.dart`) | Monitor pending/failed offline operations and trigger upload | Worker / Owner | Pending queue list with `SyncBadge`, "Sync now" button | Trigger manual sync, inspect error status | Authenticated staff | `POST /sync/operations`, `GET /sync/status` + *Missing:* `GET /sync/pull` | FR-SYNC-03..04, NFR-03.4, NFR-11.4 | **Partially Implemented** (push-only; no retry/discard conflict UI) |

### 3.4 Admin Workspace (`AdminShell`)

| ID | Screen Name (`File`) | Purpose | Intended Role | Main Components | Available Actions | Required Permissions | Related API Requirements | SRS / Amendment IDs | Current Status |
|---|---|---|---|---|---|---|---|---|---|
| `SCR-ADM-01` | **Admin Overview** (`admin_shell.dart` → `_Overview`) | Platform-wide user/shop KPIs & 6-month shop registration trend | Platform Admin | 9 `StatCard`s, `BarChart` (`shops_by_month`), financial-isolation notice | Pull-to-refresh metrics | `admin` (`CurrentAdmin`) | `GET /admin/summary` | AR-ADM-02, AR-ADM-05 | **Implemented** (missing granular registration monitoring funnel) |
| `SCR-ADM-02` | **Admin User Management** (`admin_shell.dart` → `_Users`) | Search/filter users across roles, view shop link & account activity, suspend/activate | Platform Admin | Search bar, role chips (`owner`, `worker`, `customer`, `admin`), user list, bottom-sheet detail + activity log, reason dialog | Search, filter by role, inspect activity, suspend/reactivate non-admin with reason | `admin` (`CurrentAdmin`) | `GET /admin/users`, `GET /admin/users/{id}/activity`, `POST /admin/users/{id}/status` | AR-ADM-03, AR-ADM-05 | **Implemented** (missing worker invite status display) |
| `SCR-ADM-03` | **Admin Shop Management** (`admin_shell.dart` → `_Shops`) | Search shops, inspect metadata/worker count, suspend/reactivate shop | Platform Admin | Search bar, expandable shop cards (no financial data), reason dialog | Search, expand profile metadata, suspend/reactivate shop with reason | `admin` (`CurrentAdmin`) | `GET /admin/shops`, `POST /admin/shops/{id}/status` | AR-ADM-04, AR-ADM-05 | **Implemented** |
| `SCR-ADM-04` | **Admin Audit Log** (`admin_shell.dart` → `_Audit`) | Immutable log of administrative actions | Platform Admin | Chronological audit list (`action`, `timestamp`, `actorName`, `reason`) | Refresh & inspect audit trail | `admin` (`CurrentAdmin`) | `GET /admin/audit` | AR-ADM-06, NFR-17 | **Implemented** |
| `SCR-ADM-05` | **Admin Settings & Platform Config** *(Planned)* | Language switch for admin, platform configuration, and system health monitoring | Platform Admin | Locale toggle (`bn`/`en`), system health cards (DB/AI/sync), platform config form | Switch language, inspect system health, edit platform config | `admin` (`CurrentAdmin`) | *Missing:* `GET/PATCH /admin/config`, `GET /admin/health` | AR-ADM-07, NFR-07.2 | **Not Implemented** (`AdminShell` receives `locale` but ignores it!) |

### 3.5 Shared Components and Common Workflows

| Component / Screen | Location | Purpose & Scope | Required Permissions | Implementation Status |
|---|---|---|---|---|
| `SCR-SET-01` **Settings** (`settings_screen.dart`) | `features/data_management/` | Language switch (`bn`/`en`), AI consent toggle, account summary, logout with pending-sync warning | Authenticated Owner / Worker | **Implemented** (AI consent & locale are in-memory only; not wired to `AdminShell`) |
| `AdaptiveNavigationScaffold` (`adaptive_navigation.dart`) | `core/widgets/` | Responsive navigation: `NavigationBar` (<840dp), `NavigationRail` (840–1199dp), extended sidebar (≥1200dp) | All portals | **Implemented** |
| `AppButton`, `AppTextField`, `SearchField`, `FormBody`, `FormError` | `core/widgets/` | Touch-friendly (≥48dp) form inputs, inline validation errors (NFR-18.3), SRS error-ID translation | Shared | **Implemented** |
| `MoneyText`, `StatCard`, `BarChart`, `EstimateLabel`, `ConfirmDialog`, `StateView` | `core/widgets/` | BDT `৳` formatting (integer paisa), loading/empty/error-with-retry states, irreversible action confirmation (NFR-18.2), estimate badges (NFR-19.1) | Shared | **Implemented** |
| `OfflineBanner` | `core/widgets/` *(planned)* | Persistent banner notifying user when operating offline (NFR-02.2) | Shared | **Not Implemented** (offline errors only shown via `ERR-SYNC-002` snackbar/StateView) |
| `TransactionListItem` | `shared/widgets/` | Chronological transaction row with kind icon, party/walk-in label, amount, sync badge | Owner / Worker | **Implemented** |

### 3.6 AI-Assisted Features Embedded Within Relevant Workflows

*(AI is a system service, never an authenticated role. Every AI financial workflow routes through human review and explicit confirmation before committing.)*

| ID | Screen Name (`File`) | Purpose | Intended Role | Main Components | Available Actions | Required Permissions | Related API Requirements | SRS / Amendment IDs | Current Status |
|---|---|---|---|---|---|---|---|---|---|
| `SCR-AI-01` | **Voice Transaction Capture** (`voice_transaction_screen.dart`) | Record Bangla speech or enter text for AI transaction extraction | Owner / Worker | Mic record button (`record` 16kHz AAC), animated `VoiceActivityIndicator`, text input fallback | Start/stop recording, send text, open manual entry fallback | `voice.use` + (`transaction.create` or `purchase.manage` to save) | `POST /voice/transcriptions`, `POST /voice/parse` | FR-TRANS-01, FR-TRANS-06, NFR-07.1/15.2 | **Implemented** (online API + demo fallback; offline voice queue `FR-SYNC-05` unresolved `Q-06`) |
| `SCR-AI-02` | **Voice Review** (`voice_review_screen.dart`) | Display STT transcript + extracted fields + clarification prompts before confirmation | Owner / Worker | Transcript card, confidence/warning banner, editable draft fields, "Continue to Confirm" & "Manual Entry" buttons | Edit extracted fields, clarify missing fields, proceed to `SCR-TRANS-03` or manual fallback | `voice.use` + (`transaction.create` / `purchase.manage`) | `—` (proceeds to `SCR-TRANS-03` → `POST /transactions`) | FR-TRANS-01/03/06, NFR-08.3, NFR-09.1/09.4 | **Implemented** |
| `SCR-AI-03` | **Invoice Capture** (`invoice_capture_screen.dart`) | Capture/pick supplier invoice photo (JPG/PNG/WEBP ≤ 10 MB) | Owner / Worker | Camera & Gallery buttons (`image_picker`), format/size validation, upload spinner | Pick/capture invoice image → run OCR | `ocr.use` + `purchase.manage` | `POST /invoices` | FR-OCR-01, NFR-14.2 | **Implemented** |
| `SCR-AI-04` | **Invoice Verification** (`invoice_verification_screen.dart`) | Review & edit OCR-extracted supplier, invoice #, and line items (incl. selling price) | Owner / Worker | Supplier picker/name, invoice metadata, editable line-item cards, Confirm & Reject buttons | Edit extracted fields, map products, Confirm purchase, Reject (saves nothing) | `ocr.use` + `purchase.manage` | `POST /invoices/{id}/confirm`, `POST /invoices/{id}/reject` | FR-OCR-02, FR-OCR-03, RA-09, NFR-09.2 | **Partially Implemented** (`AMB-34`: Confirm currently routes through local `SCR-TRANS-03` instead of calling `/invoices/{id}/confirm`) |
| `SCR-AI-05` | **Business Insights** (`insights_screen.dart`) | Display Bangla/English AI business suggestions, trends & alerts | Owner *(or Worker if authorized)* | Priority-tagged insight cards with category & `EstimateLabel` | Tap insight for explanation (`SCR-AI-06`), refresh | `ai.insights.view` *(currently Owner-only)* | `GET /insights?lang=bn\|en` | FR-AI-01..03, FR-INV-04, NFR-07.3 | **Implemented** (rule-based backend + demo fallback) |
| `SCR-AI-06` | **Insight Explanation** (`insight_detail_screen.dart`) | Show supporting numbers, period, and recommendation disclaimer | Owner *(or Worker if authorized)* | Metric summary, explanation text, responsibility disclaimer | Read & acknowledge | `ai.insights.view` *(currently Owner-only)* | `GET /insights` | FR-AI-04, NFR-19.4 | **Implemented** |
| `SCR-FIN-01` | **Cash-Flow Estimate** (`cash_flow_forecast_screen.dart`) | Show 7-day estimated collections, cash sales, supplier payables & shortfall | Owner *(or Worker if `finance.view`)* | `EstimateLabel` banner, forecast cards, methodology explanation | Inspect estimate (clearly non-guaranteed) | `finance.view` *(Owner-only)* | `GET /finance/cash-flow-forecast?days=7` | FR-FIN-02, NFR-19.1..19.3 | **Implemented** |

---

## 4. Appendix: Conditional Customer Portal Prototype (`Phase 3`, Unratified)

> Built in `features/customer_portal/` during Phase 3 (`2026-12-03`). **Pending stakeholder decision (`Q-08`)** because SRS Draft-1 and Part 01 §2.E specify Customer as a shop record without a separate login portal.

- **Screens:** `CustomerShell`, `CustomerHomeScreen` (shop switcher + total due), `CustomerPurchasesScreen` (date filter), `CustomerPurchaseDetailScreen`, `CustomerLedgerScreen` (ledger + payments), `CustomerProfileScreen` (language + logout), `PhoneVerificationScreen`.
- **APIs:** `GET /customer/shops`, `GET /customer/shops/{id}/summary`, `.../transactions`, `.../ledger`, `.../payments` (read-only; online payment disabled "coming soon").
