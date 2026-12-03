# Role Analysis & Role-Based Access Control (RBAC)

> **Sources:**
> - **Original Baseline:** `docs/SRS.pdf` (**SRS Draft-1**).
> - **Updated Target Architecture:** [`srs_amendment_roles.md`](./srs_amendment_roles.md) (User-Requested Additions `AR-*`).
> - **Current Codebase Inspection (2026-12-03):** `backend/app/`, `database/migrations/0001..0004`, `frontend/flutter_app/lib/`.

---

## 1. SRS Draft-1 Baseline vs Updated Target Role Architecture

### 1.1 SRS Draft-1 Baseline Findings (Original `docs/SRS.pdf`)

| Role | Type in SRS Draft-1 | Verdict in SRS Draft-1 | Evidence |
|---|---|---|---|
| **Merchant** | Human, authenticated | **Only human application user** | FR-AUTH-01 ("allow a merchant to create an account"); all §2 FRs name "the merchant"; NFR-04.5 ("prevent a merchant from accessing another merchant's shop") |
| **Shop Owner** | Human | **Same identity as Merchant** | §1.1 "small shop owners"; FR-SHOP-01 "Owner/merchant name"; `owner_user_id` FK → `User`; §1.9 persona |
| **Customer** | Business record | **NOT a login user** | FR-CUST-01 merchant maintains customer records; Customer fields (§3.1) have no credentials or `user_id` |
| **Supplier** | Business record | **NOT a login user** | FR-SUP-01 merchant maintains supplier records; no credentials |
| **AI** | System service | **NOT a human role** | §1.6.1 STT/OCR/LLM extraction; §1.2 human-in-the-loop; `AIProcessingRecord`, `Insight.generated_by` |
| **Shop Worker** | — | **NOT SPECIFIED** | No staff, membership, or permission tables in SRS Draft-1 |
| **Platform Admin** | — | **NOT SPECIFIED** | NFR-17.3 prohibits merchant editing of audit logs, but defines no Admin role or UI |

### 1.2 Final Proposed Target Role Architecture

| Role | Account Identity & Provisioning | Portal | Scope & Responsibilities | Current Codebase Status (2026-12-03) |
|---|---|---|---|---|
| **Merchant / Shop Owner** (`owner`) | **Unified single identity** (`User.role = "owner"`). Registers publicly, verifies account, creates shop, becomes `shops.owner_user_id`. **Never create duplicate Merchant + Shop Owner accounts.** | Merchant Registration → **Shop Owner Portal** | Full control over own shop: profile & settings, worker onboarding & permissions, owner financial overview (dashboard, P&L, cash-flow forecast), reports, AI insights, data/backup, plus all daily operations & transaction cancel/correct/due adjustment. | Implemented (`POST /auth/register`, `ShopSetupScreen`, `HomeShell` with `AppRole.shopOwner`). **Gap:** owner phone verification is not enforced after registration. |
| **Shop Worker** (`worker`) | Created/invited by a Shop Owner (`POST /shop/members`), completes setup with one-time code + own password (`AcceptInviteScreen`), or linked via `shop_members`. Cannot self-register publicly. | **Shop Worker Portal** | Daily operational workspace (`WorkerHomeScreen` + operations tabs). Access to sales, purchases, expenses, customers, inventory, suppliers, payments, due tracking, voice, OCR, notifications, and reports depends strictly on owner-assigned shop permissions. | Implemented as prototype (`AppRole.worker`, `ShopMembersScreen`, `WorkerHomeScreen`). **Gap:** coarse 10-permission model; read (`GET`) endpoints are unrestricted; multi-device pull sync is missing. |
| **Platform Admin** (`admin`) | Provisioned strictly via secure server CLI (`python -m app.cli create-admin`). **No public registration.** | **Admin Portal** (`AdminShell`) | Platform-level governance: platform dashboard, user/owner/worker/shop status management (activate/suspend with audited reason), registration monitoring, platform configuration, system monitoring, administrative audit logs. **Zero routine access to private shop financial records.** | Core implemented (`admin.py`, `AdminShell`, `cli.py`). **Gap:** missing platform config, system monitoring, registration-detail metrics, locale switcher in `AdminShell`, and exceptional break-glass policy. |
| **Customer** (Record / Conditional `customer`) | **SRS Draft-1:** Shop-owned data entity (`customers` table, no login). **Phase 3 Prototype:** Optional `User.role = "customer"` linked by verified mobile. | **None** under SRS Draft-1; `CustomerShell` exists as unratified prototype | **Rule (§2.E):** Do not expose/expand a separate Customer login portal unless formally ratified into the SRS. | `CustomerShell` & `/customer/*` exist from Phase 3. Stakeholder decision required (ratify via SRS amendment or disable public customer registration). |
| **AI** (System Capability) | Non-human system service (`ai_services/`, `backend/app/integrations/ai.py`) | Embedded in Owner & Worker workflows | Bangla STT (`faster-whisper`), text→JSON parsing, invoice OCR (`tesseract`), business insights, cash-flow estimation. Always produces **drafts or labelled estimates**; never writes financial tables without human confirmation. | Implemented locally in backend (`ai.py`); Flutter voice uses `record` + `/voice/*`, OCR uses `image_picker` + `/invoices/*`. |

