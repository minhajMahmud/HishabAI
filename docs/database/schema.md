# Database Schema (PostgreSQL, Alembic revision 0007)

- **Source of truth:** `backend/app/models/`.
- **Migrations (`database/migrations/versions/`):**
  - `0001_initial_schema.py` — 18 core bookkeeping, auth, AI, sync, and audit tables.
  - `0002_customer_portal.py` — additive: `users.role` (`owner | customer`), `users.phone_verified_at`, `phone_verifications`.
  - `0003_shop_members.py` — additive: `shop_members` table (`shop_id`, `user_id` unique).
  - `0004_roles_workers_admin.py` — migrates legacy `merchant` → `worker`; adds `shops.status`, `shop_members.status`, `shop_members.permissions` (JSON).
  - `0005_shop_location.py` — adds nullable `shops.district` and `shops.area` (String 60) for shop onboarding. Additive; downgrade drops only these two columns.
  - `0006_member_profile.py` — adds nullable `shop_members.designation` and `employee_code`.
  - `0007_stock_states_and_counts.py` — adds `state`, `before_quantity`, `after_quantity`, `reference_type` and `reference_id` to `inventory_movements` (existing rows become `sellable`, so stock totals do not change); adds `stock_counts` and `stock_count_lines`; on PostgreSQL a trigger rejects UPDATE and DELETE on `inventory_movements`. Downgrade is refused once damaged or quarantined stock exists.
- **Commands:**
  - Apply: `cd backend && alembic upgrade head`
  - Revert: `alembic downgrade base` (disposable databases only; drops all tables).

## Conventions

- **Primary keys** are UUID strings (`String(36)`). Clients may supply IDs on business entities so offline records keep their identity across sync.
- **Money** is `BIGINT` paisa (`৳1 = 100`). **Quantities** are `NUMERIC(14,3)`. **Timestamps** are `timestamptz` in UTC.
- **Shop isolation.** Every business table carries `shop_id` (FK → `shops`, `ON DELETE RESTRICT`), and services filter every query by the caller's resolved shop (`owner_user_id` or active `shop_members`).
- **History is append-only.**
  - Transactions are cancelled or corrected (`corrects_id`), never deleted.
  - Stock is the sum of `inventory_movements` with `state = 'sellable'`; damaged and quarantined stock are separate sums.
  - Customer and supplier balances are the sum of `ledger_entries`.

## Tables

| Domain | Table | Key constraints & notes |
|---|---|---|
| Users | `users` | unique `mobile`, unique `email`; scrypt `password_hash`; `is_active`; `role` (`owner \| worker \| customer \| admin`, server default `owner`); `phone_verified_at`; `last_login_at` |
| Phone verification | `phone_verifications` | hashed 6-digit code, `expires_at`, `attempts` (max 5), `used_at`; FK `users` (`ON DELETE CASCADE`) |
| Sessions | `user_sessions` | unique `refresh_token_hash` (SHA-256); `last_seen_at` drives 30-min idle timeout; `revoked_at` |
| Password reset & invites | `password_resets` | hashed 6-digit reset code or 8-digit worker invite code, `expires_at`, `attempts` (max 5), `used_at` |
| Shops | `shops` | unique `owner_user_id` (one shop per owner, ADR-003); `status` (`active \| suspended`, default `active`); `opening_cash_paisa` |
| Shop workers | `shop_members` | FK `shop_id` (`ON DELETE CASCADE`), unique FK `user_id` (`ON DELETE CASCADE`, one shop per worker); `status` (`invited \| active \| inactive`); `permissions` (`JSON` list) |
| Customers | `customers` | partial unique `(shop_id, phone) WHERE phone <> ''` |
| Suppliers | `suppliers` | partial unique `(shop_id, phone) WHERE phone <> ''` |
| Products | `products` | unique `(shop_id, name_key)`; checks: `purchase_price_paisa >= 0`, `selling_price_paisa > 0`, `minimum_stock >= 0` |
| Prices | `price_history` | `source`: `product_update \| purchase` |
| Transactions | `transactions` | checks: `kind IN ('sale', 'purchase', 'expense')`; `0 <= paid <= total`; `due = total - paid`; `status IN ('CONFIRMED', 'CANCELLED')`; `corrects_id`; `invoice_id`; `created_by` |
| Items | `transaction_items` | `quantity > 0`; FK to `product` and `transaction` |
| Stock | `inventory_movements` | append-only; `kind`: `opening \| sale \| purchase \| adjustment \| cancellation \| recount \| damaged \| quarantined \| restored \| written_off`; `state`: `sellable \| damaged \| quarantined`; `reason` required; `reference_type` + `reference_id` (`state_move` or `stock_count`); `created_by` |
| Stock counts | `stock_counts`, `stock_count_lines` | one open count per shop (partial unique index); `status`: `counting \| submitted \| approved \| rejected`; unique `(count_id, product_id)`; `system_quantity` is never changed |
| Payments | `payments` | `amount > 0`; `direction`: `customerReceipt \| supplierPayment`; XOR `(customer_id, supplier_id)`; `created_by` |
| Ledger | `ledger_entries` | XOR `(customer_id, supplier_id)`; `source_type` (`opening \| transaction \| payment \| adjustment \| cancellation`) + `source_id`; `created_by` |
| Expenses | *(none)* | Stored as `transactions.kind = 'expense'` with `expense_category` (no duplicate table) |
| Invoices | `invoice_records` | image path (not web-served), `sha256`, `status` (`UPLOADED \| EXTRACTED \| FAILED \| CONFIRMED \| REJECTED`), `extraction` JSON |
| AI calls | `ai_processing_records` | `kind`, `status`, `model_name`, `input_ref`, `output`, `error_id`, `duration_ms` |
| Notifications | `notifications` | `type` (`low_stock \| customer_due \| supplier_outstanding \| cash_flow`), `target_id`, `read_at` |
| Sync log | `sync_operations` | unique `(shop_id, op_id)`; `payload_hash`; `APPLIED \| FAILED`; `attempts`; `client_created_at` |
| Audit | `audit_logs` | `shop_id` (nullable), `user_id` (nullable), `action`, `entity_type`, `entity_id`, `details` JSON (`reason`, `before`, `after`, `via`). Immutable via API. |

## Planned / Target Schema Additions (Part 09)

- **Granular Permissions Migration (`0005`):** Migrate `shop_members.permissions` from the 10 coarse module strings (`sales`, `purchases`, etc.) to the 15+ granular action permissions (`transaction.view`, `transaction.create`, etc.) and enforce them in `deps.py` & `sync.py`.
- **Platform Configuration Table (`platform_settings`):** Key-value/typed config store for Admin Portal (`AR-ADM-07`).
- **Pull Sync Watermark / Updated-At Columns:** Ensure all synced entities carry `updated_at` / monotonic cursor for `GET /sync/pull` multi-device consistency.
- **Flutter Local SQLite v4 (`SqfliteMerchantOperationsRepository`):** Add `created_by` attribution on local `transactions`/`payments`/`inventory_movements` and local `sync_cursor` metadata for pull sync.

## Concurrency & Testing Note

- Product and party rows are locked with `SELECT … FOR UPDATE`, in a stable order, before checking stock or balances. This prevents two concurrent sales from overselling on PostgreSQL.
- Automated backend tests currently run on SQLite, which ignores `FOR UPDATE` row locks; inventory locking, the append-only trigger and migration `0007` are tested on PostgreSQL by `test_inventory_postgres.py` when `TEST_POSTGRES_URL` points to a disposable database. Other PostgreSQL concurrency checks remain a Part 09/10 release gate.
