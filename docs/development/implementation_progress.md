# Implementation Progress

| Stage | Scope | Status |
|-------|-------|--------|
| 0 | Project architecture scaffold | Done (2026-12-02) |
| 1 | SRS analysis & role-wise panel architecture | Done (2026-12-02) |
| 2 | Foundation: design system, shell, auth, shop (re-scoped from Customer Panel, option (a) approved 2026-12-02) | Done (2026-12-02) |
| 3 | Merchant operations | Implemented (local-first; see limitations below) |
| 4 | Merchant owner-level section | Implemented (local-first; see limitations below) |
| 5 | AI interfaces | Implemented (demo-only UI; real AI integration deferred) |
| 6 | Backend integration & testing | Frontend integration verified; backend not started (see `part06_integration_report.md`) |
| 7 | SRS audit & deployment | Not started |
| 8 | Backend, database, API, AI services | Implemented; tested on SQLite (see `part08_backend_report.md`) |

Phase details: `implementation_roadmap.md`. Prompts: `prompts/`.

## Stage 0 log (scaffold)
- Flutter app created (`flutter analyze` clean, widget test passes).
- 15 feature modules with data/domain/presentation folders.
- Backend skeleton: FastAPI `GET /health`, `requirements.txt`.
- `ai_services`, `database`, `docs`, `scripts`, `infrastructure` created.
- Architecture docs written.

## Part 01 log
- SRS copied to `docs/SRS.pdf`.
- Requirements: `docs/requirements/srs_requirements_analysis.md` (60 FR + all NFR), `role_analysis_and_access_control.md`, `ambiguity_and_gap_report.md`.
- UI: `docs/ui/panel_architecture.md` (40 screens), `docs/ui/screen_specifications.md`.
- Architecture: overview extended (existing-state analysis, auth design, shared components); ADR-003/004/005.
- Verified roles: Merchant only (Shop Owner = Merchant). Customer and Admin panels NOT SPECIFIED.

## Phase 02 log
- Customer Panel blocked (no customer role in SRS); stakeholder chose option (a), so the foundation phase was built instead.
- Zero new dependencies (ADR-006). `flutter analyze`: no issues. `flutter test`: 13/13 passed (7 validator unit tests, 6 widget flow tests at 360 dp width).
- Screens: SCR-AUTH-01..04, SCR-SHOP-01..02, SCR-DASH-01 (layout), SCR-SET-01 (language, logout), 5-tab shell. Status table: `docs/ui/panel_architecture.md` §5.3.
- MOCK: `MockAuthRepository` (in-memory accounts, reset code 123456), `MockShopRepository`. Wired as defaults in `app.dart` until P06.
- Known issues / deferred: shop logo upload (needs image picker); session and language not persisted (no storage yet); no offline banner (no connectivity detection yet); Bangla font not bundled (system font used); tablet layout not covered by tests; shop setup is one page instead of the spec's stepper.

## Part 03 log
- Implemented SCR-CUST-01..04, SCR-TRANS-01..04, SCR-INV-01..05, SCR-SUP-01..03, SCR-PAY-01..03, and SCR-SYNC-01 with a shop-scoped SQLite repository, injected through the app composition root. Storage is native-only (Android/iOS/macOS); see ADR-007.
- The repository atomically saves confirmed transactions, items, stock movements, ledger entries, and pending-sync records. Financial amounts are integer paisa; stock is derived from movements. Payments, due adjustments, supplier/customer ledgers, price history, and stock adjustments are persisted locally.
- Added manual-transaction confirmation coverage and calculator tests. `flutter analyze` is clean; `flutter test` passes 16 tests.
- Limits: transaction entry supports one product line; correction/re-entry and server sync/retry remain deferred to later requirements/integration. Sync status reports pending local records only. Dashboard figures remain placeholders. No SQLite integration test has been added; widget tests use an injected fake repository.