---

## 2. Role & Capability Matrix (Baseline vs SRS Draft-1)

| Capability | Platform Admin | Shop Owner (`owner`) | Shop Worker (`worker`) | SRS Draft-1 Baseline & Differences |
|---|---|---|---|---|
| **Platform user management** | **Yes** (view, activate/suspend non-admins, inspect account activity) | No | No | **Not in SRS Draft-1** (GAP-02); added in `AR-ADM-03`. |
| **Platform shop management** | **Yes** (view metadata, activate/suspend shops, worker count) | No | No | **Not in SRS Draft-1**; added in `AR-ADM-04`. |
| **Own shop profile & settings** | Administrative metadata & status only | **Yes** (create, edit profile, opening cash, settings) | Limited if authorized (`shop.settings.manage` optional; currently **No**) | SRS FR-SHOP-01..02 allowed Merchant (= Owner); Worker access is new (`AR-WORK-06`). |
| **Worker creation & onboarding** | Platform-level oversight (status, association, audit) | **Yes** (invite, renew code, remove) | No | **Not in SRS Draft-1** (GAP-03); added in `AR-WORK-01..04`. |
| **Worker permission management** | Platform-level oversight only | **Yes** (assign/update granular permissions, activate/deactivate) | No | **Not in SRS Draft-1**; added in `AR-WORK-03`. |
| **Daily sales operations** | **No** (no routine shop operations) | **Yes** | **If authorized** (`transaction.create`, `transaction.view`) | SRS FR-TRANS-01..04 had Owner only; Worker gated per `AR-WORK-06`. |
| **Transaction edit / cancel** | **No** | **Yes** (cancel & correct, audited) | **Restricted / If authorized** (`transaction.edit`, `transaction.delete`; currently Owner-only) | SRS FR-TRANS-05 restricted to Owner; current backend blocks workers (`CurrentShop`). |
| **Customer management** | **No** | **Yes** | **If authorized** (`customer.view`, `customer.create`, `customer.edit`) | SRS FR-CUST-01..04 Owner only; current backend skips `customer.view` check on GETs! |
| **Inventory management** | **No** | **Yes** | **If authorized** (`inventory.view`, `inventory.manage`) | SRS FR-INV-01..06 Owner only; current backend skips `inventory.view` check on GETs! |
| **Purchase & supplier management** | **No** | **Yes** | **If authorized** (`purchase.manage`, `supplier.view/manage`, `ocr.use`) | SRS FR-SUP-01..04, FR-OCR-01..03 Owner only; expenses currently share `purchases` permission. |
| **Payment & due operations** | **No** | **Yes** (record payments + due adjustment) | **If authorized** (`payment.record`; `due.adjust` restricted/Owner-only) | SRS FR-PAY-01..07 Owner only; due adjustment remains Owner-only in current backend. |
| **Financial overview (Dashboard, P&L, Forecast)** | Platform-level aggregate metrics only (no shop finances) | **Yes** (full shop dashboard, P&L, cash balance, forecast) | **Restricted** (`finance.view` / `report.view`; currently Owner-only except `reports`) | SRS FR-FIN-01..03 Owner only; `WorkerHomeScreen` hides cash balance and gates today's sales on `reports`. |
| **AI business insights** | Platform-level monitoring only (`ai_processing_records` health/metrics) | **Yes** (insights, explanations, forecasts) | **If authorized** (`ai.insights.view`, `voice.use`, `ocr.use`) | SRS FR-AI-01..04 Owner only; `voice`/`invoices` are assignable to workers, `insights`/`forecast` currently Owner-only. |
| **Platform configuration & system monitoring** | **Yes** | No | No | **Not in SRS Draft-1**; added in `AR-ADM-07` (not yet implemented). |
| **Admin audit logs** | **Yes** (immutable) | No | No | NFR-17.3 forbade merchant editing; Admin read view added in `AR-ADM-06`. |

