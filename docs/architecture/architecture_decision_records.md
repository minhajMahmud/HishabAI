# Architecture Decision Records

## ADR-001: Monorepo with four top-level runtime areas
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** SRS requires Flutter client, FastAPI backend, PostgreSQL, local AI processing, offline sync.
- **Decision:** One repo: `frontend/flutter_app`, `backend/app`, `ai_services`, `database`, plus `docs`. Flutter uses feature-first clean architecture (data/domain/presentation).
- **Consequences:** Clear ownership boundaries; frontend never touches DB; AI never commits financial data.

## ADR-002: Flutter app scaffolded with `flutter create`
- **Date:** 2026-12-02
- **Status:** Accepted
- **Decision:** Package `hishab_ai`, org `com.hishabai`, all six platform runners kept. Counter demo replaced by `main.dart` + `app.dart` (`HishabApp`).

## ADR-003: Merchant and Shop Owner are one role; single Merchant Panel
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** The SRS uses "merchant" in every FR and "shop owner" in purpose/persona text. Shop has one `owner_user_id`. No staff, permission or membership model exists. §1.7.8 excludes enterprise multi-business.
- **Decision:** One human role (Merchant). Owner-level screens (shop profile, finance, reports, data) form a section of the Merchant Panel. No role enum. Authorization = shop ownership.
- **Consequences:** No duplicate panels. If a later SRS adds staff/admin, introduce a role field and route guards then.

## ADR-004: AI is a system service, not a user role
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** The SRS describes AI as processing services (STT, OCR, LLM extraction, advisory) with mandatory human confirmation.
- **Decision:** AI logic stays in `ai_services/`, called by the backend. AI screens (voice capture/review, OCR verification, insights, cash-flow estimate) live inside their owning Flutter features. AI never commits financial data.

## ADR-005: Implementation prompt sequence adjusted
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** The planned sequence had separate Customer, Merchant and Shop Owner panel prompts. The SRS defines no customer user (GAP-01), and Shop Owner = Merchant (ADR-003).
- **Decision:** Keep seven prompts, re-scoped: 02 shared foundation (design system, shell, auth, shop setup); 03 Merchant operations; 04 Merchant owner-level section; 05 AI interfaces; 06 integration & testing; 07 SRS audit & deployment. No Customer Panel is built until the SRS specifies one.

## ADR-006: Phase 02 foundation — zero new dependencies
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** `development_rules.md` requires a minimal dependency footprint. Flutter 3.50 ships Material as the `material_ui` package, which includes `GlobalMaterialLocalizations` (Bangla included). `gen-l10n` output imports `flutter_localizations`, whose `GlobalMaterialLocalizations` clashes with `material_ui`'s.
- **Decision:**
  - Localization: hand-written `core/localization/app_strings.dart`, bn/en pairs side by side, error texts keyed by SRS error ID. `MaterialApp` uses `material_ui`'s `GlobalMaterialLocalizations.delegates`. Revisit `gen-l10n` when it supports `material_ui`.
  - State: SDK `ChangeNotifier` / `ValueNotifier` + `ListenableBuilder`. Controllers live in `features/<f>/presentation/providers/`.
  - Dependency injection: constructor injection from `app.dart` (composition root). No service locator.
  - Navigation: SDK `Navigator`. `core/routing/app_router.dart` owns the gate (Login → Shop setup → Shell) and the named-route table with guards. Screens import only `core/routing/app_routes.dart` (route names), never the router.
  - Data: repository contracts in `domain/repositories`, `Mock*Repository` in `data/repositories` (in-memory, marked MOCK). P06 swaps in API implementations.
  - No local DB or secure storage yet. Session and language are in-memory. `sqflite` / `flutter_secure_storage` get added when P03 needs them.
- **Consequences:** `pubspec.yaml` unchanged. `app_router.dart` imports feature screens on purpose; it is the composition root. Voice is a centre `NavigationBar` destination instead of a docked FAB (simpler, same position).

