# Ten-Part Implementation Roadmap & Portal Acceptance Criteria

> **Updated:** 2026-12-03 (Part 01 Architecture & Role Alignment).
> **Rules:** All phases must follow [`development_rules.md`](./development_rules.md), [`../requirements/role_analysis_and_access_control.md`](../requirements/role_analysis_and_access_control.md), [`../requirements/srs_amendment_roles.md`](../requirements/srs_amendment_roles.md), and [`../ui/panel_architecture.md`](../ui/panel_architecture.md).

---

## 1. Current Baseline & Adjusted 10-Part Roadmap

Because earlier development phases (Phases 02–08, Customer Portal Phase 3, and Worker/Admin Alembic `0003..0004`) already built substantial portions of the codebase, each part below states **both** what already exists in the repository and what remains to complete and verify it cleanly without rewriting existing modules.

| Part | Title & Scope | Current Repo Status | Remaining Work / Gaps to Close | Primary SRS / AR IDs |
|---|---|---|---|---|
| **Part 01** | **SRS, Architecture, Role & Permission Analysis** | **Complete (2026-12-03)** | Stakeholder sign-off on `Q-08..Q-14` (`Q-08` Customer Portal, `Q-09` Owner OTP, `Q-10` Worker Finance/Edit/Delete, `Q-11` Admin Config/Monitoring). | All FR/NFR, `AR-*` |
| **Part 02** | **Customer Portal (Only if Ratified)** | **Prototype Implemented** (`CustomerShell`, `/customer/*`, `PhoneVerificationScreen`) | **Blocked on `Q-08`:** Either (a) formalize `CP-01..08` + add shop-owner consent & phone-link verification (`RISK-05`), or (b) hide Customer registration toggle and disable `/customer/*` to match SRS Draft-1 & §2.E. | `AR-CUST-01..02`, `CP-01..08` |
| **Part 03** | **Merchant Registration & Shop Owner Account Onboarding** | **Implemented (Core)** (`RegistrationScreen`, `ShopSetupScreen`, `POST /auth/register`, `POST /shop`) | Enforce Merchant account verification step if `Q-09` approved; add shop logo upload (`FR-SHOP-01/02`); add secure token storage (`RISK-06`) & SMS/email reset delivery (`Q-05`). | `FR-AUTH-01..04`, `FR-SHOP-01..02`, `AR-REG-01..02` |
| **Part 04** | **Shop Worker Operational Portal** | **Prototype Implemented** (`WorkerHomeScreen`, `HomeShell(worker)`, `RoleNavigation`) | Gate Khata/Products tiles & Suppliers/PaymentHistory menus by granular `*.view` permissions; enforce local `MerchantOperationsController` checks across all writes; add multi-line `ManualTransactionScreen` & decouple `expense.manage`; add `OfflineBanner`. | `FR-CUST-*`, `FR-TRANS-*`, `FR-INV-*`, `FR-SUP-*`, `FR-PAY-*`, `AR-WORK-06` |
| **Part 05** | **Shop Owner Dashboard & Worker Management** | **Implemented (Core)** (`DashboardScreen`, `ProfitLossScreen`, `ReportsScreen`, `ShopMembersScreen`, `DueAdjustmentScreen`) | Migrate `ShopMembersScreen` chips from 10 coarse permissions to granular action permissions; show worker `created_by` attribution on transactions/payments (`RISK-08`); add Transaction Correction UI (`FR-TRANS-05`); add server backup status view (`FR-SEC-02`). | `FR-FIN-*`, `FR-REPORT-*`, `FR-TRANS-05`, `AR-WORK-01..04` |
| **Part 06** | **Admin Portal & Platform Administration** | **Core Implemented** (`AdminShell`, `/admin/*`, `app.cli create-admin`) | Add locale (`bn`/`en`) switcher in `AdminShell`; add Registration Monitoring details, Platform Configuration (`AR-ADM-07`), System Health Monitoring (DB/Whisper/Tesseract/sync failure metrics), and worker invite status in `AdminUserOut`. | `AR-ADM-01..07` |
| **Part 07** | **AI-Assisted UI & Workflow Integration** | **Implemented (Core)** (`SCR-AI-01..06`, `SCR-FIN-01`, `ai_services/*`) | Wire `InvoiceVerificationScreen` confirm to `POST /invoices/{id}/confirm` (`AMB-34`); evaluate real Bangla speech (`faster-whisper`) & real photographed invoices (`tesseract`); resolve offline voice queue (`Q-06` / `FR-SYNC-05`); persist `aiConsent` (`NFR-05.4`). | `FR-TRANS-01/06`, `FR-OCR-01..03`, `FR-AI-01..04`, `FR-FIN-02` |
| **Part 08** | **Cross-Portal Integration & Testing** | **Partial** (`pytest` 52 passed; Flutter unit/widget fakes) | Add `sqflite_common_ffi` (or device) tests for SQLite v3/v4 outbox & migrations; widget tests for untested CRUD/ledger screens; RBAC UI-gating tests across Owner/Worker/Admin; end-to-end contract tests with live backend. | `NFR-01..19` |
| **Part 09** | **Backend, Database, Auth, RBAC & API Completion** | **Partial** (FastAPI + Alembic `0001..0004` on SQLite) | Implement Alembic `0005` granular permission migration + backend `*.view` read checks (`RISK-01`); decouple `expense.manage`; require worker consent on re-attach (`RISK-04`); implement multi-device pull/delta sync (`GET /sync/pull`, `RISK-02`); add `created_by` to DTOs; add `q`/`product_id` filters on `GET /transactions`; implement Admin config/health endpoints; verify live **PostgreSQL** migrations & `SELECT FOR UPDATE` concurrency. | `AR-PERM-01..02`, `FR-SYNC-03..04`, `FR-SEC-01` |
| **Part 10** | **Full-System Integration, Security Audit, Acceptance & Release** | **Not Started** | Cross-tenant & RBAC penetration/security audit; offline cache clearing on worker deactivation/shop suspension (`RISK-03`); performance benchmarks (`NFR-01`: 1,000 rows ≤ 3s, dashboard ≤ 3s); accessibility & Bangla l10n audit; scheduled PostgreSQL backup/restore drill (`scripts/backup_db.sh`); TLS/reverse-proxy/Redis rate-limiter deployment & release APK. | All SRS & `AR-*`, `NFR-01..19` |

