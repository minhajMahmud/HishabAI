# Module Architecture

## Flutter feature module

| Folder | Contents |
|--------|----------|
| `data/datasources` | Remote (API) and local (offline store) sources |
| `data/models` | JSON-serializable DTOs |
| `data/repositories` | Implementations of domain repositories; decide local vs remote |
| `domain/entities` | Plain business objects |
| `domain/repositories` | Abstract contracts |
| `domain/usecases` | Single business actions (only when logic is non-trivial) |
| `presentation/screens` | `*_screen.dart`, one per route |
| `presentation/widgets` | Feature-private widgets |
| `presentation/providers` | State management |

Dependency direction: `presentation → domain ← data`. Features never import another feature's `data/` or `presentation/`; shared code goes in `shared/` or `core/`.

Naming: `snake_case.dart` files, `*_screen.dart`, `*_repository.dart`, `*_model.dart`.

## Feature ↔ SRS mapping

| Flutter feature | SRS module | Backend router (planned) | Screens (see docs/ui/panel_architecture.md) |
|-----------------|-----------|--------------------------|-----------------|
| authentication | 2.1 FR-AUTH | `api/auth.py` | SCR-AUTH-01..04 |
| shop_profile | 2.2 FR-SHOP | `api/shops.py` | SCR-SHOP-01 shop_setup, SCR-SHOP-02 shop_profile |
| customers | 2.3 FR-CUST | `api/customers.py` | SCR-CUST-01..04 |
| transactions | 2.4 FR-TRANS | `api/transactions.py` | SCR-TRANS-01..04, SCR-AI-01 voice_transaction, SCR-AI-02 voice_review |
| inventory | 2.5 FR-INV | `api/products.py`, `api/inventory.py` | SCR-INV-01..05 |
| invoices | 2.6 FR-OCR | `api/invoices.py` | SCR-AI-03, SCR-AI-04 |
| suppliers | 2.7 FR-SUP | `api/suppliers.py` | SCR-SUP-01..03 |
| payments | 2.8 FR-PAY | `api/payments.py` | SCR-PAY-01..03 |
| finance / dashboard | 2.9 FR-FIN | `api/finance.py` | SCR-DASH-01 (dashboard), SCR-FIN-01..02 (finance) |
| ai_insights | 2.10 FR-AI | `api/insights.py` | SCR-AI-05, SCR-AI-06 |
| notifications | 2.11 FR-NOTIF | `api/notifications.py` | SCR-NOTIF-01 |
| SCR-REP-01, SCR-REP-02 | 2.12 FR-REPORT | `api/reports.py` | SCR-REP-01, SCR-REP-02 |
| synchronization | 2.13 FR-SYNC | `api/sync.py` | SCR-SYNC-01 |
| SCR-SET-01 settings, SCR-DATA-01 data_backup | 2.14 FR-SEC | `api/backup.py` | SCR-SET-01 settings, SCR-DATA-01 data_backup |

## Backend layout

`api/` (routers) → `services/` (business rules) → `repositories/` (DB access) → `models/` (SQLAlchemy). `schemas/` holds Pydantic request/response models. `integrations/` wraps calls to `ai_services`.

## AI services

| Package | Input → Output |
|---------|----------------|
| `voice` | audio capture/preprocessing helpers |
| `transcription` | audio → Bangla text + confidence (Whisper) |
| `transaction_parser` | text → transaction JSON (SRS 5.4 fields) + confidence |
| `ocr` | invoice image → invoice JSON (SRS 5.8 fields) |
| `business_intelligence` | history → dead stock, trends, cash-flow estimate |
| `shared` | common schemas, model loading |
