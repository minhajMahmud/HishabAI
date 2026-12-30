# Database Schema — HishabAI (live server)

One schema for the whole project. The live server runs **PostgreSQL**; this is its full schema at Alembic revision `0010` (20 tables).

- **Source of truth:** `backend/app/models/`. The SQL below is generated from these models and matches `backend/dev.db` column for column.
- **The Flutter app has no separate schema to deploy.** It keeps a local offline copy on the phone and syncs it to these tables through the API.
- **Set up a new live database** (creates every table below and records revision `0010`):
  ```bash
  cd backend
  export DATABASE_URL=postgresql+psycopg://USER:PASSWORD@HOST:5432/hishabai
  alembic upgrade head
  ```
  Use Alembic, not the SQL below, so later migrations apply cleanly. The SQL is the reference for what Alembic builds.
- **Migrations (`database/migrations/versions/`):** `0001` initial tables · `0002` customer portal · `0003` shop members · `0004` roles, workers, admin · `0005` shop location · `0006` worker profile · `0007` product photo and supplier · `0008` discount, tax, charges · `0009` returns · `0010` product variants.

## Conventions

- **Primary keys** are UUID strings (`String(36)`). Clients may supply IDs on business entities so offline records keep their identity across sync.
- **Money** is `BIGINT` paisa (`৳1 = 100`). **Quantities** are `NUMERIC(14,3)`. **Timestamps** are `timestamptz` in UTC.
- **Shop isolation.** Every business table carries `shop_id` (FK → `shops`, `ON DELETE RESTRICT`), and services filter every query by the caller's resolved shop (`owner_user_id` or active `shop_members`).
- **History is append-only.**
  - Transactions are cancelled or corrected (`corrects_id`), never deleted.
  - Stock is the sum of `inventory_movements`.
  - Customer and supplier balances are the sum of `ledger_entries`.

## Relationships (ER diagram)

Each line is one foreign key: parent `||--o{` child, labelled with the child's column.

```mermaid
erDiagram
    users ||--o{ password_resets : "user_id"
    users ||--o{ phone_verifications : "user_id"
    users ||--o{ shops : "owner_user_id"
    users ||--o{ user_sessions : "user_id"
    shops ||--o{ ai_processing_records : "shop_id"
    shops ||--o{ audit_logs : "shop_id"
    users ||--o{ audit_logs : "user_id"
    shops ||--o{ customers : "shop_id"
    shops ||--o{ invoice_records : "shop_id"
    users ||--o{ invoice_records : "created_by"
    shops ||--o{ notifications : "shop_id"
    users ||--o{ shop_members : "user_id"
    shops ||--o{ shop_members : "shop_id"
    shops ||--o{ suppliers : "shop_id"
    shops ||--o{ sync_operations : "shop_id"
    shops ||--o{ ledger_entries : "shop_id"
    suppliers ||--o{ ledger_entries : "supplier_id"
    users ||--o{ ledger_entries : "created_by"
    customers ||--o{ ledger_entries : "customer_id"
    customers ||--o{ payments : "customer_id"
    users ||--o{ payments : "created_by"
    suppliers ||--o{ payments : "supplier_id"
    shops ||--o{ payments : "shop_id"
    shops ||--o{ products : "shop_id"
    suppliers ||--o{ products : "supplier_id"
    customers ||--o{ transactions : "customer_id"
    users ||--o{ transactions : "created_by"
    suppliers ||--o{ transactions : "supplier_id"
    invoice_records ||--o{ transactions : "invoice_id"
    shops ||--o{ transactions : "shop_id"
    transactions ||--o{ transactions : "returns_id"
    transactions ||--o{ transactions : "corrects_id"
    users ||--o{ inventory_movements : "created_by"
    transactions ||--o{ inventory_movements : "transaction_id"
    products ||--o{ inventory_movements : "product_id"
    shops ||--o{ inventory_movements : "shop_id"
    products ||--o{ price_history : "product_id"
    shops ||--o{ price_history : "shop_id"
    products ||--o{ transaction_items : "product_id"
    shops ||--o{ transaction_items : "shop_id"
    transactions ||--o{ transaction_items : "transaction_id"
```

