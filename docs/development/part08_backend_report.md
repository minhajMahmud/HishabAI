# Part 08: Backend, Database, API and AI Services Report

Date: 2026-12-02. Scope: `backend/`, `ai_services/`, `database/migrations/`, plus Flutter integration for auth, shop, sync, OCR, insights and the cash-flow forecast.

## 1. What existed before
- **Backend:** a FastAPI skeleton with only `GET /health`. The package folders and `requirements.txt` existed, but there were no models, migrations or tests.
- **AI services:** empty `ai_services/*` packages.
- **Flutter:** local-first SQLite store, mock auth and shop repositories, and demo AI data sources.
- **Flutter sync queue (v2):** stored one row per entity and overwrote earlier rows. Stock and due adjustments were therefore lost from the queue, and it could not be replayed.

## 2. Reused and followed
- **Structure:** the planned layout (`app/{api,config,core,database,models,schemas,services,integrations,middleware}`) and the stack already in `requirements.txt` (FastAPI, SQLAlchemy, Alembic, psycopg, pydantic-settings).
- **Business rules mirrored from the Flutter repository and calculators:**
  - money in integer paisa;
  - stock derived from movements;
  - an expense must be paid in full, a credit sale needs a customer, and a purchase needs a supplier;
  - the 21-day dead-stock rule;
  - CASH-only cash figures;
  - P&L uses the cost in effect at the time of each sale.
- **Error IDs:** taken from the SRS error matrix and the Flutter `AppStrings` messages.
- **Flutter boundaries:** the existing interfaces (`AuthRepository`, `ShopRepository`, the AI data sources) received API implementations. The screens and the confirmation workflow are unchanged.

## 3. Database
- **Tables:** 18, in Alembic revision `0001`. Details are in `docs/database/schema.md`.
- **Constraints:** foreign keys with `RESTRICT`, check constraints on amounts, per-shop unique indexes (product name; customer and supplier mobile), and partial indexes.
- **Duplicate tables avoided:** expenses are `transactions.kind = 'expense'`. There are no role tables (single merchant role, ADR-003).
- **Migration checks:**
  - Upgrade → downgrade → upgrade was verified on SQLite.
  - The PostgreSQL DDL was rendered offline (`--sql`), including the partial unique index.
  - **The migration has not been run against a live PostgreSQL server.**

## 4. APIs
- **Coverage:** 56 endpoints under `/api/v1` plus `/health`, documented in `docs/api/api_reference.md` with method, auth, request, response, errors and SRS mapping.
- **Areas:** auth (register, login, refresh, logout, me, password reset); shop; customers and suppliers (CRUD, search, history, ledger, payments); products (CRUD, categories, units, movements, price history, stock adjustments); transactions (create, list and filter, detail, cancel, correct); payments and due adjustments; dashboard, P&L and 7 report types; voice; invoices (OCR, confirm, reject); insights; cash-flow forecast; notifications; sync operations and status.

## 5. AI and OCR (local, ADR-009)
| Capability | Implementation | Verified |
|---|---|---|
| Bangla speech-to-text | `faster-whisper` `small`, GPU with CPU fallback; audio decoded by system `ffmpeg` | The model downloads and runs; silence returns an empty transcript, mapped to ERR-VOICE-002. **Bangla recognition accuracy is NOT verified: there is no Bangla speech sample.** |
| Transcript → JSON | Rule-based Bangla, Banglish and English parser. Matches names only against the shop's own customers and products, and never invents values | Unit and API tests on Bangla and Banglish samples (sale with partial payment, expense, purchase with due) |
| Invoice OCR | System `tesseract` (ben+eng) plus rule-based field extraction | Real Tesseract read a rendered mixed Bangla/English invoice: all fields correct, confidence 0.95. **Not tested on real photographed or scanned invoices.** |
| Insights and forecast | Deterministic rules over the shop's confirmed records. Estimates are flagged `is_estimate`; insufficient data returns ERR-AI-002 / ERR-FIN-004 | API tests in Bangla and English |

Safety measures:
- No AI endpoint writes financial data. Voice returns a draft; the client must `POST /transactions`.
- OCR purchases are created only by `POST /invoices/{id}/confirm`, using the fields the merchant corrected.
- If a model is unavailable or times out, the API returns an explicit 503 (ERR-VOICE-003 or ERR-OCR-005), never a fabricated result.
- Every AI call is logged in `ai_processing_records`.

