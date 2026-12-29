# HishabAI System Documentation

What the system is made of, what each portal does, and what changed in the December 2026 restructuring.

_Last updated: 2026-12-21. Written from the code on branch `Fatama-features`._

Related documents: [folder structure](project_structure.md), [architecture decisions](architecture_decision_records.md), [API reference](../api/api_reference.md), [database schema](../database/schema.md).

## 1. Overview

HishabAI is a digital khata for small shops in Bangladesh. A shop owner and their workers record sales, purchases, expenses, payments and stock, by typing, by voice, or (owner only) by scanning an invoice. Customers can see their own dues, and a platform admin manages accounts and shops. The app is in Bangla and English.

| Portal | Role in the backend | Who uses it |
|---|---|---|
| Shop owner | `owner` | Registers, creates one shop, has full access to it |
| Worker | `worker` | Invited by the owner, works in that one shop with the permissions the owner grants |
| Customer | `customer` | Sees what shops have recorded against their mobile number (read-only) |
| Admin | `admin` | Oversees accounts and shops; never sees shop finances |

All four portals are the same Flutter app. After login, `AppRouter.gate()` opens the portal that matches the role returned by the server.

## 2. Architecture

```text
Flutter app (web, Android, iOS, desktop)
  screens → controllers → local SQLite store + outbox
                              │  SyncService: upload outbox, download snapshot
                              ▼  HTTPS, JSON, JWT
FastAPI backend (/api/v1)
  api (routers, permission checks) → services (business rules) → models (SQLAlchemy)
        │                                                            │
        ▼                                                            ▼
  ai_services (speech, parser, OCR, insights)          PostgreSQL (SQLite for local development)
```

| Part | Technology | Responsibility |
|---|---|---|
| `frontend/flutter_app` | Flutter, `ChangeNotifier` controllers, `sqflite` | UI, offline storage, voice and camera input |
| `backend` | FastAPI, SQLAlchemy, Pydantic | Login, permissions, business rules, reports, sync |
| `ai_services` | Whisper / Google speech, Tesseract, optional Ollama | Turn speech and images into drafts; compute insights |
| `database` | Alembic | Schema migrations `0001` to `0007` |

### How an entry is saved

1. The user saves a sale, payment or other entry. The app writes it to the local database and to the outbox, so it works without internet.
2. The app uploads the outbox straight away to `POST /sync/operations`. If that fails, the entry stays queued and goes with the next entry, refresh or sign-in.
3. The server checks permissions and rules again, then applies each operation once. Repeated uploads do not create duplicates.
4. The app downloads `GET /sync/snapshot` (the last 90 days plus opening balances), so owner and worker devices see each other's entries.

Sync is automatic and has no page of its own. The user only sees it when something needs attention: a warning on the worker home if sync fails, and a warning at logout if entries have not been sent.

### Rules that hold everywhere

- **Shop isolation:** the server works out the shop from the signed-in user. A shop ID sent by the app is never trusted.
- **Money** is stored in paisa as whole numbers. Balances are the sum of ledger entries and stock is the sum of stock movements; neither is typed over.
- **History is kept:** transactions are cancelled or corrected, never deleted, and changes are written to the audit log.
- **AI only drafts:** nothing from voice or invoice scan is saved until a person confirms it.
- **Sessions:** access token plus rotating refresh token, with a 30-minute inactivity limit. The app keeps tokens in memory, so closing it signs the user out.

## 3. Shop owner portal

Navigation: **Home, Khata, Voice, Stock, More**. Invoice scan and notifications are in the header of the main pages. The sidebar or bottom bar stays usable from inner pages.