## Schema (PostgreSQL)

```sql
CREATE TABLE users (
    id VARCHAR(36) NOT NULL,
    full_name VARCHAR(100) NOT NULL,
    mobile VARCHAR(11) NOT NULL,
    email VARCHAR(150),
    password_hash VARCHAR(255) NOT NULL,
    is_active BOOLEAN NOT NULL,
    role VARCHAR(10) DEFAULT 'owner' NOT NULL,
    phone_verified_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    last_login_at TIMESTAMP WITH TIME ZONE,
    PRIMARY KEY (id),
    UNIQUE (mobile),
    UNIQUE (email)
);

CREATE TABLE password_resets (
    id VARCHAR(36) NOT NULL,
    user_id VARCHAR(36) NOT NULL,
    code_hash VARCHAR(64) NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    used_at TIMESTAMP WITH TIME ZONE,
    attempts INTEGER NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE INDEX ix_password_resets_user_id ON password_resets (user_id);

CREATE TABLE phone_verifications (
    id VARCHAR(36) NOT NULL,
    user_id VARCHAR(36) NOT NULL,
    code_hash VARCHAR(64) NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    used_at TIMESTAMP WITH TIME ZONE,
    attempts INTEGER NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE INDEX ix_phone_verifications_user_id ON phone_verifications (user_id);

CREATE TABLE shops (
    id VARCHAR(36) NOT NULL,
    owner_user_id VARCHAR(36) NOT NULL,
    shop_name VARCHAR(100) NOT NULL,
    owner_name VARCHAR(100) NOT NULL,
    mobile VARCHAR(11) NOT NULL,
    email VARCHAR(150),
    address VARCHAR(255) NOT NULL,
    district VARCHAR(60),
    area VARCHAR(60),
    business_type VARCHAR(30) NOT NULL,
    opening_time VARCHAR(5) NOT NULL,
    closing_time VARCHAR(5) NOT NULL,
    description VARCHAR(500),
    currency VARCHAR(3) NOT NULL,
    opening_cash_paisa BIGINT NOT NULL,
    status VARCHAR(10) DEFAULT 'active' NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    UNIQUE (owner_user_id),
    FOREIGN KEY(owner_user_id) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE user_sessions (
    id VARCHAR(36) NOT NULL,
    user_id VARCHAR(36) NOT NULL,
    refresh_token_hash VARCHAR(64) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    last_seen_at TIMESTAMP WITH TIME ZONE NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    revoked_at TIMESTAMP WITH TIME ZONE,
    PRIMARY KEY (id),
    FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE,
    UNIQUE (refresh_token_hash)
);

CREATE INDEX ix_user_sessions_user_id ON user_sessions (user_id);

CREATE TABLE ai_processing_records (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    kind VARCHAR(20) NOT NULL,
    status VARCHAR(10) NOT NULL,
    model_name VARCHAR(60) NOT NULL,
    input_ref VARCHAR(64),
    output JSON,
    error_id VARCHAR(20),
    duration_ms INTEGER NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);

CREATE INDEX ix_ai_shop_time ON ai_processing_records (shop_id, created_at);

CREATE TABLE audit_logs (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36),
    user_id VARCHAR(36),
    action VARCHAR(50) NOT NULL,
    entity_type VARCHAR(30) NOT NULL,
    entity_id VARCHAR(36),
    details JSON NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_audit_shop_time ON audit_logs (shop_id, created_at);

CREATE TABLE customers (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    name VARCHAR(100) NOT NULL,
    phone VARCHAR(11) NOT NULL,
    address VARCHAR(500) NOT NULL,
    active BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);

CREATE INDEX ix_customers_shop_id ON customers (shop_id);
CREATE INDEX ix_customers_shop_name ON customers (shop_id, name);
CREATE UNIQUE INDEX uq_customers_shop_phone ON customers (shop_id, phone) WHERE phone <> '';

CREATE TABLE invoice_records (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    storage_path VARCHAR(255) NOT NULL,
    content_type VARCHAR(30) NOT NULL,
    size_bytes INTEGER NOT NULL,
    sha256 VARCHAR(64) NOT NULL,
    status VARCHAR(10) NOT NULL,
    extraction JSON,
    confidence FLOAT,
    error_id VARCHAR(20),
    transaction_id VARCHAR(36),
    created_by VARCHAR(36) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    decided_at TIMESTAMP WITH TIME ZONE,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_invoice_records_shop_id ON invoice_records (shop_id);

CREATE TABLE notifications (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    type VARCHAR(30) NOT NULL,
    target_id VARCHAR(36) NOT NULL,
    target_name VARCHAR(100) NOT NULL,
    amount_paisa INTEGER,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    read_at TIMESTAMP WITH TIME ZONE,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);

CREATE INDEX ix_notifications_shop ON notifications (shop_id, type, target_id);

CREATE TABLE shop_members (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    user_id VARCHAR(36) NOT NULL,
    status VARCHAR(10) DEFAULT 'active' NOT NULL,
    permissions JSON NOT NULL,
    designation VARCHAR(40),
    employee_code VARCHAR(20),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE CASCADE,
    UNIQUE (user_id),
    FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE INDEX ix_shop_members_shop_id ON shop_members (shop_id);

CREATE TABLE suppliers (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    name VARCHAR(100) NOT NULL,
    contact_person VARCHAR(100) NOT NULL,
    phone VARCHAR(11) NOT NULL,
    email VARCHAR(150) NOT NULL,
    address VARCHAR(500) NOT NULL,
    active BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);

CREATE INDEX ix_suppliers_shop_id ON suppliers (shop_id);
CREATE INDEX ix_suppliers_shop_name ON suppliers (shop_id, name);
CREATE UNIQUE INDEX uq_suppliers_shop_phone ON suppliers (shop_id, phone) WHERE phone <> '';

CREATE TABLE sync_operations (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    op_id VARCHAR(36) NOT NULL,
    op_type VARCHAR(30) NOT NULL,
    payload_hash VARCHAR(64) NOT NULL,
    status VARCHAR(10) NOT NULL,
    error_id VARCHAR(20),
    attempts INTEGER NOT NULL,
    client_created_at TIMESTAMP WITH TIME ZONE,
    last_attempt_at TIMESTAMP WITH TIME ZONE NOT NULL,
    applied_at TIMESTAMP WITH TIME ZONE,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX uq_sync_shop_op ON sync_operations (shop_id, op_id);

CREATE TABLE ledger_entries (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    customer_id VARCHAR(36),
    supplier_id VARCHAR(36),
    source_type VARCHAR(20) NOT NULL,
    source_id VARCHAR(36),
    description VARCHAR(255) NOT NULL,
    delta_paisa BIGINT NOT NULL,
    occurred_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_by VARCHAR(36) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ck_ledger_party CHECK ((customer_id IS NULL) <> (supplier_id IS NULL)),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT,
    FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT,
    FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_ledger_customer ON ledger_entries (shop_id, customer_id, occurred_at);
CREATE INDEX ix_ledger_entries_shop_id ON ledger_entries (shop_id);
CREATE INDEX ix_ledger_supplier ON ledger_entries (shop_id, supplier_id, occurred_at);

CREATE TABLE payments (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    direction VARCHAR(20) NOT NULL,
    customer_id VARCHAR(36),
    supplier_id VARCHAR(36),
    party_name VARCHAR(100) NOT NULL,
    amount_paisa BIGINT NOT NULL,
    method VARCHAR(20) NOT NULL,
    reference VARCHAR(100) NOT NULL,
    note VARCHAR(500) NOT NULL,
    occurred_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_by VARCHAR(36) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ck_payments_amount CHECK (amount_paisa > 0),
    CONSTRAINT ck_payments_direction CHECK (direction IN ('customerReceipt', 'supplierPayment')),
    CONSTRAINT ck_payments_party CHECK ((customer_id IS NULL) <> (supplier_id IS NULL)),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT,
    FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT,
    FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_payments_customer_id ON payments (customer_id);
CREATE INDEX ix_payments_shop_id ON payments (shop_id);
CREATE INDEX ix_payments_shop_time ON payments (shop_id, occurred_at);
CREATE INDEX ix_payments_supplier_id ON payments (supplier_id);

CREATE TABLE products (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    name VARCHAR(100) NOT NULL,
    name_key VARCHAR(100) NOT NULL,
    category VARCHAR(50) NOT NULL,
    unit VARCHAR(20) NOT NULL,
    purchase_price_paisa BIGINT NOT NULL,
    selling_price_paisa BIGINT NOT NULL,
    minimum_stock NUMERIC(14, 3) NOT NULL,
    supplier_id VARCHAR(36),
    image BYTEA,
    image_id VARCHAR(36),
    base_name VARCHAR(100) NOT NULL,
    variant VARCHAR(100) NOT NULL,
    brand VARCHAR(60) NOT NULL,
    pack_unit VARCHAR(20) NOT NULL,
    pack_quantity NUMERIC(14, 3) NOT NULL,
    active BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ck_products_purchase_price CHECK (purchase_price_paisa >= 0),
    CONSTRAINT ck_products_selling_price CHECK (selling_price_paisa > 0),
    CONSTRAINT ck_products_minimum_stock CHECK (minimum_stock >= 0),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    CONSTRAINT fk_products_supplier FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT
);

CREATE INDEX ix_products_shop_id ON products (shop_id);
CREATE UNIQUE INDEX uq_products_shop_name ON products (shop_id, name_key);

CREATE TABLE transactions (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    kind VARCHAR(20) NOT NULL,
    customer_id VARCHAR(36),
    supplier_id VARCHAR(36),
    party_name VARCHAR(100),
    total_paisa BIGINT NOT NULL,
    paid_paisa BIGINT NOT NULL,
    due_paisa BIGINT NOT NULL,
    discount_paisa BIGINT DEFAULT '0' NOT NULL,
    tax_paisa BIGINT DEFAULT '0' NOT NULL,
    charges_paisa BIGINT DEFAULT '0' NOT NULL,
    payment_method VARCHAR(20) NOT NULL,
    expense_category VARCHAR(50) NOT NULL,
    note VARCHAR(500) NOT NULL,
    occurred_at TIMESTAMP WITH TIME ZONE NOT NULL,
    source VARCHAR(10) NOT NULL,
    status VARCHAR(10) NOT NULL,
    cancelled_at TIMESTAMP WITH TIME ZONE,
    cancel_reason VARCHAR(255),
    corrects_id VARCHAR(36),
    invoice_id VARCHAR(36),
    returns_id VARCHAR(36),
    created_by VARCHAR(36) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ck_transactions_kind CHECK (kind IN ('sale', 'purchase', 'expense', 'saleReturn', 'purchaseReturn')),
    CONSTRAINT ck_transactions_amounts CHECK (total_paisa >= 0 AND paid_paisa >= 0 AND paid_paisa <= total_paisa),
    CONSTRAINT ck_transactions_due CHECK (due_paisa = total_paisa - paid_paisa),
    CONSTRAINT ck_transactions_status CHECK (status IN ('CONFIRMED', 'CANCELLED')),
    CONSTRAINT ck_transactions_adjustments CHECK (discount_paisa >= 0 AND tax_paisa >= 0 AND charges_paisa >= 0),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT,
    FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT,
    FOREIGN KEY(corrects_id) REFERENCES transactions (id) ON DELETE RESTRICT,
    FOREIGN KEY(invoice_id) REFERENCES invoice_records (id) ON DELETE RESTRICT,
    FOREIGN KEY(returns_id) REFERENCES transactions (id) ON DELETE RESTRICT,
    FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_transactions_customer_id ON transactions (customer_id);
CREATE INDEX ix_transactions_returns_id ON transactions (returns_id);
CREATE INDEX ix_transactions_shop_id ON transactions (shop_id);
CREATE INDEX ix_transactions_shop_time ON transactions (shop_id, occurred_at);
CREATE INDEX ix_transactions_supplier_id ON transactions (supplier_id);

CREATE TABLE inventory_movements (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    product_id VARCHAR(36) NOT NULL,
    transaction_id VARCHAR(36),
    quantity_change NUMERIC(14, 3) NOT NULL,
    kind VARCHAR(20) NOT NULL,
    reason VARCHAR(255) NOT NULL,
    note VARCHAR(500) NOT NULL,
    occurred_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_by VARCHAR(36) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT,
    FOREIGN KEY(transaction_id) REFERENCES transactions (id) ON DELETE RESTRICT,
    FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE INDEX ix_inventory_movements_shop_id ON inventory_movements (shop_id);
CREATE INDEX ix_inventory_movements_transaction_id ON inventory_movements (transaction_id);
CREATE INDEX ix_movements_product ON inventory_movements (shop_id, product_id, occurred_at);

CREATE TABLE price_history (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    product_id VARCHAR(36) NOT NULL,
    purchase_price_paisa BIGINT NOT NULL,
    selling_price_paisa BIGINT NOT NULL,
    effective_at TIMESTAMP WITH TIME ZONE NOT NULL,
    source VARCHAR(20) NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT
);

CREATE INDEX ix_price_history_product ON price_history (shop_id, product_id, effective_at);
CREATE INDEX ix_price_history_shop_id ON price_history (shop_id);

CREATE TABLE transaction_items (
    id VARCHAR(36) NOT NULL,
    shop_id VARCHAR(36) NOT NULL,
    transaction_id VARCHAR(36) NOT NULL,
    product_id VARCHAR(36) NOT NULL,
    position INTEGER NOT NULL,
    quantity NUMERIC(14, 3) NOT NULL,
    unit_price_paisa BIGINT NOT NULL,
    total_paisa BIGINT NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ck_items_quantity CHECK (quantity > 0),
    CONSTRAINT ck_items_amounts CHECK (unit_price_paisa >= 0 AND total_paisa >= 0),
    FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT,
    FOREIGN KEY(transaction_id) REFERENCES transactions (id) ON DELETE RESTRICT,
    FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT
);

CREATE INDEX ix_transaction_items_product_id ON transaction_items (product_id);
CREATE INDEX ix_transaction_items_shop_id ON transaction_items (shop_id);
CREATE INDEX ix_transaction_items_transaction_id ON transaction_items (transaction_id);
```

## Planned / Target Schema Additions (Part 09)

- **Granular Permissions Migration:** Migrate `shop_members.permissions` from the 10 coarse module strings (`sales`, `purchases`, etc.) to the 15+ granular action permissions (`transaction.view`, `transaction.create`, etc.) and enforce them in `deps.py` & `sync.py`.
- **Platform Configuration Table (`platform_settings`):** Key-value/typed config store for Admin Portal (`AR-ADM-07`).
- **Pull Sync Watermark / Updated-At Columns:** Ensure all synced entities carry `updated_at` / monotonic cursor for `GET /sync/pull` multi-device consistency.
- **Flutter Local SQLite v4 (`SqfliteMerchantOperationsRepository`):** Add `created_by` attribution on local `transactions`/`payments`/`inventory_movements` and local `sync_cursor` metadata for pull sync.

## Concurrency & Testing Note

- Product and party rows are locked with `SELECT … FOR UPDATE`, in a stable order, before checking stock or balances. This prevents two concurrent sales from overselling on PostgreSQL.
- Automated backend tests currently run on SQLite, which ignores `FOR UPDATE` row locks; live PostgreSQL concurrency & migration verification remains a Part 09/10 release gate.