## Part 04 log
- Implemented the owner-level dashboard, P&L, reports, notification center, data/backup status, and complete settings inside the existing Merchant Panel (Shop Owner = Merchant).
- Dashboard figures are calculated from local records. Payment methods and optional opening cash are captured; schema v2 migrates historical payment methods to `UNKNOWN` and marks affected cash figures incomplete rather than assuming cash. P&L uses purchase-price history effective at sale time.
- Low-stock, customer-due, and supplier-outstanding reminders are generated and stored locally. Until Q-04 is answered, supplier reminders show outstanding balances, not due-date forecasts.
- Data/backup status reports local SQLite usage and honestly shows server backup status as unavailable. AI consent defaults off but is in-memory only; there is no external AI integration in this phase.
- Verified with `flutter analyze`, `flutter test` (24 tests), and an Android debug APK build using JDK 17; dashboard and P&L fixture widgets, report-range validation, opening-cash capture, low-stock threshold, partial cash expense, and consent toggle are covered.
- Limits: no server backup status, external AI feature, or persistent consent preference; no SQLite integration test. Legacy transaction payment methods remain unknown after migration.

## Part 05 log
- Implemented SCR-AI-01..06 and SCR-FIN-01 inside the existing Merchant Panel. Voice review and invoice verification produce editable drafts; the existing transaction confirmation screen remains the only financial write boundary.
- Invoice purchases update optional selling prices and price history atomically with the existing purchase/stock/ledger transaction. No database migration was needed.
- Insights, voice parsing, OCR extraction, and cash-flow values are explicitly demonstration data. Microphone/STT, OCR, inference APIs, real forecasts, and integration with the existing notification center remain deferred; no Python or backend AI code was added.
- Added `image_picker` for camera/gallery invoice selection and iOS usage descriptions (ADR-008). The offline voice storage/queue decision remains open under Q-06 / AMB-15; the current voice path is a simulation and does not capture audio.
- Verified with `flutter analyze` (clean), `flutter test` (32 tests passed), and `flutter build apk --debug` (JDK 17).

## Part 06 log
- Verified the role model (single Merchant role), the gate, route guards, logout back-stack clearing, and duplicate-submit protection (busy guard plus `clientId` idempotency).
- Added an inactivity session timeout (NFR-04.4). The default is 30 min per AMB-17, injectable via `HishabApp.sessionTimeout`. On expiry the app clears pushed routes and shows a message on Login.
- Fixed 2 stale widget-test expectations. Added a logout back-stack assertion, session-timeout test, and transaction confirmation repeat-submit guard/test. `flutter analyze` is clean; `flutter test` passes 34/34 (fakes only).
- No API is connected: the backend has only `GET /health`. Sync upload/retry, OCR, STT, insights and forecasts are blocked on the backend. Full SRS traceability: `part06_integration_report.md`.
- No dependencies were added. SQLite repository tests still need `sqflite_common_ffi` (dev-only) or device integration tests, pending approval.

## Part 08 log
- Backend: 18-table schema (Alembic 0001) and 56 endpoints under `/api/v1`. Covers auth with server-side sessions, shop, customers, suppliers, inventory, transactions (cancel/correct), payments, dues, reports, notifications, sync, voice, OCR and insights. Docs: `docs/api/api_reference.md`, `docs/database/schema.md`, ADR-009.
- AI runs locally: faster-whisper STT, Tesseract OCR, and rule-based extraction and insights. AI never writes financial records.
- Flutter: API mode via `--dart-define=API_BASE_URL`; SQLite schema v3 adds a sync outbox with full operation payloads.
- Tests: backend pytest 31 passed + 1 real-Tesseract test passed; Flutter analyze clean and tests pass; Flutter-to-live-backend contract test passed.
- Not verified: live PostgreSQL, Bangla speech accuracy, real invoice photos, the SQLite outbox and migration.