| Area | What it does |
|---|---|
| Home (dashboard) | Cash in hand, today's cash received, credit sales and expenses, customer dues, low-stock product with "Add stock", quick actions, latest insight, getting-started steps |
| Khata (customers) | Customer list with dues, add and edit, ledger, give credit, take payment, copy a due reminder, adjust a due (asks for the password again), deactivate |
| Voice | Speak or type an entry; the server returns a draft to review, edit and confirm. Covers sales, purchases, expenses, payments and stock changes |
| Stock | Products, categories, low and unsold stock, top product today, add product with photo, add stock, stock adjustment, price update |
| Invoice scan | Photograph or pick a supplier invoice, correct the text that was read, confirm to record the purchase |
| More: Shop | Shop profile; workers (invite, permissions, turn access off or on, remove, activity) |
| More: Business | Transactions (filter, details, cancel), invoice scan, suppliers, payment history |
| More: Analysis | Finance (profit and loss), reports, AI insights, cash-flow forecast, notifications |
| More: Account | Data and backup, settings (language, AI consent). Logout is at the bottom of More |

Reports: sales, expenses and purchases, inventory, customer dues, supplier outstanding.

Notifications: low stock, customer dues and supplier balances. A reminder disappears once it no longer applies, for example after restocking.

## 4. Worker portal

Navigation: **Home, Khata, Voice, Stock, More**, the same bar as the owner.

A worker joins with the mobile number and the 8-digit one-time code the owner gives them, valid for 72 hours, and sets their own password. The owner never sees it.

| Area | What it does |
|---|---|
| Home | Greeting, shop name, quick actions the worker is allowed to use, today's figures (with `reports`), recent transactions |
| Khata, Stock | Same pages as the owner; actions without permission are hidden or refused |
| Voice | Always available. Saving still needs the permission for that kind of entry |
| More | Transactions, suppliers, payment history, reports (with `reports`), notifications, settings, logout |

### Permissions

| Permission | Allows |
|---|---|
| `sales` | Record sales |
| `purchases` | Record purchases and expenses |
| `customers` / `suppliers` | Add and edit customers / suppliers |
| `inventory` | Add and edit products, adjust stock |
| `payments` | Record customer receipts and supplier payments |
| `reports` | See reports and today's figures |
| `corrections`, `finance`, `insights` | Accepted by the server, but the worker app has no page for them yet |
| `voice`, `notifications` | Every active worker has these; not shown as a choice |

Owner only, whatever is granted: invoice scan, adjusting a due, shop profile, managing workers.

Every active worker can read the shop's customers, suppliers, products and transactions. Permissions control what they can change, plus reports, finance and insights.

## 5. Customer portal

Navigation: **Home, Purchases, My ledger, Profile**. Read-only.

| Area | What it does |
|---|---|
| Home | Amount owed, last payment, recent purchases, switch between shops. Online payment is shown as "coming soon" |
| Purchases | Purchases at the selected shop, date filter, item details |
| My ledger | Running balance and payment history |
| Profile | Account details, linked shops, language, logout |

A shop appears here when it has a customer record with the same mobile number as the account. See the verification item in section 9 before going live.

## 6. Admin portal

Navigation: **Overview, Users, Shops, Audit log, System**.

| Area | What it does |
|---|---|
| Overview | Totals for users and shops by role and status, monthly registrations |
| Users | Search and filter, account details and activity, suspend or reactivate |
| Shops | Search and filter, shop details and activity, suspend or reactivate |
| Audit log | Every admin action, with who did it and the reason |
| System | Live checks of the database, OCR, voice and insights |

Suspending or reactivating requires a reason. Admin accounts cannot be registered in the app; an operator creates one on the server with `python -m app.cli create-admin`.

## 7. Backend modules

All routes are under `/api/v1`; `/health` is outside it.

| Router (`backend/app/api/`) | Routes | Access |
|---|---|---|
| `auth.py` | `/auth/*`: register, login, invitations, refresh, logout, password reset, phone verification | Public or signed in |
| `shops.py` | `/shop`, `/shop/members`, `/shop/activity`, `/shop/permissions` | Owner; a worker can read `/shop` |
| `customers.py` | `/customers`, `/suppliers`, with ledger, transactions and payments | Staff read; permission to change |
| `products.py` | `/products`, stock adjustments, movements, price history | Staff read; `inventory` to change |
| `transactions.py` | `/transactions`, cancel, correct, `/payments`, due adjustment | By permission; due adjustment is owner only |
| `reports.py` | `/reports/{type}`, `/finance/dashboard`, `/finance/profit-loss` | `reports` or `finance` |
| `ai.py` | `/voice/*`, `/invoices/*`, `/insights`, cash-flow forecast, `/notifications`, `/sync/*` | By permission; invoices are owner only |
| `customer_portal.py` | `/customer/shops/*` | Customer |
| `admin.py` | `/admin/*` | Admin |