## 6. Authentication and security
- **Credentials:** scrypt password hashing. HS256 access tokens bound to a server-side session. Refresh tokens are stored hashed and rotate on use.
- **Session ending:** logout, password reset and 30 minutes of inactivity revoke the session on the server.
- **Shop isolation:** the shop is resolved from the session for every query. A foreign record ID returns `403 ERR-SEC-004`; tested for read, write, payment and ID takeover.
- **Rate limits:** login, register and password reset are rate-limited. This is in-process, so it is not shared between workers.
- **Uploads:** checked by content (magic bytes) and size, and stored under server-chosen names with mode 0600. Audio is deleted right after processing.
- **Responses and errors:** errors never include stack traces. In production, docs are disabled, HTTPS is enforced behind a proxy, and HSTS and nosniff headers are set. Every route uses ORM-parameterized queries.
- **Secrets:** none in source. The app refuses to start without a JWT secret of at least 32 characters.
- **Password reset delivery:** blocked on Q-05 (SMS or email). In development the code goes to the server log only; in production the request returns 503.

## 7. Flutter integration
- **API mode:** enabled with `--dart-define=API_BASE_URL=...`. Without it the app behaves exactly as before (mocks and demos), and all existing tests pass unchanged.
- **New code:**
  - `ApiClient` on `dart:io`, with refresh on 401 and a forced logout when the server ends the session;
  - `ApiAuthRepository` and `ApiShopRepository`;
  - `SyncService`;
  - `ApiInsightDataSource`, `ApiCashFlowForecastDataSource` and `ApiInvoiceOcrDataSource`.
- **Screen changes:** the demonstration notices appear only for demo sources. API error IDs (for example ERR-AI-002) are shown to the user. The sync screen has a "Sync now" action. The shop gate shows a retry when the shop fails to load.
- **SQLite schema v3:** adds a `sync_outbox` holding the full payload of each operation. The migration rebuilds the outbox from all local records, since none were ever uploaded. The old `sync_queue` table is left in place.
- **Contract test:** `test/integration/backend_contract_test.dart` ran against a live local server. It covered register, a failed login, login, shop create and find, sync of customer/product/sale plus a replay, insights, real OCR upload, and logout. All requests reached the backend.

## 8. Offline synchronization
- **Server:** replays operations in client order through the same services as the online API. Each operation commits on its own. Operations are idempotent by op id plus payload hash, and by record UUID. A FAILED result is labelled retryable or not.
- **Client:** syncs on login and on demand, oldest operation first, and stops at the first retryable failure.
- **Not implemented:** automatic background sync on reconnect (there is no connectivity package).
- **Not tested:** the v3 SQLite migration and the outbox code. Testing them needs `sqflite_common_ffi` (a dev dependency that was not approved) or a device integration test.

## 9. Tests (actual results, 2026-12-02)
| Suite | Result |
|---|---|
| Backend pytest (in-memory SQLite) | **31 passed, 1 skipped** (the model test, which is run separately) |
| Backend model test (`RUN_MODEL_TESTS=1`, real Tesseract) | **1 passed** |
| Flutter `flutter analyze` | No issues |
| Flutter `flutter test` | All passed (the backend contract test is skipped unless `HISHAB_API_URL` is set) |
| Flutter ↔ live backend contract test | **Passed** (local uvicorn, SQLite file database, real Tesseract) |
| Whisper | Model load and run verified on silence only |

The pytest suite covers:
- auth: validation, duplicates, uniform login failure, token forgery, logout, refresh rotation, idle expiry, reset flow, rate limit;
- shop;
- customer and supplier rules;
- product rules and derived stock;
- sales (credit, idempotent, conflict), invalid sales with no side effects, purchases with price history and supplier balance;
- payments and due adjustments;
- cancel and correct;
- expenses;
- consistency between dashboard, reports and P&L;
- shop isolation;
- sync (order, replay, retry, invalid operations, op-id reuse);
- voice drafts;
- OCR validation, confirmation and rejection;
- insights and notifications.

**Not tested:** PostgreSQL itself, concurrent requests and row locks, real Bangla audio, real invoice photos, and an Android device build.