## Global UI/UX pass (2026-12-02)
- Design tokens (colour, spacing, radius, icon size, motion, breakpoints) and a full Material 3 theme: fade/slide page transitions, nav bar and rail, buttons, cards, chips, snackbars, Bangla font fallback. See `docs/ui/design_system.md`.
- Responsive shell: bottom `NavigationBar` below 840 dp; `NavigationRail` from 840 dp, extended from 1200 dp. Content width is capped on wide screens.
- Dashboard redesigned: today's sales summary, quick-action tiles, grouped fixed-height stat cards with count-up, low-stock card. "More" menu grouped into 3 sections.
- Motion: staggered `FadeSlideIn`, `AnimatedNumberText`, tab cross-fade, voice listening and processing animation. All respect reduced motion; controllers are disposed and the voice loop runs only while listening.
- Lists show readable dates and plain-language sync states; transaction rows have kind icons; customer rows have avatars; the missing icon-button tooltip was added.
- Verified with `flutter analyze` (clean), `flutter test` (all passed) and `test/ui_snapshot_test.dart` renders at 390×844, 1024×768 and 1440×900.

## Phase 3: Customer panel (2026-12-03)
- Backend: `users.role` (owner | customer) and phone verification (Alembic 0002, additive). Owner-only guard on shop/business routes. Read-only `/customer/shops/...` endpoints; records are linked by verified mobile = `customers.phone`.
- Flutter (`lib/features/customer_portal/`): registration account type, phone verification gate, Customer shell (Home with due card and shop switcher, Purchases with date range and detail, Ledger/Payments, Profile with language and logout). Loading, empty, error and retry states on every screen. Online payment shown disabled ("coming soon").
- Verified: backend pytest 34 passed, 1 skipped; `flutter analyze` clean; `flutter test` 44 passed, 4 skipped; customer snapshots at 360×640, 390×844, 1024×768, 1440×900 reviewed.
- Open: SMS provider (Q-05); one account cannot be both owner and customer; Customer needs the backend (no offline cache); Merchant role still not assignable.

## Open items
- Stakeholder questions Q-01..Q-14 (`docs/requirements/ambiguity_and_gap_report.md` §4 & §6.3).

## Part 01 Architecture & Role Alignment Audit (2026-12-03)
- Inspected full repository, `docs/SRS.pdf`, Alembic `0001..0004`, backend FastAPI routers/services/tests (`pytest`: 52 passed, 1 skipped), and Flutter app modules.
- Documented missing `docs/requirements/srs_amendment_roles.md` (`AR-*` user-requested additions), updated `role_analysis_and_access_control.md` (granular permissions + Account/Shop model + onboarding workflows), created `srs_traceability_matrix.md`, updated `ambiguity_and_gap_report.md` (`RISK-01..08`, `AMB-29..36`, `Q-08..14`), updated `panel_architecture.md` (6-category screen inventory), updated `api_reference.md`, `schema.md`, `architecture_overview.md`, `ADR-010`, and the 10-part `implementation_roadmap.md` with portal acceptance criteria.
- No UI or backend features implemented in this analysis phase.

## Role alignment: Amendment A1 (2026-12-03)
- SRS amendment and change log: `docs/requirements/srs_amendment_roles.md` (AR-REG-01, AR-WORK-01..06, AR-PERM-01, AR-ADM-01..06). The original SRS is unchanged.
- Backend:
  - Migration 0004 renames role `merchant` to `worker` and adds shop status, member status and member permissions. Existing data is kept and backfilled.
  - Workers are invited with a one-time code and set their own password.
  - Ten permissions are enforced on REST and sync.
  - The admin API is under `/admin/*`, and admins come only from `python -m app.cli create-admin`.
- Flutter:
  - Worker home and a permission-aware menu and actions.
  - Owner worker management with invite code, permissions, access toggle and removal.
  - Accept-invite screen.
  - Admin portal: overview, users, shops and audit log.
- Verified:
  - Backend pytest: 52 passed, 1 skipped.
  - `flutter analyze` clean.
  - `flutter test`: 65 passed, 8 skipped.
  - UI snapshots render.
- Open: AR-GAP-01..08 in the amendment.