Access rules are in one place, `backend/app/api/deps.py`. Offline uploads go through the same rules in `services/sync.py`.

The database has 20 tables: accounts and sessions, shops and members, customers, suppliers, products, transactions and items, stock movements, payments, ledger entries, invoices, AI call records, notifications, sync log and audit log.

### AI services

| Package | What it does |
|---|---|
| `transcription` | Bangla speech to text. Tries Google's online speech service first, then the local Whisper model |
| `transaction_parser` | Text to a transaction draft, using rules with an optional local Ollama model |
| `ocr` | Invoice image to fields, using Tesseract with an optional Ollama model |
| `business_intelligence` | Insights and cash-flow estimate, calculated from the shop's own records |

## 8. What changed

### Project structure

Commit `933961c`. No application behaviour changed.

| Change | Reason |
|---|---|
| Removed 103 `.gitkeep` files and the empty folders they held from `frontend/flutter_app/lib` | A feature now has only the layers it uses |
| Removed the empty `backend/app/repositories` package | Nothing imported it; services handle database access |
| Rewrote `project_structure.md` and corrected the backend layers in `module_architecture.md` | They described folders and screens that no longer matched the code |
| Updated the customer portal tests | They expected the phone verification step, which is switched off |
| Made the invoice capture test tolerate a locked temporary file | It failed on Windows during cleanup, after its checks had passed |

No source file was moved or renamed, to avoid merge conflicts on other branches. Tool files in the repository root and `backend/dev.db` were left as they were.

### Portals and features

| Area | Change | Commit |
|---|---|---|
| Owner | Redesigned dashboard, khata, stock, voice, payment and worker pages | `e702454` |
| Products | Product photo and usual supplier (migration `0007`) | `e702454` |
| Stock, reports | "Today" follows the device's local day | `80e5501` |
| Notifications | Refreshed on every sync; resolved reminders are removed | `80e5501`, `26ef629` |
| Owner | More page grouped into sections, logout moved there, "Add stock" opens its own page, navigation works from inner pages | `26ef629` |
| Worker | New home page; same navigation bar as the owner; voice and notifications for every worker; invoice scan is owner only | `9708650` |
| Sync | Status page, badges and labels removed; sync itself is unchanged | `9708650` |

### Test results (2026-12-21)

| Suite | Passed | Skipped | Failed |
|---|---|---|---|
| Flutter | 91 | 12 | 0 |
| Backend | 63 | 1 | 0 |

Backend tests run on SQLite. PostgreSQL has not been covered by these runs.

## 9. Open items before production

| Item | Why it matters |
|---|---|
| **Customer phone verification is switched off** in both app and server | Anyone who registers with another person's mobile number can see that person's purchases and dues. Turn it back on once SMS works |
| No SMS or email provider | Password reset and verification codes only appear in the development server log; in production these requests fail |
| Voice recordings can go to Google | Speech is sent to Google's online service when it is reachable. Decide whether that is acceptable and tell users |
| The AI consent switch in Settings has no effect | It is shown but no feature checks it, and it resets when the app restarts. Voice and invoice scan work with it off |
| Development secrets in `docker-compose.yml` and `run.py` | The JWT secret and database password there are for local use, and allowed origins include `*`. Set new values in production |
| PostgreSQL not tested | Row locking, which prevents overselling, does nothing on SQLite |
| Backups are not automatic | `scripts/backup_db.sh` exists but must be scheduled on the server |
| `backend/dev.db` is in the repository | A local database should not be shared through Git. Removing it needs agreement from the team, because pulling the change deletes their copy |