---

## 3. Granular Permission Model & Backend Mapping

### 3.1 Target Granular Permissions

All sensitive actions—**including reads (`*.view`) and offline sync operations**—must be enforced on the backend. Frontend checks exist strictly to hide/disable unavailable UI controls and prevent queuing offline operations that the server would reject.

| Target Permission | Scope & Protected Operations | Intended Role Default (Owner / Worker) | Current Backend Mapping (`WORKER_PERMISSIONS`) | Gap / Required Change |
|---|---|---|---|---|
| `transaction.view` | List & view transaction details (`GET /transactions`, `GET /transactions/{id}`) | Owner: Always · Worker: Opt-in | **Unchecked** (`CurrentStaffShop` allows all workers) | **HIGH GAP:** Enforce `transaction.view` on GET endpoints. |
| `transaction.create` | Create manual/voice sales (`POST /transactions` sale, sync `transaction.create` sale) | Owner: Always · Worker: Default | `sales` | Map `sales` → `transaction.create` (sale) + `transaction.view`. |
| `transaction.edit` | Correct existing transaction (`POST /transactions/{id}/correct`) | Owner: Always · Worker: Restricted/Opt-in | Owner-only (`CurrentShop`) | Add Flutter UI + permission check if owner grants to senior worker. |
| `transaction.delete` | Cancel transaction (`POST /transactions/{id}/cancel`, sync `transaction.cancel`) | Owner: Always · Worker: Restricted/Opt-in | Owner-only (`CurrentShop`, `OP_PERMISSION=None`) | Keep restricted default; allow granular permission if approved. |
| `customer.view` | List customers, view details, history, ledger (`GET /customers*`) | Owner: Always · Worker: Default | **Unchecked** (`CurrentStaffShop` allows all workers) | **HIGH GAP:** Enforce `customer.view` on GET endpoints (needed for credit sales lookup). |
| `customer.create` | Create customer (`POST /customers`, sync `customer.upsert` new) | Owner: Always · Worker: Default | `customers` | Split from `customers` write permission. |
| `customer.edit` | Edit customer, deactivate/reactivate (`PUT /customers/{id}`, sync `customer.set_active`) | Owner: Always · Worker: Opt-in | `customers` | Split from `customers` write permission. |
| `inventory.view` | List products, categories, units, movements, price history (`GET /products*`) | Owner: Always · Worker: Default | **Unchecked** (`CurrentStaffShop` allows all workers) | **HIGH GAP:** Note `GET /products/{id}/price-history` exposes purchase cost! |
| `inventory.manage` | Create/edit product, adjust stock (`POST/PUT /products*`, `POST /products/stock-adjustments`, sync `product.upsert`, `stock.adjust`) | Owner: Always · Worker: Opt-in | `inventory` | Direct rename/alias from `inventory`. |
| `purchase.manage` | Create purchase, supplier CRUD/view, confirm OCR purchase (`POST /transactions` purchase, `/suppliers*`, `/invoices/*/confirm`) | Owner: Always · Worker: Opt-in | `purchases` + `suppliers` + `invoices` | **Decouple `expense` from `purchases`** into `expense.manage` (or `transaction.create`). |
| `payment.record` | Record customer/supplier payment (`POST /payments`, sync `payment.create`); view payments (`GET /payments`) | Owner: Always · Worker: Default | `payments` (POST only; GET unchecked) | Enforce on both `GET /payments` and `POST /payments`. |
| `due.adjust` *(supplementary)* | Manual customer/supplier due adjustment (`POST /payments/due-adjustments`, sync `due.adjust`) | Owner: Always · Worker: Restricted/No | Owner-only (`CurrentShop`) | Keep owner-only by default (high fraud risk). |
| `report.view` | View sales, expense, purchase, inventory, due, analytics reports (`GET /reports/{type}`) | Owner: Always · Worker: Opt-in | `reports` | Direct rename/alias from `reports`. |
| `finance.view` | View owner dashboard metrics, P&L, cash balance, cash-flow forecast (`GET /finance/*`) | Owner: Always · Worker: Restricted/Opt-in | Owner-only (`CurrentShop`) | Keep owner-only by default; allow opt-in if approved. |
| `ai.insights.view` / `voice.use` / `ocr.use` | AI insights (`GET /insights`), Bangla voice (`POST /voice/*`), invoice OCR (`POST /invoices*`) | Owner: Always · Worker: Opt-in | `voice`, `invoices`; `insights` is Owner-only | Allow `ai.insights.view` opt-in; keep `voice.use` & `ocr.use` requiring `transaction.create` / `purchase.manage` to save. |
| `worker.manage` | View, invite, edit permissions, activate/deactivate, remove workers (`/shop/members*`) | Owner: Always · Worker: **Never** | Owner-only (`CurrentShop`) | Keep Owner-only (`worker.manage` reserved for Owner). |
| `shop.settings.manage` | Update shop profile, opening cash, hours (`PUT /shop`) | Owner: Always · Worker: **Never** (or explicitly restricted) | Owner-only (`CurrentShop`) | Keep Owner-only. |

