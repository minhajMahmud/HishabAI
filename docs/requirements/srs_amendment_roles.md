# SRS Amendment: Role Architecture, Worker Onboarding, Admin Portal & Portal Separation

> **Requirement Origin Notice:** None of the requirements in this document were part of original `docs/SRS.pdf` (**SRS Draft-1**). All `AR-*` requirements below are **User-Requested Additions / Requirement Amendments** introduced after SRS Draft-1 to support separate Merchant Registration / Shop Owner, Shop Worker, Platform Admin, and (conditionally) Customer experiences. Original SRS Draft-1 requirements remain in [`srs_requirements_analysis.md`](./srs_requirements_analysis.md).

## 1. Purpose & Scope

SRS Draft-1 (`docs/SRS.pdf`) assumed a single authenticated human role (**Merchant = Shop Owner**), with Customers and Suppliers modelled strictly as shop-owned records and AI modelled as an internal system service.

The updated target architecture introduces:
1. **Merchant Registration & Shop Owner Portal** (unified account identity: Merchant = Shop Owner).
2. **Shop Worker Portal** (daily operations interface governed by shop-scoped, owner-assigned granular permissions).
3. **Admin Portal** (platform-level user, shop, configuration, monitoring, and audit administration — securely provisioned, isolated from private shop financial records).
4. **Customer & AI Boundary** (Customer remains a shop record unless the Customer Portal scope is formally ratified; AI remains an internal system capability embedded into Owner and Worker workflows).

---

## 2. Amendment Requirements (`AR-*`)

### 2.1 Merchant Registration & Shop Owner Identity (`AR-REG-*`)

| ID | Title | Description | Origin | Portal | Role | Implementation Status |
|---|---|---|---|---|---|---|
| AR-REG-01 | Unified Merchant → Shop Owner Onboarding | Public registration allows a new merchant to create an account, verify the account, create a shop profile, and automatically become the `owner` of that shop without creating duplicate Merchant/Owner accounts. | User-Requested Addition | Public Auth / Shop Owner | Merchant (`owner`) | **Partially Implemented**: `POST /auth/register` (`role="owner"`) + `ShopSetupScreen` + `POST /shop` create a single `owner` user owning 1 shop. **Gap:** account/phone verification (`PhoneVerificationScreen`) is currently skipped for `owner` and enforced only for `customer`. |
| AR-REG-02 | Role-Verified Post-Login Routing | After authentication, the backend determines the user's verified role and shop membership; client-supplied role assertions are never trusted for authorization. | User-Requested Addition | Auth / Routing | System | **Implemented**: `AppRouter.gate()` routes from server-verified `UserOut.role` and `GET /shop`; `POST /auth/register` rejects `worker` and `admin`. |

### 2.2 Shop Worker Onboarding & Lifecycle (`AR-WORK-*`)

