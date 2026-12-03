# Part 06 — Integration, API Readiness and Testing Report

Date: 2026-12-02. Scope: Flutter app in `frontend/flutter_app`. Part 06 only; deployment is excluded.

## 1. Overall status

The local-first frontend flows are implemented and covered by Flutter unit/widget tests against injected fakes. A physical-device or emulator integration run was not performed. **No feature is connected to a server.**

- The backend exposes only `GET /health`. The Flutter app has no HTTP client.
- Authentication and shop profiles use in-memory mock repositories (`MockAuthRepository`, `MockShopRepository`).
- Voice parsing, OCR, insights and cash-flow forecasts use demonstration data sources, and the UI labels them as demonstrations.
- Tests are unit and widget tests against injected fakes. No test runs against a real backend, and no test runs against the real SQLite database.

Frontend completion: high for local workflows. Backend completion: not started (Stage 6 backend work is still outstanding).

## 2. Roles and panels

The Part 01 role model is kept unchanged.

- There is one authenticated role, Merchant. Shop Owner and Merchant are the same role.
- Customers and suppliers are records that the merchant manages. They do not log in.
- AI is a system component, not a login role.
- No Customer panel and no Admin panel exist, because the SRS does not specify them (Q-02, Q-03).

## 3. Navigation and session

| Check | Result | Evidence |
|---|---|---|
| Gate: no session → Login; no shop → Shop setup; otherwise the 5-tab shell | Pass | `register → shop setup → shell` |
| Direct navigation to a protected route without a session | Falls back to Login | `protected route without session falls back to login` |
| Logout clears the session and the back stack | Pass. `canPop()` is false after logout | `settings: switch to English, then log out` |
| Inactivity timeout (NFR-04.4) | **Added in Part 06.** 30 min by default (AMB-17), injectable through `HishabApp.sessionTimeout` | `inactivity timeout ends the session and drops protected routes` |
| Session persistence across restarts | Not implemented. No secure storage, and no token exists yet | — |

Route protection is client-side only. The backend must enforce the same rules when it exists.

## 4. Cross-panel workflows (local)

| Workflow | Status | Notes |
|---|---|---|
| Customer record → sale → ledger → payment → due | Works locally | Ledger rows are written only after confirmation (widget test with a fake repository) |
| Manual transaction: validation, paid/due, confirmation, history | Works locally | Amounts are integer paisa. Walk-in credit and overpayment are rejected (unit test). Only one product line per transaction |
| Duplicate submission | UI guard covered; repository idempotency not integration-tested | The confirm action is guarded while busy, and local SQLite returns an existing transaction for a repeated `clientId`; the repository behavior has no SQLite integration test yet |
| Voice: review → edit → confirm | Works in the UI with **simulated** data | Missing fields, low confidence and unknown entities are blocked or flagged (widget tests). No audio is captured |
| Inventory: stock is derived from movements; adjustment needs a reason | Works locally | No automated test against the SQLite logic |
| Invoice OCR: pick image → verify → confirm → purchase and stock | Works in the UI with **simulated** extraction | Inventory changes only after confirmation (`saves once on confirm`) |
| Supplier purchases, payments, outstanding | Works locally | FR-PAY-04 interpretation: see §7 |
| Owner finance: dashboard, P&L, reports | Works locally | Uses shared calculators (unit tests) |
| Insights and alerts | Demonstration data, clearly labelled | Low-stock, due and supplier reminders are generated from local records |

## 5. API readiness

- Integration boundaries already exist as interfaces: `AuthRepository`, `ShopRepository`, `MerchantOperationsRepository`, `VoiceTransactionDataSource`, `InvoiceOcrDataSource`, `InsightDataSource`, `CashFlowForecastDataSource`.
- No endpoints were invented. The backend team must define the following contracts: auth and session tokens; shop CRUD; customer, supplier, product, transaction, payment and ledger sync; voice-to-JSON; OCR extraction; insights; forecasts; backup status.
- The app contains no API URL, secret or credential.

## 6. Offline and sync

- FR-SYNC-01/02: confirmed records are written locally with a client UUID and a `PENDING` sync record. The data survives a restart (SQLite).
- FR-SYNC-03/04: **Blocked.** No server exists, so no upload, retry or server-side duplicate check exists. The sync screen shows only the pending count.
- FR-SYNC-05: **Requires Clarification** (Q-06 / AMB-15). The current voice path does not record audio.

## 7. Ambiguities found during Part 06