> **Migration Strategy (Backward Compatibility):** Existing `shop_members.permissions` rows from Alembic `0004` store the 10 coarse strings (`sales`, `purchases`, `customers`, `suppliers`, `inventory`, `payments`, `voice`, `invoices`, `reports`, `notifications`). A future RBAC migration (Part 09) should expand each coarse string via a deterministic mapping table (e.g., `sales` → `transaction.view`, `transaction.create`; `customers` → `customer.view`, `customer.create`, `customer.edit`; `inventory` → `inventory.view`, `inventory.manage`; `payments` → `payment.record`; `reports` → `report.view`) so existing worker memberships are preserved without privilege escalation.

---

## 4. Account and Shop Relationship Model

### 4.1 Conceptual Entity-Relationship Diagram

```mermaid
erDiagram
    USER ||--o| SHOP : "owns (owner_user_id, unique)"
    USER ||--o| SHOP_MEMBER : "works_in (user_id, unique)"
    SHOP ||--o{ SHOP_MEMBER : "employs"
    USER ||--o{ USER_SESSION : "has"
    USER ||--o{ AUDIT_LOG : "acts"
    SHOP ||--o{ AUDIT_LOG : "scopes"
    SHOP ||--o{ CUSTOMER : "owns"
    SHOP ||--o{ SUPPLIER : "owns"
    SHOP ||--o{ PRODUCT : "owns"
    SHOP ||--o{ TRANSACTION : "owns"
    SHOP ||--o{ PAYMENT : "owns"
    SHOP ||--o{ LEDGER_ENTRY : "owns"
    SHOP ||--o{ SYNC_OPERATION : "owns"
    SHOP ||--o{ NOTIFICATION : "owns"
    SHOP ||--o{ INVOICE_RECORD : "owns"
    SHOP ||--o{ AI_PROCESSING_RECORD : "owns"
```

