-- HishabAI server database schema, Alembic head 0014.
-- Generated from a fresh SQLite database after 'alembic upgrade head'. Do not edit by hand; regenerate.

CREATE TABLE alembic_version (
	version_num VARCHAR(32) NOT NULL, 
	CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num)
);
CREATE TABLE users (
	id VARCHAR(36) NOT NULL, 
	full_name VARCHAR(100) NOT NULL, 
	mobile VARCHAR(11) NOT NULL, 
	email VARCHAR(150), 
	password_hash VARCHAR(255) NOT NULL, 
	is_active BOOLEAN NOT NULL, 
	created_at DATETIME NOT NULL, 
	last_login_at DATETIME, role VARCHAR(10) DEFAULT 'owner' NOT NULL, phone_verified_at DATETIME, 
	PRIMARY KEY (id), 
	UNIQUE (email), 
	UNIQUE (mobile)
);
CREATE TABLE password_resets (
	id VARCHAR(36) NOT NULL, 
	user_id VARCHAR(36) NOT NULL, 
	code_hash VARCHAR(64) NOT NULL, 
	expires_at DATETIME NOT NULL, 
	used_at DATETIME, 
	attempts INTEGER NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE INDEX ix_password_resets_user_id ON password_resets (user_id);
CREATE TABLE shops (
	id VARCHAR(36) NOT NULL, 
	owner_user_id VARCHAR(36) NOT NULL, 
	shop_name VARCHAR(100) NOT NULL, 
	owner_name VARCHAR(100) NOT NULL, 
	mobile VARCHAR(11) NOT NULL, 
	email VARCHAR(150), 
	address VARCHAR(255) NOT NULL, 
	business_type VARCHAR(30) NOT NULL, 
	opening_time VARCHAR(5) NOT NULL, 
	closing_time VARCHAR(5) NOT NULL, 
	description VARCHAR(500), 
	currency VARCHAR(3) NOT NULL, 
	opening_cash_paisa BIGINT NOT NULL, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, status VARCHAR(10) DEFAULT 'active' NOT NULL, district VARCHAR(60), area VARCHAR(60), 
	PRIMARY KEY (id), 
	FOREIGN KEY(owner_user_id) REFERENCES users (id) ON DELETE RESTRICT, 
	UNIQUE (owner_user_id)
);
CREATE TABLE user_sessions (
	id VARCHAR(36) NOT NULL, 
	user_id VARCHAR(36) NOT NULL, 
	refresh_token_hash VARCHAR(64) NOT NULL, 
	created_at DATETIME NOT NULL, 
	last_seen_at DATETIME NOT NULL, 
	expires_at DATETIME NOT NULL, 
	revoked_at DATETIME, 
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
	created_at DATETIME NOT NULL, 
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
	created_at DATETIME NOT NULL, 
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
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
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
	created_at DATETIME NOT NULL, 
	decided_at DATETIME, 
	PRIMARY KEY (id), 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);
CREATE INDEX ix_invoice_records_shop_id ON invoice_records (shop_id);
CREATE TABLE notifications (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	type VARCHAR(30) NOT NULL, 
	target_id VARCHAR(36) NOT NULL, 
	target_name VARCHAR(100) NOT NULL, 
	amount_paisa INTEGER, 
	created_at DATETIME NOT NULL, 
	read_at DATETIME, 
	PRIMARY KEY (id), 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);
CREATE INDEX ix_notifications_shop ON notifications (shop_id, type, target_id);
CREATE TABLE suppliers (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	name VARCHAR(100) NOT NULL, 
	contact_person VARCHAR(100) NOT NULL, 
	phone VARCHAR(11) NOT NULL, 
	email VARCHAR(150) NOT NULL, 
	address VARCHAR(500) NOT NULL, 
	active BOOLEAN NOT NULL, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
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
	client_created_at DATETIME, 
	last_attempt_at DATETIME NOT NULL, 
	applied_at DATETIME, 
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
	occurred_at DATETIME NOT NULL, 
	created_by VARCHAR(36) NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT ck_ledger_party CHECK ((customer_id IS NULL) <> (supplier_id IS NULL)), 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT, 
	FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT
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
	occurred_at DATETIME NOT NULL, 
	created_by VARCHAR(36) NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT ck_payments_direction CHECK (direction IN ('customerReceipt', 'supplierPayment')), 
	CONSTRAINT ck_payments_party CHECK ((customer_id IS NULL) <> (supplier_id IS NULL)), 
	CONSTRAINT ck_payments_amount CHECK (amount_paisa > 0), 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT, 
	FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT
);
CREATE INDEX ix_payments_customer_id ON payments (customer_id);
CREATE INDEX ix_payments_shop_id ON payments (shop_id);
CREATE INDEX ix_payments_shop_time ON payments (shop_id, occurred_at);
CREATE INDEX ix_payments_supplier_id ON payments (supplier_id);
CREATE TABLE price_history (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	product_id VARCHAR(36) NOT NULL, 
	purchase_price_paisa BIGINT NOT NULL, 
	selling_price_paisa BIGINT NOT NULL, 
	effective_at DATETIME NOT NULL, 
	source VARCHAR(20) NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);
CREATE INDEX ix_price_history_product ON price_history (shop_id, product_id, effective_at);
CREATE INDEX ix_price_history_shop_id ON price_history (shop_id);
CREATE TABLE inventory_movements (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	product_id VARCHAR(36) NOT NULL, 
	transaction_id VARCHAR(36), 
	quantity_change NUMERIC(14, 3) NOT NULL, 
	kind VARCHAR(20) NOT NULL, 
	reason VARCHAR(255) NOT NULL, 
	note VARCHAR(500) NOT NULL, 
	occurred_at DATETIME NOT NULL, 
	created_by VARCHAR(36) NOT NULL, 
	created_at DATETIME NOT NULL, pack_change NUMERIC(14, 3) DEFAULT '0' NOT NULL, unit_packs TEXT DEFAULT '' NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT, 
	FOREIGN KEY(transaction_id) REFERENCES transactions (id) ON DELETE RESTRICT
);
CREATE INDEX ix_inventory_movements_shop_id ON inventory_movements (shop_id);
CREATE INDEX ix_inventory_movements_transaction_id ON inventory_movements (transaction_id);
CREATE INDEX ix_movements_product ON inventory_movements (shop_id, product_id, occurred_at);
CREATE TABLE transaction_items (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	transaction_id VARCHAR(36) NOT NULL, 
	product_id VARCHAR(36) NOT NULL, 
	position INTEGER NOT NULL, 
	quantity NUMERIC(14, 3) NOT NULL, 
	unit_price_paisa BIGINT NOT NULL, 
	total_paisa BIGINT NOT NULL, entered_quantity NUMERIC(14, 3), entered_unit VARCHAR(20) DEFAULT '' NOT NULL, unit_factor NUMERIC(18, 6), entered_price_paisa BIGINT, 
	PRIMARY KEY (id), 
	CONSTRAINT ck_items_quantity CHECK (quantity > 0), 
	CONSTRAINT ck_items_amounts CHECK (unit_price_paisa >= 0 AND total_paisa >= 0), 
	FOREIGN KEY(product_id) REFERENCES products (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT, 
	FOREIGN KEY(transaction_id) REFERENCES transactions (id) ON DELETE RESTRICT
);
CREATE INDEX ix_transaction_items_product_id ON transaction_items (product_id);
CREATE INDEX ix_transaction_items_shop_id ON transaction_items (shop_id);
CREATE INDEX ix_transaction_items_transaction_id ON transaction_items (transaction_id);
CREATE TABLE phone_verifications (
	id VARCHAR(36) NOT NULL, 
	user_id VARCHAR(36) NOT NULL, 
	code_hash VARCHAR(64) NOT NULL, 
	expires_at DATETIME NOT NULL, 
	used_at DATETIME, 
	attempts INTEGER NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE INDEX ix_phone_verifications_user_id ON phone_verifications (user_id);
CREATE TABLE "shop_members" (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	user_id VARCHAR(36) NOT NULL, 
	created_at DATETIME NOT NULL, 
	status VARCHAR(10) DEFAULT 'active' NOT NULL, 
	permissions JSON NOT NULL, designation VARCHAR(40), employee_code VARCHAR(20), 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE CASCADE, 
	UNIQUE (user_id)
);
CREATE INDEX ix_shop_members_shop_id ON shop_members (shop_id);
CREATE TABLE "products" (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	name VARCHAR(100) NOT NULL, 
	name_key VARCHAR(100) NOT NULL, 
	category VARCHAR(50) NOT NULL, 
	unit VARCHAR(20) NOT NULL, 
	purchase_price_paisa BIGINT NOT NULL, 
	selling_price_paisa BIGINT NOT NULL, 
	minimum_stock NUMERIC(14, 3) NOT NULL, 
	active BOOLEAN NOT NULL, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	supplier_id VARCHAR(36), 
	image BLOB, 
	image_id VARCHAR(36), base_name VARCHAR(100) DEFAULT '' NOT NULL, variant VARCHAR(100) DEFAULT '' NOT NULL, brand VARCHAR(60) DEFAULT '' NOT NULL, pack_unit VARCHAR(20) DEFAULT '' NOT NULL, pack_quantity NUMERIC(14, 3) DEFAULT '0' NOT NULL, pack_selling_price_paisa BIGINT DEFAULT '0' NOT NULL, unit_config JSON DEFAULT '{}' NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT ck_products_selling_price CHECK (selling_price_paisa > 0), 
	CONSTRAINT ck_products_minimum_stock CHECK (minimum_stock >= 0), 
	CONSTRAINT ck_products_purchase_price CHECK (purchase_price_paisa >= 0), 
	CONSTRAINT fk_products_supplier FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT
);
CREATE UNIQUE INDEX uq_products_shop_name ON products (shop_id, name_key);
CREATE INDEX ix_products_shop_id ON products (shop_id);
CREATE TABLE "transactions" (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	kind VARCHAR(20) NOT NULL, 
	customer_id VARCHAR(36), 
	supplier_id VARCHAR(36), 
	party_name VARCHAR(100), 
	total_paisa BIGINT NOT NULL, 
	paid_paisa BIGINT NOT NULL, 
	due_paisa BIGINT NOT NULL, 
	payment_method VARCHAR(20) NOT NULL, 
	expense_category VARCHAR(50) NOT NULL, 
	note VARCHAR(500) NOT NULL, 
	occurred_at DATETIME NOT NULL, 
	source VARCHAR(10) NOT NULL, 
	status VARCHAR(10) NOT NULL, 
	cancelled_at DATETIME, 
	cancel_reason VARCHAR(255), 
	corrects_id VARCHAR(36), 
	invoice_id VARCHAR(36), 
	created_by VARCHAR(36) NOT NULL, 
	created_at DATETIME NOT NULL, 
	discount_paisa BIGINT DEFAULT '0' NOT NULL, 
	tax_paisa BIGINT DEFAULT '0' NOT NULL, 
	charges_paisa BIGINT DEFAULT '0' NOT NULL, 
	returns_id VARCHAR(36), 
	PRIMARY KEY (id), 
	CONSTRAINT ck_transactions_due CHECK (due_paisa = total_paisa - paid_paisa), 
	CONSTRAINT ck_transactions_amounts CHECK (total_paisa >= 0 AND paid_paisa >= 0 AND paid_paisa <= total_paisa), 
	CONSTRAINT ck_transactions_adjustments CHECK (discount_paisa >= 0 AND tax_paisa >= 0 AND charges_paisa >= 0), 
	CONSTRAINT ck_transactions_status CHECK (status IN ('CONFIRMED', 'CANCELLED')), 
	CONSTRAINT ck_transactions_kind CHECK (kind IN ('sale', 'purchase', 'expense', 'saleReturn', 'purchaseReturn')), 
	CONSTRAINT fk_transactions_returns_id FOREIGN KEY(returns_id) REFERENCES transactions (id) ON DELETE RESTRICT, 
	FOREIGN KEY(corrects_id) REFERENCES transactions (id) ON DELETE RESTRICT, 
	FOREIGN KEY(supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT, 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE RESTRICT, 
	FOREIGN KEY(customer_id) REFERENCES customers (id) ON DELETE RESTRICT, 
	FOREIGN KEY(invoice_id) REFERENCES invoice_records (id) ON DELETE RESTRICT
);
CREATE INDEX ix_transactions_customer_id ON transactions (customer_id);
CREATE INDEX ix_transactions_supplier_id ON transactions (supplier_id);
CREATE INDEX ix_transactions_shop_time ON transactions (shop_id, occurred_at);
CREATE INDEX ix_transactions_shop_id ON transactions (shop_id);
CREATE INDEX ix_transactions_returns_id ON transactions (returns_id);
CREATE TABLE backup_connections (
	shop_id VARCHAR(36) NOT NULL, 
	status VARCHAR(12) DEFAULT 'disconnected' NOT NULL, 
	google_email VARCHAR(150) DEFAULT '' NOT NULL, 
	refresh_token TEXT, 
	access_token TEXT, 
	access_expires_at DATETIME, 
	pending_state_hash VARCHAR(64), 
	pending_verifier TEXT, 
	pending_user_id VARCHAR(36), 
	pending_expires_at DATETIME, 
	root_folder_id VARCHAR(100) DEFAULT '' NOT NULL, 
	shop_folder_id VARCHAR(100) DEFAULT '' NOT NULL, 
	key_salt VARCHAR(64) DEFAULT '' NOT NULL, 
	key_check VARCHAR(64) DEFAULT '' NOT NULL, 
	sealed_key TEXT, 
	auto_enabled BOOLEAN DEFAULT 0 NOT NULL, 
	frequency VARCHAR(8) DEFAULT 'daily' NOT NULL, 
	last_success_at DATETIME, 
	next_due_at DATETIME, 
	last_error VARCHAR(255) DEFAULT '' NOT NULL, 
	connected_by VARCHAR(36), 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	PRIMARY KEY (shop_id), 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE CASCADE
);
CREATE INDEX ix_backup_connections_pending_state_hash ON backup_connections (pending_state_hash);
CREATE TABLE backup_runs (
	id VARCHAR(36) NOT NULL, 
	shop_id VARCHAR(36) NOT NULL, 
	kind VARCHAR(12) DEFAULT 'full' NOT NULL, 
	"trigger" VARCHAR(12) DEFAULT 'manual' NOT NULL, 
	status VARCHAR(10) DEFAULT 'queued' NOT NULL, 
	stage VARCHAR(12) DEFAULT 'preparing' NOT NULL, 
	attempts INTEGER DEFAULT '0' NOT NULL, 
	error VARCHAR(255) DEFAULT '' NOT NULL, 
	base_backup_id VARCHAR(36), 
	record_counts JSON DEFAULT '{}' NOT NULL, 
	size_bytes BIGINT DEFAULT '0' NOT NULL, 
	sha256 VARCHAR(64) DEFAULT '' NOT NULL, 
	drive_file_id VARCHAR(100) DEFAULT '' NOT NULL, 
	drive_meta_id VARCHAR(100) DEFAULT '' NOT NULL, 
	schema_version VARCHAR(20) DEFAULT '' NOT NULL, 
	created_by VARCHAR(36), 
	created_at DATETIME NOT NULL, 
	started_at DATETIME, 
	finished_at DATETIME, 
	PRIMARY KEY (id), 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE CASCADE
);
CREATE INDEX ix_backup_runs_shop ON backup_runs (shop_id, created_at);
CREATE TABLE backup_record_states (
	shop_id VARCHAR(36) NOT NULL, 
	table_name VARCHAR(40) NOT NULL, 
	record_id VARCHAR(80) NOT NULL, 
	digest VARCHAR(64) NOT NULL, 
	PRIMARY KEY (shop_id, table_name, record_id), 
	FOREIGN KEY(shop_id) REFERENCES shops (id) ON DELETE CASCADE
);
