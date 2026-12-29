# Project Structure

Reflects the **actual** repository. Update whenever a directory is added, moved or removed.

_Last updated: 2026-12-21._

```text
HishabAI/
├── frontend/flutter_app/            Flutter app (package: hishab_ai, org: com.hishabai)
│   ├── android/ ios/ web/ linux/ windows/ macos/   Platform runners (flutter create)
│   ├── assets/
│   │   ├── fonts/                   Noto Sans Bengali (SIL OFL 1.1)
│   │   └── images/                  Hero, empty-state and product illustrations (.webp)
│   ├── lib/
│   │   ├── main.dart                Entry point: runApp(HishabApp)
│   │   ├── app.dart                 Composition root: repositories, controllers, sync, MaterialApp
│   │   ├── core/                    App-wide infrastructure, no feature logic
│   │   │   ├── localization/        app_strings.dart: bn/en strings and SRS error messages
│   │   │   ├── network/             api_client.dart: HTTP client for the FastAPI backend
│   │   │   ├── routing/             app_routes, app_router (guarded routes), home_shell, role_navigation
│   │   │   ├── theme/               app_theme.dart: colours, spacing, ThemeData
│   │   │   ├── utils/               formatters, money_parser, validators
│   │   │   └── widgets/             Design-system widgets (hishab_ui, shell_header, adaptive_navigation, ...)
│   │   ├── shared/                  Used by several features
│   │   │   ├── models/              merchant_records.dart: customers, products, transactions, payments, ...
│   │   │   ├── services/            merchant_operations_repository, sync_outbox, client_id, notification generator
│   │   │   └── widgets/             party_picker, transaction_list_item
│   │   └── features/<feature>/      One folder per business area (see below)
│   ├── test/
│   │   ├── core/                    Widgets, formatting, navigation
│   │   ├── features/                One file per feature flow
│   │   ├── integration/             backend_contract_test.dart (needs a running backend; skipped otherwise)
│   │   ├── support/                 Fake repositories shared by tests
│   │   └── widget_test.dart, customer_portal_test.dart, ui_snapshot_test.dart
│   ├── integration_test/
│   └── pubspec.yaml
├── backend/                         FastAPI service
│   ├── app/
│   │   ├── main.py                  App factory, routers, middleware
│   │   ├── cli.py                   Admin command line (create admin, etc.)
│   │   ├── api/                     Routers + deps.py (auth, shop context, permissions)
│   │   ├── services/                Business rules and database access
│   │   ├── models/                  SQLAlchemy tables
│   │   ├── schemas/                 Pydantic request/response models
│   │   ├── core/                    errors, security, rate limiting, time, validators
│   │   ├── config/                  settings.py (environment-driven)
│   │   ├── database/                session.py: engine and sessions
│   │   ├── middleware/              Security headers
│   │   ├── integrations/            Calls into ai_services
│   │   └── tests/                   pytest suite (+ fixtures/)
│   ├── alembic.ini                  Points at ../database/migrations
│   ├── requirements.txt, requirements-dev.txt, pytest.ini
│   └── dev.db                       Local SQLite database (not for production data)
├── ai_services/                     voice, transcription, transaction_parser, ocr, business_intelligence, shared
├── database/
│   ├── migrations/                  Alembic environment and versions/ (0001 ... 0007)
│   └── seeds/
├── docs/
│   ├── SRS.pdf                      SRS Draft-1 (source of truth)
│   ├── requirements/                SRS analysis, roles and access control, amendments, traceability
│   ├── architecture/                this file, overview, module architecture, ADRs
│   ├── ui/                          design system, panel architecture, screen specifications
│   ├── api/                         api_reference.md
│   ├── database/                    schema.md
│   ├── development/                 rules, progress, roadmap, phase reports, prompts/
│   └── testing/ deployment/         (empty)
├── scripts/                         backup_db.sh
├── infrastructure/                  (empty)
├── run.py                           Starts the backend (Docker, or --local); --frontend runs the web app
├── Dockerfile, docker-compose.yml, .env.example
└── README.md
```

## Flutter features

A feature only has the layers it needs; folders are not created ahead of code.

```text
<feature>/
├── data/            datasources (API/demo), models, repositories (API, mock, sqflite)
├── domain/          entities, repository interfaces, usecases (pure calculators)
└── presentation/    screens, widgets, providers (ChangeNotifier controllers)
```

| Feature | Contents |
|---------|----------|
| admin | Admin portal shell and repository |
| ai_insights | Insight data sources (API/demo), `business_insight` entity, insights screens |
| authentication | `AuthRepository` (API, mock), `AuthController`, login, registration, invite and password screens |
| customer_portal | Customer shell, home, purchases, ledger, profile, phone verification |
| customers | Customer list, add, details, ledger screens |
| dashboard | Owner dashboard, worker home, today's entries, business type profile |
| data_management | Settings, data and backup screens |
| finance | Profit and loss, dashboard and cash-flow calculators, cash-flow forecast |
| inventory | Stock dashboard, product list/details/add, stock adjustment, price update |
| invoices | Invoice OCR data sources, extraction model, capture and verification screens |
| notifications | Notification list |
| payments | Record payment, payment history, due adjustment |
| reports | Report calculator, reports and report viewer screens |
| shop_profile | Shop and member entities, `ShopRepository` (API, mock), shop setup/profile, workers |
| suppliers | Supplier list, add, ledger screens |
| synchronization | `SyncService`: uploads the outbox and downloads the shop snapshot (runs automatically) |
| transactions | `MerchantOperationsController`, sqflite repository, transaction calculator, manual and voice entry, list, details |

Merchant data is offline-first: a shop-scoped SQLite repository (`sqflite`) stores records and an outbox, and `SyncService` sends the outbox to `POST /api/v1/sync/operations`. Controllers are injected from `app.dart`.

## Backend layers

`api/` (routers, permission checks in `deps.py`) → `services/` (business rules and database access) → `models/` (SQLAlchemy). `schemas/` holds the Pydantic models; `integrations/` wraps `ai_services`. Schema changes go through Alembic migrations in `database/migrations/versions/`.