### 4.2 Entity Fields & Relationship Constraints

| Concept | Database Representation | Key Fields & Constraints |
|---|---|---|
| **User Account** | `users` | `id` (UUID), `full_name`, `mobile` (unique, `^01[3-9]\d{8}$`), `email` (nullable, unique), `password_hash` (scrypt), `role` (`owner \| worker \| customer \| admin`), `is_active` (bool), `phone_verified_at` (timestamptz), `created_at`, `last_login_at` |
| **Shop** | `shops` | `id` (UUID), `owner_user_id` (**unique FK → `users.id`**, `RESTRICT`), `shop_name`, `owner_name`, `mobile`, `email`, `address`, `business_type`, `opening_time`, `closing_time`, `description`, `currency` (`BDT`), `opening_cash_paisa`, `status` (`active \| suspended`), `created_at`, `updated_at` |
| **Shop Worker Membership** | `shop_members` | `id` (UUID), `shop_id` (FK → `shops.id`, `CASCADE`), `user_id` (**unique FK → `users.id`**, `CASCADE`), `status` (`invited \| active \| inactive`), `permissions` (`JSON` list), `created_at` |
| **Invitation & Verification** | `password_resets` & `phone_verifications` | `user_id`, `code_hash` (SHA-256 of 8-digit invite / 6-digit OTP), `expires_at` (72h for invite, short TTL for OTP), `attempts` (max 5), `used_at` |
| **Audit Record** | `audit_logs` | `id`, `shop_id` (nullable FK), `user_id` (nullable FK), `action`, `entity_type`, `entity_id`, `details` (JSON: `reason`, `before`, `after`, `via`), `created_at` |

### 4.3 Multi-Shop vs Single-Shop Evaluation

- **SRS Draft-1 (§1.7.8 & ADR-003):** Explicitly marks "Enterprise-level multi-business management" **out of scope**.
- **Existing Codebase:** `shops.owner_user_id` has a `UNIQUE` constraint and `shop_members.user_id` has a `UNIQUE` constraint. Every `GET /shop` and `CurrentStaffShop` dependency resolves **exactly one shop** from `principal.user` (`staff_access()`).
- **Decision:** **Keep 1-shop-per-owner and 1-shop-per-worker in v1.** Do **not** silently introduce multi-shop behavior (which would require `X-Shop-Id` context switching, offline multi-DB partitioning, and cross-shop worker membership UI). Only Customer Portal (if ratified) has a cross-shop switcher because a person may buy from multiple shops.

### 4.4 Cross-Shop Tenant Isolation Rules

1. **Server resolves `shop_id` exclusively from session `principal.user`**, never from URL path, query string, or JSON body (except Admin metadata endpoints `/admin/shops/{shop_id}` which never access business tables, and Customer Portal `/customer/shops/{shop_id}` which verifies `customers.phone == user.mobile`).
2. **Shop suspension (`shops.status == 'suspended'`)** immediately blocks both `owner` (`CurrentShop`) and all `worker` (`CurrentStaffShop`) requests with `403 ERR-SHOP-403`.
3. **Worker deactivation/removal** immediately revokes all `UserSession` rows (`revoked_at = utcnow()`) and `staff_access()` returns `None` (`404 ERR-SHOP-404` on `/shop`), blocking access even with a cached refresh token.
4. **Offline SQLite isolation:** Local SQLite queries filter every table by `shop_id`. On server sync, every `SyncOperation` executes inside `CurrentStaffShop` with `ctx.shop_id` enforced on every referenced `customer_id`, `supplier_id`, `product_id`, and `transaction_id` (`403 ERR-SEC-004` on mismatch).