## ADR-007: Native SQLite for Part 03 merchant operations
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** Part 03 requires durable offline records and atomic transactions spanning a transaction, its items, stock movements, ledger entries, and pending-sync queue. Flutter SDK has no SQLite persistence API, and in-memory repositories would not preserve operations across restarts.
- **Decision:** Add `sqflite` (`^2.4.6`) and use a shop-scoped SQLite repository for merchant operations. Keep ChangeNotifier state management and constructor injection from ADR-006. Open the database lazily and use SQLite transactions for related writes. Store money as integer paisa and derive balances/stock from ledger and movement records.
- **Platform scope:** Native Android, iOS, and macOS only. Windows, Linux, and Web are not supported by this repository implementation; add and validate platform-specific storage before enabling those targets.
- **Consequences:** Adds one runtime dependency and platform-specific persistence. The local outbox records pending operations, but server synchronization/retry remains in P06. Repository tests currently use injected fakes; SQLite integration coverage remains future work.

## ADR-008: Image picker and demo-only AI interaction boundaries
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** Part 05 requires invoice camera/gallery selection, voice transaction review, business insights, and cash-flow estimates, but this phase does not include OCR, microphone/STT, inference services, or backend integration.
- **Decision:** Add `image_picker` (`^1.2.4`) only for invoice image selection and declare the iOS camera/photo-library usage descriptions. Keep voice parsing, invoice extraction, insights, and forecasts behind injectable Flutter data-source boundaries that clearly return demonstration content. Every financial draft still passes through the existing explicit transaction confirmation before any write.
- **Offline voice:** Q-06 / AMB-15 remains unresolved. This phase does not record or persist audio and therefore makes no decision to queue audio for later parsing or require on-device parsing; the voice screen is a simulation until the product decision and P06 service are available.
- **Consequences:** Adds a picker dependency and iOS permission prompts; no model, backend, OCR engine, microphone capture, or financial write bypass is introduced. Demonstration insights and estimates must not be presented as derived from merchant records.