| ID | Title | Description | Origin | Portal | Role | Implementation Status |
|---|---|---|---|---|---|---|
| AR-WORK-01 | Worker Account Creation & Invite | Only an active Shop Owner may create or invite a Shop Worker for their own shop by mobile number (and name for new accounts) with initial permissions. | User-Requested Addition | Shop Owner | Shop Owner | **Implemented**: `POST /shop/members`, `ShopMembersScreen`, 8-digit one-time invite code (72h expiry, SHA-256 hashed). **Gap:** Existing unattached `worker` accounts attach immediately without invite acceptance consent. |
| AR-WORK-02 | Worker Invitation Acceptance & Setup | An invited worker completes account setup using mobile number, one-time invitation code, and their own chosen password (never visible to the owner), activating their `ShopMember` record. | User-Requested Addition | Public Auth | Shop Worker | **Implemented**: `POST /auth/invitations/accept`, `AcceptInviteScreen`. **Gap:** Mock/offline mode has no invite flow (`ERR-SYNC-002`). |
| AR-WORK-03 | Worker Permission Assignment | The Shop Owner configures granular permissions per worker in their shop; changes take effect on the backend immediately. | User-Requested Addition | Shop Owner | Shop Owner | **Partially Implemented**: `PATCH /shop/members/{user_id}` and `ShopMembersScreen` support 10 coarse module permissions (`WORKER_PERMISSIONS`), not the full 15+ granular action permissions. |
| AR-WORK-04 | Worker Activation, Deactivation & Removal | The Shop Owner can activate, deactivate (`status=inactive`, revoking active sessions immediately), renew invite codes, or remove a worker from the shop. | User-Requested Addition | Shop Owner | Shop Owner | **Implemented**: `PATCH /shop/members/{user_id}`, `POST /shop/members/{user_id}/invite`, `DELETE /shop/members/{user_id}`. **Gap:** Deactivated worker's offline SQLite cache is not wiped until next online sync/API check. |
| AR-WORK-05 | Cross-Shop Worker Isolation | A Shop Worker belongs strictly to their assigned shop; any attempt to read/write another shop's records by ID, parameter, or sync payload is rejected (`403 ERR-SEC-004` / `404`). | User-Requested Addition | Backend / Sync | System | **Implemented (Backend)**: `staff_access()` resolves `shop_id` strictly from `ShopMember` for `current_principal`. |
| AR-WORK-06 | Shop Worker Daily Operational Workspace | The Shop Worker portal exposes operational workflows (dashboard/home, sales, purchases, expenses, customers, inventory, suppliers, payments, due tracking, Bangla voice, invoice OCR, notifications, authorized reports) gated by assigned permissions. | User-Requested Addition | Shop Worker | Shop Worker | **Partially Implemented**: `WorkerHomeScreen` + `HomeShell(role: AppRole.worker)` + `RoleNavigation`. **Gaps:** All `GET` reads on customers/suppliers/products/transactions/payments bypass permission checks on backend; expenses are bundled under `purchases`; multi-device pull sync is missing. |

### 2.3 Granular Permission Model (`AR-PERM-*`)

| ID | Title | Description | Origin | Portal | Role | Implementation Status |
|---|---|---|---|---|---|---|
| AR-PERM-01 | Shop-Level Permission Catalogue | Permissions are defined at granular action scope (`transaction.view/create/edit/delete`, `customer.view/create/edit`, `inventory.view/manage`, `purchase.manage`, `payment.record`, `report.view`, `finance.view`, `worker.manage`, `shop.settings.manage`, plus AI/OCR/notification/due-adjust capabilities). | User-Requested Addition | Shop Owner / Worker / Backend | System | **Partially Implemented**: Current code uses 10 coarse strings (`sales`, `purchases`, `customers`, `suppliers`, `inventory`, `payments`, `voice`, `invoices`, `reports`, `notifications`). Needs migration to granular action permissions. |
| AR-PERM-02 | Backend & Sync RBAC Enforcement | Every REST endpoint and every offline sync operation (`POST /sync/operations`) enforces the caller's verified role and shop permissions; frontend checks are UI hints only. | User-Requested Addition | Backend / Sync | System | **Partially Implemented**: Write endpoints and `sync.apply_batch` check coarse permissions; **read endpoints** (`GET /customers`, `GET /suppliers`, `GET /products`, `GET /transactions`, `GET /payments`) currently skip permission checks. |

### 2.4 Platform Admin Portal (`AR-ADM-*`)