## 10. Remaining mock or demo workflows
- **Voice capture in Flutter:** still a simulation. Recording audio needs a microphone package (for example `record`), which needs approval. The backend voice API is ready.
- **Without `API_BASE_URL`:** auth, shop and the AI screens use the existing mocks and demos, as designed for development.

## 11. SRS status (backend + integration)
| Group | Status | Notes |
|---|---|---|
| FR-AUTH-01/02/04 | Completed (backend); Partially Completed overall | Flutter tokens are in memory only (no secure storage) |
| FR-AUTH-03 | Blocked | Reset works, but delivery needs a channel decision (Q-05) |
| FR-SHOP-01/02 | Completed (backend) | Logo upload not implemented |
| FR-CUST, FR-SUP | Completed (backend) | ERR-SUP-006 interpreted as "same mobile number" (documented) |
| FR-TRANS-02/03/04 | Completed (backend) | |
| FR-TRANS-05 | Completed (backend); Not Implemented in Flutter | Correction API only |
| FR-TRANS-01/06 | Partially Completed | Backend pipeline done; Bangla STT accuracy unverified; Flutter capture blocked on a dependency |
| FR-INV-01..06 | Completed (backend) | |
| FR-OCR-01..03 | Partially Completed | Works end to end; accuracy on real invoices unverified. The Flutter path confirms purchases locally and syncs them; the server invoice record stays `EXTRACTED` |
| FR-PAY-01..03, 05..07 | Completed (backend) | |
| FR-PAY-04 | Requires Clarification | AMB-02; current behaviour satisfies both readings |
| FR-FIN-01/03 | Completed (backend) | |
| FR-FIN-02 | Partially Completed | Rule-based estimate, labelled as such |
| FR-AI-01..04 | Partially Completed | Rule-based insights from real data with explanations; no ML model |
| FR-NOTIF-01/02/04 | Partially Completed | In-app only; no push |
| FR-NOTIF-03 | Requires Clarification | No due dates (Q-04) |
| FR-REPORT-01..06 | Completed (backend) | The Flutter reports still use local data, by the local-first design |
| FR-SYNC-01..04 | Partially Completed | Server complete and tested; client outbox and migration untested; no automatic reconnect sync |
| FR-SYNC-05 | Requires Clarification | Q-06; the server can process audio uploaded later, but no offline audio queue exists |
| FR-SEC-01 | Partially Completed | PostgreSQL schema ready; not run against a live PostgreSQL |
| FR-SEC-02 | Partially Completed | `scripts/backup_db.sh` (pg_dump with retention); not scheduled or tested |

## 12. Dependencies added
- **Python runtime:** `python-multipart`, `faster-whisper` (pulls in ctranslate2, PyAV, tokenizers, huggingface-hub).
- **Python dev:** `pytest`, `httpx`.
- **System:** `tesseract-ocr` with `ben`, and `ffmpeg` (both already present on this machine).
- **Flutter:** none.
- Rationale and alternatives: ADR-009. Versions are not pinned, following the existing unpinned `requirements.txt` convention; a lock file or constraints file is recommended before release.

## 13. Git status
- The project folder is **not a Git repository**, so `git status` and diffs are not available.
- Nothing was committed or pushed.
- Shared Flutter files that were changed: `app.dart`, `core/routing/app_router.dart`, `core/routing/home_shell.dart`, `core/localization/app_strings.dart`, the SQLite repository, three AI screens, the sync screen, `shop_controller.dart`, and `test/widget_test.dart` (fake data sources).
- `dart format` was run on the modified files, which also rewrapped some existing lines.

## 14. Remaining production tasks (not done; Part 08 excludes deployment)
- **Database:** provision PostgreSQL, run `alembic upgrade head` on it, and repeat the test suite against PostgreSQL.
- **Hosting:** TLS-terminating reverse proxy, a process manager, and a shared rate limiter (Redis or the proxy).
- **Password reset delivery:** choose and integrate SMS or email (Q-05).
- **Flutter:** add secure token storage, a microphone capture package and connectivity-triggered sync (each needs approval), plus tests for the SQLite outbox and v3 migration.
- **Operations:** schedule and test backups and restores; set up log retention and monitoring.
- **AI quality:** evaluate Whisper on real Bangla shop speech (consider `medium` on GPU) and OCR on real invoice photos.