## ADR-009: Backend implementation choices (Part 08)
- **Date:** 2026-12-02
- **Status:** Accepted
- **Context:** Part 08 builds the FastAPI backend, local AI services and Flutter integration. The development rules require minimal dependencies.
- **Decision:**
  - **Standard library over packages.** JWT (HS256) and password hashing (`hashlib.scrypt`) use the Python standard library. Considered: PyJWT and passlib/bcrypt; not needed for one algorithm each.
  - **New Python packages.** `python-multipart` is required by FastAPI for invoice and audio uploads; there is no stdlib alternative inside FastAPI. `faster-whisper` provides local Bangla speech-to-text (the stakeholder chose local models). Considered: `openai-whisper`, which needs PyTorch (several GB). Test-only: `pytest`, `httpx` (needed by FastAPI's TestClient).
  - **System tools, not Python packages.** OCR calls the `tesseract` binary (with `ben`+`eng` data) via subprocess; considered `pytesseract`, which only wraps the same call. Audio is decoded with the `ffmpeg` binary, because faster-whisper's PyAV decoder fails with PyAV ≥ 15.
  - **Text-to-JSON extraction and insights are rule-based** (`ai_services/transaction_parser`, `ai_services/business_intelligence`). No local LLM is downloaded. Results are deterministic: missing values are reported, never invented.
  - **Sessions.** A server-side session table backs each token pair, so logout, password reset and the 30-minute inactivity limit (NFR-04.4, AMB-17) take effect immediately. Refresh tokens rotate on use.
  - **Sync.** Flutter keeps an outbox of operations, each carrying its full payload (schema v3). The server replays them through the same services as the online API. Each operation is idempotent by its op id plus the client UUID of the record it creates.
  - **Flutter networking** uses `dart:io` `HttpClient`; no `http` or `dio` package.
- **Consequences:** Two runtime Python packages plus two system binaries (tesseract, ffmpeg) must exist on the server. Whisper weights (~0.5 GB for `small`) download on first use. Rate limiting is per process (in-memory). Flutter tokens live only in memory, so a restart requires a new login (no secure-storage package was added).

## ADR-010: Multi-Portal Role Architecture, Granular RBAC & Single-Shop Scope
- **Date:** 2026-12-03
- **Status:** Proposed (Part 01 Architecture Alignment)
- **Context:** Post-Draft-1 product scope adds Shop Worker and Platform Admin roles alongside the unified Merchant/Shop Owner role (amending ADR-003), while a Phase 3 Customer Portal prototype exists despite SRS Draft-1 and Part 01 §2.E excluding Customer logins unless explicitly required. Existing migrations `0003..0004` implemented 10 coarse worker permissions and left `GET` read endpoints unchecked for workers.
- **Decision:**
  - Supersede ADR-003's single-role assumption with four distinct server-enforced account roles: `owner` (Merchant = Shop Owner, unified identity), `worker` (invited shop staff), `admin` (CLI-provisioned platform operator with zero routine shop financial access), and conditional `customer` (pending `Q-08` ratification or disablement).
  - Keep **single-shop ownership (`shops.owner_user_id` unique) and single-shop worker membership (`shop_members.user_id` unique)** for v1 (preserving §1.7.8 out-of-scope boundary).
  - Standardize on **granular action-level permissions** (`transaction.view/create/edit/delete`, `customer.view/create/edit`, `inventory.view/manage`, `purchase.manage`, `payment.record`, `report.view`, `finance.view`, `worker.manage`, `shop.settings.manage`, plus `expense.manage`, `voice.use`, `ocr.use`, `ai.insights.view`, `supplier.view/manage`, `notification.view`, `due.adjust`) enforced on **every backend REST read/write endpoint and sync operation**.
  - Require pull/delta sync alongside push sync before multi-device Owner + Worker usage is declared production-ready.
- **Consequences:** Existing `shop_members.permissions` coarse strings must be migrated deterministically in Part 09. No new architectural rewrite or directory replacement is required; all work extends the existing FastAPI + Flutter modules.

## ADR-011: `package:http` for the Flutter API client
- **Status:** Accepted
- **Context:** `ApiClient` used `dart:io` `HttpClient`, which throws `Unsupported operation: Platform._version` in the browser. In a Flutter web build with `API_BASE_URL` set, registration and login therefore never reached the backend.
- **Decision:** Build `ApiClient` on `package:http` (`http.Client`), which uses `dart:io` on devices and XHR in the browser. The package was already in `pubspec.lock` as a transitive dependency at 1.6.0; it is now a direct dependency at the same version, with no new download or upgrade.
- **Consequences:** The public `ApiClient` API is unchanged apart from the optional injected client type (`http.Client` instead of `HttpClient`). Network, TLS and CORS failures all map to `ERR-SYNC-002`. `upload()` still takes a `dart:io` `File`, so invoice and voice uploads stay device-only. The local SQLite store (`sqflite`) still has no web implementation.

## ADR-012: `file_picker` for PDF and file selection in the Flutter app
- **Status:** Accepted (owner approved, 2026-12-22)
- **Context:** Invoices often arrive as PDFs (WhatsApp, email). `image_picker` only returns photos, and the server already reads native and scanned PDFs.
- **Decision:** Add `file_picker` (^13.6.3) and use `FilePicker.pickFile(type: custom, allowedExtensions: pdf/jpg/jpeg/png/webp)` on the invoice capture screen; the picked file's `XFile` goes through the existing type and 10 MB checks. Considered: platform channels per OS (more code), drag-and-drop on web only (no mobile).
- **Consequences:** New direct dependency plus its platform packages (`file_picker_*`, `win32`, `dbus`, `xml`, `petitparser`, `ffi_leak_tracker`) in `pubspec.lock`; no existing package was upgraded.