---

## 5. Authentication, Onboarding & Routing Workflows

### 5.1 Merchant Registration & Shop Owner Onboarding

```mermaid
flowchart LR
    A["Open Registration Portal (SCR-AUTH-02)"] --> B["Enter Name, Mobile, Optional Email, Password (role=owner)"]
    B --> C["POST /auth/register (201 SessionOut, role='owner')"]
    C --> D["Account/Phone Verification (Target: PhoneVerificationScreen)*"]
    D --> E["Shop Setup (SCR-SHOP-01: Shop details + opening cash)"]
    E --> F["POST /shop (creates Shop with owner_user_id = user.id)"]
    F --> G["Shop Owner Portal (HomeShell, role=shopOwner, all permissions)"]
```

*\*Note on current gap:* Step D (Account/Phone Verification) is currently bypassed for `owner` accounts in `AppRouter.gate()` (`app_router.dart:92-146`) and `MockAuthRepository` (`phoneVerified: role != AppRole.customer`). Target workflow requires deciding whether to enforce mobile OTP verification for Merchants before shop creation (blocked on SMS provider Q-05).

### 5.2 Shop Worker Onboarding

```mermaid
flowchart LR
    A["Shop Owner opens Workers (SCR-SHOP-03)"] --> B["Enter Worker Name, Mobile, Granular Permissions"]
    B --> C["POST /shop/members (creates User role='worker' + ShopMember status='invited' + 8-digit invite code)"]
    C --> D["Owner shares 8-digit code with Worker"]
    D --> E["Worker opens Accept Invite (SCR-AUTH-05) on Login screen"]
    E --> F["Enters Mobile, Code, New Password → POST /auth/invitations/accept"]
    F --> G["Backend sets password_hash, marks invite used, sets ShopMember status='active', opens Session"]
    G --> H["Worker routed to Shop Worker Portal (WorkerHomeScreen, permission-filtered UI)"]
```

*Edge cases:*
- If the mobile belongs to an `owner`, `customer`, or `admin` → rejected (`400 ERR-MEMBER-001`).
- If the worker already belongs to a shop → rejected (`409 ERR-MEMBER-002`).
- If the owner revokes/deactivates/removes the worker → sessions are revoked immediately; re-login sees `waitingForOwner` state (`ERR-SHOP-404`), **never** `ShopSetupScreen`.

### 5.3 Platform Admin Authentication & Management

```mermaid
flowchart LR
    A["Server Operator runs: python -m app.cli create-admin"] --> B["Admin account created (role='admin', password hashed, audited)"]
    B --> C["Admin opens Login (SCR-AUTH-01) — no public Admin signup"]
    C --> D["POST /auth/login (verifies password + is_active, creates UserSession)"]
    D --> E["AppRouter.gate() verifies UserOut.role == 'admin'"]
    E --> F["AdminShell (Overview, Users, Shops, Audit Log; zero shop financial access)"]
```

### 5.4 Post-Login Routing Guard (`AppRouter.gate()`)

Client never chooses its own portal from local role flags. Routing runs deterministically from the server-verified `UserOut.role` and `GET /shop` response:
1. No authenticated `user` → `LoginScreen` (`SCR-AUTH-01`).
2. `user.role == admin` → `AdminShell` (cannot open `HomeShell` or `/shop`).
3. `user.role == customer` *(prototype)* → if `!phoneVerified` → `PhoneVerificationScreen`, else `CustomerShell`.
4. `user.role in (owner, worker)` → load `GET /shop`:
   - Network/server failure → retry view (`ERR-SYNC-002`).
   - `shop == null` and `user.role == worker` → `waitingForOwner` state (logout + retry).
   - `shop == null` and `user.role == owner` → `ShopSetupScreen` (`SCR-SHOP-01`).
   - `shop != null` → `HomeShell` configured with `role` (`shopOwner` or `worker`) and server-returned `shop.permissions`.