> **Recommended Next Phase:** Complete stakeholder resolution of `Q-08..Q-14`, then execute **Part 09 (Backend RBAC Read Enforcement, Granular Permissions & Pull Sync)** in lockstep with **Part 03–06** incremental gap closures so offline multi-device Owner ↔ Worker consistency works end-to-end before Part 08/10 full-system verification.

---

## 2. Acceptance Criteria for Each Portal

### 2.1 Merchant Registration & Shop Owner Portal (`owner`)

1. **Unified Identity:** Registering as a Merchant creates exactly one `User` with `role = "owner"` (no duplicate Merchant + Owner account); client-supplied roles (`worker`, `admin`) are rejected with `422`.
2. **Onboarding Gate:** Unverified/shop-less owners are routed to verification (if `Q-09` enabled) and `ShopSetupScreen` (`POST /shop`), never directly to an uninitialized dashboard.
3. **Owner Dashboard & Finance:** All 7 `FR-FIN-01` figures, P&L (`FR-FIN-03`), reports (`FR-REPORT-01..06`), and labelled cash-flow estimates (`FR-FIN-02`) match recorded confirmed transactions/payments/price-history and exclude cancelled records.
4. **Worker Management (`AR-WORK-01..04`):** Owner can invite workers (receiving an 8-digit one-time code shown once), assign/update granular permissions, activate/deactivate access (revoking worker sessions immediately), renew expired codes, and remove workers strictly within their own shop.
5. **Sensitive Controls:** Transaction cancellation/correction (`FR-TRANS-05`) and due adjustments (`FR-PAY-07` with password re-entry) write immutable `audit_logs` and reverse/adjust stock and ledgers atomically.
6. **Attribution & Sync:** Owner can view which user (`created_by`) recorded entries and pull-sync records created on worker devices.