| ID | Title | Description | Origin | Portal | Role | Implementation Status |
|---|---|---|---|---|---|---|
| AR-ADM-01 | Secure Admin Provisioning & Auth | Admin accounts cannot be created through public registration; they are provisioned strictly via secure server-side CLI (`python -m app.cli create-admin`) and authenticated via login. | User-Requested Addition | Admin / CLI | Platform Admin | **Implemented**: `backend/app/cli.py`, `RegisterIn` rejects `"admin"`. |
| AR-ADM-02 | Platform Dashboard & Registration Monitoring | Admin views platform KPIs (total/active/inactive users by role, total/active/suspended shops, recent owner registrations, monthly shop registration trends) and registration monitoring metrics. | User-Requested Addition | Admin | Platform Admin | **Partially Implemented**: `GET /admin/summary` + `AdminShell` Overview tab cover counts and 6-month shop bar chart; detailed registration/invite monitoring metrics are missing. |
| AR-ADM-03 | User, Owner & Worker Account Management | Admin searches/filters users (`owner`, `worker`, `customer`, `admin`), inspects shop associations and account audit activity, and activates or suspends non-admin accounts with a mandatory audited reason. | User-Requested Addition | Admin | Platform Admin | **Implemented (Core)**: `GET /admin/users`, `GET /admin/users/{id}`, `GET /admin/users/{id}/activity`, `POST /admin/users/{id}/status`, `AdminShell` Users tab. **Gap:** Worker invitation status (`invited`/`active`/`inactive`) is not shown in `AdminUserOut`. |
| AR-ADM-04 | Platform Shop Management | Admin searches/filters shops, inspects shop profile metadata and worker counts, and activates or suspends shops with a mandatory audited reason (blocking owner and worker operations with `403 ERR-SHOP-403`). | User-Requested Addition | Admin | Platform Admin | **Implemented**: `GET /admin/shops`, `GET /admin/shops/{id}`, `POST /admin/shops/{id}/status`, `AdminShell` Shops tab. |
| AR-ADM-05 | Financial Privacy & Exceptional Access Isolation | Admin endpoints never expose private shop financial records (transactions, balances, cash, ledgers, inventory, AI insights); any future exceptional support access must be explicitly authorized, time-bound, limited, and audited. | User-Requested Addition | Admin / Backend | System | **Implemented (Zero Financial Access)**: `AdminShopOut` excludes all financial fields; `CurrentAdmin` gets `403` on shop endpoints. Exceptional break-glass access is not designed/implemented. |
| AR-ADM-06 | Administrative Audit Logs | All admin provisioning, user status, and shop status changes write immutable records to `audit_logs` with actor, target, reason, before/after state, and timestamp, viewable in Admin Portal. | User-Requested Addition | Admin | Platform Admin | **Implemented**: `GET /admin/audit` + `AdminShell` Audit Log tab. |
| AR-ADM-07 | Platform Configuration & System Monitoring | Admin configures platform-level settings (session timeouts, rate limits, feature flags, seed lists) and monitors system health (DB, AI models, sync error rates). | User-Requested Addition | Admin | Platform Admin | **Not Implemented**: Only `GET /health` exists; no admin config or system monitoring endpoints/UI exist. |

### 2.5 Conditional Customer Portal Prototype (`AR-CUST-*`, Conflict Notice)

| ID | Title | Description | Origin | Portal | Role | Implementation Status |
|---|---|---|---|---|---|---|
| AR-CUST-01 | Customer Account & Phone Verification | Optional Customer self-service account with mandatory mobile OTP verification (`phone_verified_at`). **Conflict:** SRS Draft-1 defines Customer strictly as a shop record (`GAP-01`, `ADR-005`), and Part 01 §2.E instructs not to create a separate Customer login portal unless required by the original SRS. | Prototype Extension (Phase 3, Unratified) | Customer (Conditional) | Customer | **Implemented as Prototype**: `backend/app/api/customer_portal.py`, `lib/features/customer_portal/`, `registration_screen.dart` role toggle. Pending stakeholder decision to ratify or disable. |
| AR-CUST-02 | Cross-Shop Record Linking | Customer views read-only purchases, ledger, and payments across shops where `customers.phone == user.mobile`. | Prototype Extension (Phase 3, Unratified) | Customer (Conditional) | Customer | **Implemented as Prototype** (`customer_portal.py`). **Risk:** No merchant consent (`CP-04`) or shop-side phone verification (`CP-05`); online payment is disabled ("coming soon"). |