- **FR-PAY-04 (AMB-02):** the title says "Supplier Due Update", but the text says "customer's outstanding due". The current code reduces whichever balance the payment is recorded against: customer due for receipts, supplier outstanding for supplier payments. That satisfies both readings. The stakeholder has still not confirmed which one is meant. **Requires Clarification.**
- **NFR-04.4 (AMB-17):** the SRS gives no timeout value. The code applies the documented working assumption of 30 minutes. Please confirm the value.

## 8. SRS traceability

Status key: Completed / Partially Completed / Not Implemented / Blocked / Requires Clarification. A requirement is not marked Completed when it needs server behaviour that does not exist yet.

Tests key: **W** = widget test with a fake repository, **U** = unit test, **—** = no automated test.

| ID | Requirement | Role | Panel / workflow | Status | Tests | Backend dependency | Outstanding issue |
|---|---|---|---|---|---|---|---|
| FR-AUTH-01 | Registration | Merchant | Auth | Partially Completed | W, U | Auth API | Mock repository only |
| FR-AUTH-02 | Login | Merchant | Auth | Partially Completed | W | Auth API, `last_login` | Mock; `is_active` and `last_login` are not enforced |
| FR-AUTH-03 | Password reset | Merchant | Auth | Requires Clarification | W | Reset API | Channel undecided (Q-05); mock code 123456 |
| FR-AUTH-04 | Logout | Merchant | Settings | Partially Completed | W | Server session invalidation | Clears client state only |
| FR-SHOP-01 | Shop creation | Merchant | Shop | Partially Completed | W | Shop API | Mock; logo upload deferred |
| FR-SHOP-02 | Shop update | Merchant | Shop | Partially Completed | — | Shop API | Mock |
| FR-CUST-01 | Customer registration | Merchant | Customers | Partially Completed | — | Sync API | Local only |
| FR-CUST-02 | Customer management | Merchant | Customers | Partially Completed | — | Sync API | Local only |
| FR-CUST-03 | Customer transaction history | Merchant | Customers | Partially Completed | — | Sync API | Local only |
| FR-CUST-04 | Customer due and ledger | Merchant | Customers | Partially Completed | W | Sync API | No SQLite ledger test |
| FR-TRANS-01 | Voice entry | Merchant / AI | Voice | Partially Completed | W | STT + parsing API | Simulated; no microphone |
| FR-TRANS-02 | Manual entry | Merchant | Transactions | Partially Completed | W, U | Sync API | One product line per transaction |
| FR-TRANS-03 | Confirmation | Merchant | Transactions | Partially Completed | W | Sync API | Local write only |
| FR-TRANS-04 | History | Merchant | Transactions | Partially Completed | — | Sync API | Local only |
| FR-TRANS-05 | Correction | Merchant | Transactions | Not Implemented | — | — | Deferred since Part 03 |
| FR-TRANS-06 | Voice error handling | Merchant / AI | Voice | Partially Completed | W | STT API | Simulated errors only |
| FR-INV-01 | Product management | Merchant | Inventory | Partially Completed | — | Sync API | Local only |
| FR-INV-02 | Inventory (derived stock) | System | Inventory | Partially Completed | — | Sync API | No SQLite stock test |
| FR-INV-03 | Low-stock alert | Merchant | Inventory, Dashboard | Partially Completed | W, U | — | Local |
| FR-INV-04 | Dead stock | Merchant | Inventory, Reports | Partially Completed | — | — | Local calculation only |
| FR-INV-05 | Stock adjustment | Merchant | Inventory | Partially Completed | — | Sync API | Reason required; no test |
| FR-INV-06 | Price history | Merchant | Inventory | Partially Completed | U | Sync API | Local |
| FR-OCR-01 | Invoice capture | Merchant | Invoices | Partially Completed | W | — | Camera/gallery work; type validated |
| FR-OCR-02 | Extraction | AI | Invoices | Blocked | W (simulated) | OCR API | No OCR service |
| FR-OCR-03 | Verification | Merchant | Invoices | Partially Completed | W | Sync API | Verified against simulated data only |
| FR-SUP-01 | Supplier management | Merchant | Suppliers | Partially Completed | — | Sync API | Local only |
| FR-SUP-02 | Supplier history | Merchant | Suppliers | Partially Completed | — | Sync API | Local only |
| FR-SUP-03 | Supplier outstanding | Merchant | Suppliers | Partially Completed | — | Sync API | No due dates (Q-04) |
| FR-SUP-04 | Supplier ledger | Merchant | Suppliers | Partially Completed | — | Sync API | Local only |
| FR-PAY-01 | Customer payment | Merchant | Payments | Partially Completed | — | Sync API | Local only |
| FR-PAY-02 | Customer due update | System | Payments | Partially Completed | — | Sync API | No SQLite test |
| FR-PAY-03 | Supplier payment | Merchant | Payments | Partially Completed | — | Sync API | Local only |
| FR-PAY-04 | Supplier due update | System | Payments | Requires Clarification | — | Sync API | AMB-02 (§7) |
| FR-PAY-05 | Payment history | Merchant | Payments | Partially Completed | — | Sync API | Local only |
| FR-PAY-06 | Payment confirmation | Merchant | Payments | Partially Completed | — | — | Confirmation dialog exists; no test |
| FR-PAY-07 | Due adjustment | Merchant | Payments | Partially Completed | — | Sync API | Reason and history are stored locally |
| FR-FIN-01 | Cash-flow dashboard | Merchant | Dashboard | Partially Completed | W, U | — | Legacy payments marked incomplete |
| FR-FIN-02 | Cash-flow prediction | AI | Finance | Blocked | W (labelled demo) | Forecast API | Demonstration data |
| FR-FIN-03 | Profit and loss | Merchant | Finance | Partially Completed | W, U | — | Local |
| FR-AI-01 | Business suggestions | AI | Insights | Blocked | W (labelled demo) | Insights API | Demonstration data |
| FR-AI-02 | Sales trends | AI | Insights | Blocked | W (labelled demo) | Insights API | Demonstration data |
| FR-AI-03 | Alerts and recommendations | AI | Insights, Notifications | Blocked | W (labelled demo) | Insights API | Not linked to the notification centre |
| FR-AI-04 | Recommendation explanation | AI | Insights | Blocked | — | Insights API | Demonstration data |
| FR-NOTIF-01 | Low-stock notification | Merchant | Notifications | Partially Completed | U | Push service | In-app only |
| FR-NOTIF-02 | Customer due reminder | Merchant | Notifications | Partially Completed | — | Push service | In-app only |
| FR-NOTIF-03 | Supplier payment reminder | Merchant | Notifications | Requires Clarification | — | Push service | Shows outstanding balance; no due dates (Q-04) |
| FR-NOTIF-04 | Business alert notification | Merchant | Notifications | Blocked | — | Insights API | Depends on FR-AI-03 |
| FR-REPORT-01 | Sales reports | Merchant | Reports | Partially Completed | U | — | Local |
| FR-REPORT-02 | Expense and purchase reports | Merchant | Reports | Partially Completed | U | — | Local |
| FR-REPORT-03 | Inventory reports | Merchant | Reports | Partially Completed | — | — | Local |
| FR-REPORT-04 | Customer due reports | Merchant | Reports | Partially Completed | — | — | Local |
| FR-REPORT-05 | Supplier outstanding reports | Merchant | Reports | Partially Completed | — | — | Local |
| FR-REPORT-06 | Business analytics | Merchant | Reports | Partially Completed | — | — | Local summaries only |
| FR-SYNC-01 | Offline transactions | Merchant | Cross-cutting | Partially Completed | W | — | Works offline because everything is local |
| FR-SYNC-02 | Local storage | System | — | Partially Completed | — | — | No SQLite integration test |
| FR-SYNC-03 | Synchronization | System | Sync | Blocked | — | Sync API | No server |
| FR-SYNC-04 | Sync consistency | System | Sync | Blocked | — | Sync API | Client idempotency exists; server side missing |
| FR-SYNC-05 | Offline voice storage | Merchant / System | Voice, Sync | Requires Clarification | — | STT API | Q-06 / AMB-15 |
| FR-SEC-01 | Data persistence | System | — | Blocked | — | PostgreSQL | Device SQLite only |
| FR-SEC-02 | Data backup | System | Data | Blocked | — | Backup service | Status screen honestly shows "unavailable" |

Summary: 0 Completed, 44 Partially Completed, 1 Not Implemented, 11 Blocked, 4 Requires Clarification (60 FRs).

## 9. Tests run (2026-12-02)

- `flutter analyze`: no issues.
- `flutter test`: 34/34 passed (unit + widget, all against fakes).
- Not run: integration tests on a device, and tests against SQLite or a backend.
- Earlier runs showed timing-sensitive widget-test failures under machine load. The tests now pass, but device-level behavior and SQLite persistence remain unverified.

## 10. Remaining work

1. Backend: auth/session API, data sync API with client-UUID idempotency, OCR, STT/parsing, insights, forecast, backup.
2. Flutter: HTTP client and remote repositories behind the existing interfaces; secure session storage; sync upload and retry.
3. Tests: SQLite repository tests. These need a host SQLite driver (`sqflite_common_ffi`, dev-only) or device integration tests. Not added, because adding a dependency needs approval.
4. Stakeholder answers: Q-01..Q-07, AMB-02 (FR-PAY-04), AMB-17 timeout value.