### 2.2 Shop Worker Portal (`worker`)

1. **Invite-Only Onboarding:** Workers cannot self-register via public signup; they join only via valid 8-digit invite code + own password (`AcceptInviteScreen` → `POST /auth/invitations/accept`), which the owner never sees.
2. **Waiting / Revoked States:** A worker without an active `ShopMember` row sees `waitingForOwner` (`ERR-SHOP-404`), never `ShopSetupScreen`. Deactivation or shop suspension (`403 ERR-SHOP-403`) revokes sessions and clears/locks shop operational access.
3. **Strict Permission Enforcement (UI + API + Sync):**
   - Navigation tabs, quick-action tiles, "More" menu entries, and mutation buttons appear **only** when the worker holds the corresponding granular permission.
   - Direct API calls (`GET` and `POST/PUT/PATCH/DELETE`) and `POST /sync/operations` items lacking the required permission return `403 ERR-SEC-002`.
   - Workers with no `inventory.view` or `supplier.view` cannot inspect product purchase prices or supplier payables.
4. **Cross-Shop Isolation:** Workers cannot access or mutate any other shop's records (`403 ERR-SEC-004` / `404`).
5. **Offline & Sync Consistency:** Permitted operations work offline in `bn` or `en` with client UUIDs, never queue locally forbidden actions, and synchronize bidirectionally (push + pull) when online.

### 2.3 Platform Admin Portal (`admin`)

1. **Zero Public Signup:** Admin accounts are created exclusively via `python -m app.cli create-admin` (audited in `audit_logs`).
2. **Strict Role & Financial Isolation:** Only `role = "admin"` enters `AdminShell` and `/admin/*`; owners, workers, and customers receive `403 ERR-SEC-002`. Admins receive `403` on shop operational endpoints, and `/admin/shops` exposes profile/status/worker-count metadata only — **never** transactions, balances, cash, or ledgers.
3. **Audited Lifecycle Control:** Suspending/activating a user or shop requires a non-blank `reason` (`ERR-ADMIN-002`), writes before/after state to `audit_logs`, immediately revokes sessions on suspension, and blocks suspended shops with `403 ERR-SHOP-403`. Admin accounts cannot be altered via API (`403 ERR-ADMIN-001`).
4. **Admin Monitoring, Config & Locale:** Admin Portal supports Bangla/English switching, registration monitoring, platform configuration, system health status, and immutable audit log inspection.

### 2.4 AI-Assisted Workflows (Embedded Capability)

1. **No Autonomous Financial Writes:** Voice STT/parsing (`/voice/*`), invoice OCR (`/invoices`), insights (`/insights`), and cash-flow forecasts (`/finance/cash-flow-forecast`) never insert into `transactions`, `payments`, `inventory_movements`, or `ledger_entries`.
2. **Human Confirmation & Fallback:** Voice drafts (`SCR-AI-02`) and OCR extractions (`SCR-AI-04`) allow full editing, flag missing/low-confidence/unmatched fields, provide manual fallback, and commit only on explicit confirmation (`POST /transactions` or `POST /invoices/{id}/confirm`).
3. **Shop Isolation & Transparency:** Entity matching (customers, products, suppliers) runs strictly within `ctx.shop_id`; forecasts and insights display `is_estimate` labels and supporting metrics; unavailable models return explicit `503` (`ERR-VOICE-003` / `ERR-OCR-005`).

### 2.5 Conditional Customer Portal (`customer`, Only If Ratified via `Q-08`)

1. If kept: requires verified BD mobile (`phone_verified_at`), explicit shop consent/verification (`CP-04`, `CP-05`), strict per-customer/per-shop read isolation (no private shop notes/cost data), and disabled online payment until a gateway is specified.
2. If disabled per SRS Draft-1 & §2.E: Customer registration toggle and `/customer/*` routes are deactivated, leaving Customers strictly as shop-owned records (`FR-CUST-01..04`).
