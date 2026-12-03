# Architecture Overview

Source of truth for requirements: SRS Draft-1 (`docs/SRS.pdf`).

## Layers

```text
Flutter app (offline-first)
  │  HTTPS/TLS, JSON, JWT  (NFR-04.2)
  ▼
FastAPI backend ──► ai_services (STT, LLM JSON extraction, OCR, BI)
  │
  ▼
PostgreSQL (multi-shop, shop_id scoped)  (NFR-12.2)
```

| Layer | Owns | Must not |
|-------|------|----------|
| `frontend/flutter_app` | UI, local offline store, sync queue, input capture (mic/camera) | Query PostgreSQL directly; run AI inside widgets |
| `backend/app` | Auth, validation, business rules, transactions, ledgers, inventory, reports, sync endpoint | Contain model inference code (call `ai_services`) |
| `ai_services` | Whisper STT, transaction parser (text→JSON), OCR (image→JSON), forecasting/insights | Write financial records (returns drafts only) |
| `database` | Migrations, seeds, schema docs | Hold business logic |

## Key flows

**Voice transaction (FR-TRANS-01, FR-TRANS-03):**
mic → upload/local → `ai_services.transcription` → `ai_services.transaction_parser` → backend validation → confirmation screen → user confirms → transaction + ledger + inventory updated atomically.

**OCR invoice (FR-OCR-01..03):** camera → `ai_services.ocr` → extracted items → verification screen → purchase transaction + stock + supplier due.

**Offline sync (FR-SYNC-01..05, NFR-16):** each offline record gets a client UUID → local queue (PENDING/SYNCING/SYNCED/FAILED) → uploaded in chronological order → backend upserts idempotently by client UUID → conflicts (e.g. INSUFFICIENT_STOCK) marked PENDING_REVIEW.

## Cross-cutting rules

- Human-in-the-loop: AI/OCR output is never committed without user confirmation (NFR-09.3).
- Every query is scoped by `shop_id` from the authenticated user (NFR-04.5).
- Money: `Decimal(12,2)`, never float. Due = total − paid, computed server-side.
- Audit log on create/update/delete of financial records (NFR-17).
- Predictions are labelled as estimates (NFR-19).

## Existing architecture analysis (Updated 2026-12-03)

| Area | State |
|------|-------|
| **Flutter app** | Feature-first clean architecture (`lib/features/<f>/{data,domain,presentation}`) across `admin`, `ai_insights`, `authentication`, `customer_portal`, `customers`, `dashboard`, `data_management`, `finance`, `inventory`, `invoices`, `notifications`, `payments`, `reports`, `shop_profile`, `suppliers`, `synchronization`, `transactions`. Uses SDK `ChangeNotifier`/`ValueNotifier`, `Navigator`, `dart:io` `HttpClient`, `sqflite` v3 outbox, `image_picker`, `record`, and bundled `Noto Sans Bengali`. |
| **Auth / roles** | 4 roles implemented: `AppRole.shopOwner` (`owner`), `AppRole.worker` (`worker`), `AppRole.customer` (`customer` — unratified prototype), `AppRole.admin` (`admin`). `RoleNavigation` and `AppRouter.gate()` route from server-verified roles. |
| **Backend** | FastAPI (`backend/app/main.py`) with 60+ endpoints across `auth`, `shops` (incl. `/shop/members`), `customers`, `suppliers`, `products`, `transactions`, `payments`, `reports`, `finance`, `ai` (`voice`, `invoices`, `insights`, `notifications`, `sync`), `customer_portal`, `admin`, and `/health`. SQLAlchemy + Alembic `0001..0004` (20 tables). `pytest`: 52 passed, 1 skipped on SQLite. |
| **AI services** | Local inference in `ai_services/`: `faster-whisper` (`transcription`), rule-based Bangla/Banglish parser (`transaction_parser`), system `tesseract` (`ocr`), rule-based `business_intelligence` (insights & 7-day cash-flow estimate). |
| **Key gaps vs target** | Coarse 10-permission worker model vs 15+ granular permissions; `GET` endpoints unchecked for workers; push-only sync (no multi-device pull sync); in-memory JWT tokens in Flutter; Merchant phone verification skipped; Admin config/monitoring missing; Customer Portal prototype conflicts with SRS Draft-1 (`Q-08`); PostgreSQL not yet live-tested. |

## Role-based application architecture

- **Unified Merchant = Shop Owner (`owner`):** Registers via public registration, creates one shop, owns all permissions, manages workers, and accesses owner dashboard/P&L/reports/AI/settings. See [`../requirements/role_analysis_and_access_control.md`](../requirements/role_analysis_and_access_control.md) and [`../requirements/srs_amendment_roles.md`](../requirements/srs_amendment_roles.md).
- **Shop Worker (`worker`):** Invited by Shop Owner via 8-digit one-time code (`AcceptInviteScreen`), linked to one shop (`shop_members`), operates inside `WorkerHomeScreen` + operational tabs gated by assigned granular permissions.
- **Platform Admin (`admin`):** Provisioned strictly via `python -m app.cli create-admin` (never public registration). Operates in `AdminShell` (`/admin/*`) for user/shop status, registration oversight, and audit logs with zero routine access to private shop financial records.
- **Customer (Record / Conditional `customer`):** Shop-owned record in SRS Draft-1; Phase 3 Customer Portal prototype (`CustomerShell`) awaits stakeholder ratification (`Q-08`).
- **AI:** System service in `ai_services/`, never an authenticated role. Outputs drafts and labelled estimates only; financial writes always require human confirmation.

## Authentication & authorization design

- **Authentication:** mobile (or email) + password → backend issues short-lived HS256 JWT access token + rotating refresh token backed by `user_sessions` (scrypt password hashing, 30-min inactivity timeout, immediate revocation on logout/reset/suspend). *Gap:* Flutter currently holds tokens in memory (`ApiClient`) without `flutter_secure_storage`.
- **Authorization:** Backend resolves `shop_id` from verified `principal.user` (`CurrentShop` for owner-only, `CurrentStaffShop` + `staff_with(...)` for owner + active worker, `CurrentAdmin` for admin). Client-supplied roles or shop IDs are never trusted.
- **Sensitive actions** (due adjustment `FR-PAY-07`, transaction cancel `FR-TRANS-05`, admin status changes `AR-ADM-03/04`) require password re-entry or mandatory audited reason and write immutable `audit_logs`.
- **Flutter route guards** (`core/routing/app_router.dart`): unauthenticated → Login; `admin` → `AdminShell`; `owner` without shop → `ShopSetupScreen`; `worker` without active membership → `waitingForOwner`; active staff → `HomeShell(role, permissions)`.
- **Offline:** Local SQLite store (`sqflite`, native mobile/macOS) queues mutations in `sync_outbox` with client UUIDs. Server re-validates permissions and shop isolation on `POST /sync/operations`.

## Shared component strategy

- `core/theme`: tokens (colours, type, spacing). `core/widgets`: generic widgets (buttons, fields, state views, banners, dialogs). `core/localization`: bn/en strings, error-matrix texts keyed by error ID.
- `shared/models`: entities used by more than one feature (Customer, Product, Supplier, Transaction, Payment, Money).
- Feature-private widgets stay in `features/<f>/presentation/widgets`.
- Full list: `docs/ui/panel_architecture.md` §4.
