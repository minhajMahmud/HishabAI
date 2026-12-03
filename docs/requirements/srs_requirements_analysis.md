# SRS Requirements Analysis

Source: `docs/SRS.pdf` (SRS Draft-1). Original IDs and wording preserved; bullet lists joined with "; ". `[sic]` marks text kept verbatim although it looks wrong (see `ambiguity_and_gap_report.md`).

> **Scope Note (2026-12-03):** This file preserves the **original 60 FRs and NFRs** from `docs/SRS.pdf` (SRS Draft-1). User-requested additions for Merchant Registration / Shop Owner, Shop Worker, Platform Admin, granular RBAC, and the conditional Customer Portal prototype are documented separately in [`srs_amendment_roles.md`](./srs_amendment_roles.md) and traced end-to-end in [`srs_traceability_matrix.md`](./srs_traceability_matrix.md).

Legend:
- **Role (SRS Draft-1):** M = Merchant (= Shop Owner, ADR-003). SYS = backend system. AI = AI service. No original Draft-1 requirement had Shop Worker, Customer, or Admin as an authenticated actor.
- **Access:** A = Allowed, RO = Read Only, R = Restricted, SI = System Internal.
- **Screen IDs:** see `docs/ui/panel_architecture.md`.
- **Phase:** P02–P07 = legacy roadmap; see updated 10-part roadmap in `docs/development/implementation_roadmap.md`.

Category = section heading. Dependencies list the SRS data tables (§ data-field appendix) and error IDs that the requirement relies on.

---

## Functional Requirements (60)

### 2.1 Authentication & Account Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-AUTH-01 | User Registration | The system shall allow a merchant to create an account using a registered mobile number or email address. | M | A (unauthenticated) | SCR-AUTH-02 | User Account fields 1.1; ERR-AUTH-001..011 | Account created only with valid name, BD mobile `^01[3-9]\d{8}$` (unique) and/or email (unique, lowercased), password per policy; duplicates rejected with ERR-AUTH-005/007; password stored hashed (NFR-04.3) | P02 |
| FR-AUTH-02 | User Login | The system shall allow registered users to securely log in using their registered credentials and password. | M | A | SCR-AUTH-01 | User fields; ERR-AUTH-012/013; `is_active`; `last_login` | Valid credentials open the app and update `last_login`; wrong credentials show ERR-AUTH-012; inactive account blocked; HTTPS only | P02 |
| FR-AUTH-03 | Password Reset | The system shall provide a password recovery mechanism that allows users to reset their password. | M | A | SCR-AUTH-03, SCR-AUTH-04 | ERR-AUTH-014/015; delivery channel NOT SPECIFIED (AMB-03) | User identified by mobile/email can set a new valid password; unknown account → ERR-AUTH-014; expired/invalid request → ERR-AUTH-015 | P02 |
| FR-AUTH-04 | User Logout | The system shall allow authenticated users to securely log out of their account. | M | A | SCR-SET-01 (action) | NFR-04.4; NFR-02.3 | Session invalidated client and server side; unsynced local transactions are not deleted (AMB-04) | P02 |

### 2.2 Shop Profile Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-SHOP-01 | Shop Profile Creation | The system shall allow the merchant to create a profile for their shop. The shop profile shall contain relevant information such as: Shop name; Owner/merchant name; Mobile number; Email address; Shop address; Business type/category; Shop logo or profile image; Opening and closing time; Shop description | M | A (own shop) | SCR-SHOP-01 | Shop fields 2.1; ERR-SHOP-001..015 | Shop saved with all required fields valid; closing > opening (ERR-SHOP-014); logo JPG/JPEG/PNG/WEBP; currency defaults BDT; `owner_user_id` = current user | P02 |
| FR-SHOP-02 | Shop Profile Update | The system shall allow the merchant to update and maintain their shop information whenever required. | M | A (own shop) | SCR-SHOP-02 | FR-SHOP-01; `updated_at` | Same validation as create; `updated_at` changes; change audited (NFR-17.1) | P02 |

### 2.3 Customer Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-CUST-01 | Customer Registration | The system shall allow the merchant to add and maintain customer information. Customer information shall include: Customer name; Mobile number; Address; Current outstanding due | M | A | SCR-CUST-02 | Customer fields 3.1; ERR-CUST-001..007; FR-SHOP-01 | Customer saved under current shop; name required; mobile optional but valid & unique per shop; opening due ≥ 0 recorded as first ledger entry (AMB-08) | P03 |
| FR-CUST-02 | Customer Information Management | The system shall allow the merchant to view, edit, search, and deactivate customer records. | M | A | SCR-CUST-01, SCR-CUST-02, SCR-CUST-03 | ERR-CUST-008..011; `is_active` | Search by name/mobile; edit re-validates; deactivate blocked while due > 0 (ERR-CUST-011); inactive customers not selectable in new transactions | P03 |
| FR-CUST-03 | Customer Transaction History | The system shall allow the merchant to view the complete transaction history associated with a particular customer. | M | RO | SCR-CUST-03 | Transaction, Payment tables | All transactions and payments with this `customer_id` listed newest first | P03 |
| FR-CUST-04 | Customer Due and Ledger Management | The system shall maintain a separate ledger for each customer. The ledger shall display: Total transaction amount; Total paid amount; Total outstanding due; Payment history; Last transaction | M / SYS | RO | SCR-CUST-04 | Customer Ledger 4.3; NFR-10.4 | Ledger totals equal sum of transactions/payments (computed, not typed); `balance_after` consistent per entry | P03 |

### 2.4 Transaction Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-TRANS-01 | Voice Transaction Entry | The system shall allow the merchant to record a transaction using Bangla voice input. The voice transaction processing pipeline shall follow: Voice → Text → AI Processing → Structured Data → Validation → Transaction Confirmation. The AI component may extract: Customer name; Product name; Quantity; Transaction type; Paid amount; Due amount. The extracted information shall be presented to the merchant for confirmation before the transaction is saved. | M + AI | A (M confirms) / SI (AI) | SCR-AI-01, SCR-AI-02, SCR-TRANS-03 | Voice Input 5.1, STT 5.2, AI Processing 5.3.1, Extracted Fields 5.4, Confirmation 5.6; NFR-01.4 | Bangla speech produces an editable draft; nothing saved until merchant confirms; result ≤ 10 s with local model | P05 |
| FR-TRANS-02 | Manual Transaction Entry | The system shall allow the merchant to manually record transactions. The supported transaction types shall include: Sale; Purchase; Expense; Payment received; Credit/Due transaction | M | A | SCR-TRANS-02 | Transaction 3.3.1, Transaction Item 3.6; ERR-TRANS-001..016, -019, -020 | Each type can be saved; due = total − paid (system); paid ≤ total; qty > 0; stock/ledger updated atomically; save ≤ 3 s (NFR-01.3) | P03 |
| FR-TRANS-03 | Transaction Confirmation | The system shall display extracted or manually entered transaction information to the merchant for verification before permanently recording the transaction. | M | A | SCR-TRANS-03 | FR-TRANS-01/02; NFR-06.5 | Summary shown before every save; Confirm saves; Edit returns; Cancel saves nothing (ERR-VOICE-010) | P03 |
| FR-TRANS-04 | Transaction History | The system shall maintain a complete history of recorded transactions. The merchant shall be able to: View transactions; Search transactions; Filter transactions by date; Filter transactions by transaction type; Filter transactions by customer; Filter transactions by product; View transaction details | M | RO | SCR-TRANS-01, SCR-TRANS-04 | NFR-01.2; RA-03 | All listed filters work alone and combined; up to 1,000 rows render ≤ 3 s | P03 |
| FR-TRANS-05 | Transaction Correction | The system shall allow the merchant to correct or cancel a previously recorded transaction where permitted. | M | R | SCR-TRANS-04 | ERR-TRANS-018; NFR-17; RA-04; AMB-10 | Allowed corrections/cancellations reverse stock & ledger effects consistently; disallowed → ERR-TRANS-018; every change audited | P03 |
| FR-TRANS-06 | Voice Processing Error Handling | If the voice is unclear the system will ask merchant to retry; If the required information is missing system will ask for clarification; If AI confidence is low then transaction will not be saved; If there is invalid product/customer warning will be shown | M + AI | A / SI | SCR-AI-01, SCR-AI-02 | ERR-VOICE-001..009; RA-05 | Each of the four conditions shows its message; low confidence never saves; missing fields prompt for clarification | P05 |

### 2.5 Product & Inventory Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-INV-01 | Product Management | The system shall allow the merchant to create and manage product records. Product information shall include: Product name; Category; Unit; Purchase price; Selling price; Minimum stock level; Product status. The current stock quantity shall be maintained by the inventory system rather than manually entered as a static product attribute. | M | A | SCR-INV-02, SCR-INV-03 | Product fields; ERR-INV-001..012, -016; RA-06 | Product saved with valid fields; name unique per shop (ERR-INV-003); stock not editable here | P03 |
| FR-INV-02 | Inventory Management | The system shall automatically update inventory based on valid purchase and sales transactions. For example: Purchase: 10 bottles of oil → Stock increases by 10; Sale: 3 bottles of oil → Stock decreases by 3; Current Stock: 7 bottles | SYS | SI (M: RO) | SCR-INV-01, SCR-INV-04 | Inventory Transaction 2.7; NFR-10.3 | Example reproduces exactly; one inventory record per item movement linked to its transaction; sale beyond stock → ERR-TRANS-019 | P03 |
| FR-INV-03 | Low Stock Alert | The system shall identify products whose current stock level falls below the configured minimum stock level. | SYS | RO | SCR-INV-01, SCR-DASH-01 | `minimum_stock`; FR-NOTIF-01 | Products with stock < minimum listed as low stock | P03 |
| FR-INV-04 | Dead Stock Detection | The system shall analyze historical sales data to identify products that are not selling or are selling at a significantly low rate. For example: "No sale of mustard oil was recorded in the last 21 days." The system may suggest reviewing existing stock before purchasing additional quantities. | SYS / AI | RO | SCR-INV-01, SCR-AI-05 | Dead Stock fields 2.9; AS-15 (21 days) | Product with stock > 0 and no sale ≥ 21 days flagged with days since last sale | P03 (rule) / P05 (suggestion) |
| FR-INV-05 | Stock Adjustment | merchant can update actual stock; adjustment reason can be select/enter; adjustment history will be maintained | M | A | SCR-INV-05, SCR-INV-04 | movement_type ADJUSTMENT; ERR-INV-013..015; RA-07; GAP-07 | Adjustment saved only with reason; stock never negative; history listed per product | P03 |
| FR-INV-06 | Product Price History | purchase price changes maintain; selling price changes maintain; effective date maintain | M / SYS | A / RO | SCR-INV-03, SCR-INV-04 | RA-08; GAP-08 | Every price change stored with old/new value and effective date; visible on product details | P03 |

### 2.6 Invoice & Receipt Processing

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-OCR-01 | Invoice and Receipt Capture | The system shall allow the merchant to capture or upload an image of a supplier invoice or receipt. Which will further be adjusted to the inventory/Supplier Due | M | A | SCR-AI-03 | OCR Record 5.7.1; ERR-OCR-001..003; NFR-14.2 | Camera capture and gallery upload both work; unsupported/oversize files rejected | P05 |
| FR-OCR-02 | Invoice and Receipt Data Extraction | The system shall process the captured document using OCR or a locally hosted AI model to extract relevant information. The system shall attempt to extract: Product name; Quantity; Unit price; Total price; Supplier name; Invoice number; Invoice date | AI | SI | SCR-AI-04 | OCR Extracted Invoice 5.8; NFR-01.5; RA-09 | Listed fields returned as JSON with confidence ≤ 15 s; failures → ERR-OCR-004/005/011 | P05 |
| FR-OCR-03 | Extracted Data Verification | The system shall display the extracted information to the merchant for verification before updating inventory or recording the associated transaction. | M | A | SCR-AI-04 | NFR-09.2; FR-INV-02; FR-SUP-03 | Merchant edits/maps every line; confirm creates purchase + stock + supplier due atomically; reject saves nothing (ERR-OCR-012) | P05 |

### 2.7 Supplier Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-SUP-01 | Supplier Management | The system shall allow the merchant to create and manage supplier records. Supplier information shall include: Supplier name; Contact information; Address | M | A | SCR-SUP-01, SCR-SUP-02 | Supplier fields 3.1; ERR-SUP-001..007; RA-10 | Supplier saved with valid fields; duplicates rejected (ERR-SUP-006); deactivation supported (`is_active`) | P03 |
| FR-SUP-02 | Supplier Transaction History | The system shall maintain and display purchase and payment history associated with each supplier. | M | RO | SCR-SUP-03, SCR-TRANS-01 | RA-11 | All purchases and payments for supplier listed; supplier transactions also visible in main transaction list | P03 |
| FR-SUP-03 | Supplier Outstanding Payment | The system shall calculate and display the outstanding amount payable to each supplier. | SYS | RO | SCR-SUP-01, SCR-SUP-03 | Payment table | Outstanding = purchases − payments − adjustments, computed | P03 |
| FR-SUP-04 | Supplier Due and Ledger Management | The system shall maintain a separate ledger for each supplier. The ledger shall display: Total transaction amount; Total paid amount; Total outstanding due; Payment history; Last transaction | M / SYS | RO | SCR-SUP-03 | GAP-06 (no supplier ledger table) | Same five values as customer ledger, per supplier | P03 |

### 2.8 Payment & Due Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-PAY-01 | Customer Payment Recording | The system shall allow the merchant to record payments received from customers. | M | A | SCR-PAY-01 | Payment 4.1.1; ERR-PAY-001, -003..006, -008, -009 | Payment > 0, ≤ outstanding due (ERR-PAY-006), method required | P03 |
| FR-PAY-02 | Customer Due Update | The system shall automatically update the customer's outstanding due after a payment is recorded. For example: Previous due = ৳4,000; Payment received = ৳2,000; Remaining due = ৳2,000 | SYS | SI | SCR-CUST-04 | Customer Ledger 4.3 | Example reproduces exactly; ledger entry with `balance_after` | P03 |
| FR-PAY-03 | Supplier Payment Recording | The system shall allow the merchant to record payments received from supplier. [sic] | M | A | SCR-PAY-01 | AMB-01; ERR-PAY-002, -007 | Merchant records a payment to a supplier; ≤ supplier outstanding | P03 |
| FR-PAY-04 | Supplier Due Update | The system shall automatically update the customer's outstanding due after a payment is recorded. [sic] For example: Previous due = ৳4,000; Payment received = ৳2,000; Remaining due = ৳2,000 | SYS | SI | SCR-SUP-03 | AMB-02 | Supplier outstanding reduced by payment amount | P03 |
| FR-PAY-05 | Payment History | The system shall maintain a history of customer and supplier payments. | M | RO | SCR-PAY-02, SCR-CUST-04, SCR-SUP-03 | Payment table | All payments listed, filterable by customer/supplier | P03 |
| FR-PAY-06 | Payment Confirmation | The system shall provide confirmation after successfully recording a payment. | M | RO | SCR-PAY-01 | — | Success message with amount and new due shown after save | P03 |
| FR-PAY-07 | Due Adjustment | Merchant will increase/decrease customer due in authorized way; Adjustment reason will be recorded; adjustment history will be maintain | M | R | SCR-PAY-03 | ERR-PAY-010/011; RA-12; AMB-11; GAP-09 | Adjustment requires amount and reason; ledger entry created; history visible; audited | P03 |

### 2.9 Cash Flow & Financial Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-FIN-01 | Cash Flow Dashboard | The system shall provide a dashboard showing the current financial condition of the shop. The dashboard shall display: Today's sales; Today's expenses; Cash received; Credit sales; Outstanding customer dues; Current cash balance; Upcoming supplier payments | M | RO | SCR-DASH-01 | Cash Flow Fields 4.6; NFR-01.1; AMB-12 | All seven values shown and match recorded data; loads ≤ 3 s | P04 |
| FR-FIN-02 | Cash Flow Prediction | The system shall analyze historical transaction and payment data to estimate future cash requirements. The system may estimate: Expected customer collections; Upcoming supplier payments; Expected cash requirement; Available cash compared with expected obligations. The system shall clearly present such results as estimates rather than guaranteed predictions. | AI / M | SI / RO | SCR-FIN-01 | Cash Flow Prediction 4.8; NFR-19; ERR-FIN-004/005; AS-15 | Every figure labelled "estimate" with period and explanation; insufficient data → ERR-FIN-004 | P05 |
| FR-FIN-03 | Profit & Loss Summary | System shall calculate/display: Revenue; Cost of goods sold; Expenses; Gross profit; Net profit | SYS / M | RO | SCR-FIN-02 | ERR-FIN-002; AMB-13 (COGS method) | Gross = revenue − COGS; net = gross − expenses; selectable period | P04 |

### 2.10 AI Business Intelligence

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-AI-01 | AI Business Suggestions | The system shall analyze recorded business data and provide simple business insights in Bangla. Examples include: "Rice sales increased this week."; "This product has not been sold for a long time."; "Some customers have overdue payments." | AI / M | SI / RO | SCR-AI-05, SCR-DASH-01 | AI Insight 6.9; NFR-07.3 | Insights shown in Bangla when Bangla selected; based only on shop data | P05 |
| FR-AI-02 | Sales Trend Analysis | The system shall analyze historical transaction data to identify significant changes or trends in product sales. | AI | SI | SCR-AI-05 | ERR-AI-005 | Significant week-over-week change produces SALES_TREND insight | P05 |
| FR-AI-03 | Business Alerts and Recommendations | The system shall generate relevant business alerts or recommendations based on available: Transaction data; Inventory data; Customer data; Supplier data; Cash-flow data | AI | SI | SCR-AI-05, SCR-NOTIF-01 | ERR-AI-001..003 | Alerts reference the source data type | P05 |
| FR-AI-04 | Recommendation Explanation | The system shall provide a brief explanation or supporting data for AI-generated business recommendations. | AI / M | SI / RO | SCR-AI-06 | `data_reference`; ERR-AI-004 | Every recommendation opens an explanation with the numbers behind it | P05 |

### 2.11 Notification & Reminder

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-NOTIF-01 | Low Stock Notification | The system shall notify the merchant when a product reaches or falls below its minimum stock level. | SYS | RO | SCR-NOTIF-01 | Notification 6.6; FR-INV-03; AMB-14 | Notification created when stock ≤ minimum | P04 |
| FR-NOTIF-02 | Customer Due Reminder | The system shall notify the merchant about outstanding or overdue customer payments. | SYS | RO | SCR-NOTIF-01 | GAP-04 (no due date) | Reminder lists customers with due > 0 | P04 |
| FR-NOTIF-03 | Supplier Payment Reminder | The system shall notify the merchant about upcoming supplier payments. | SYS | RO | SCR-NOTIF-01 | GAP-04 | Reminder lists suppliers with outstanding > 0 | P04 |
| FR-NOTIF-04 | Business Alert Notification | The system shall notify the merchant about relevant system-generated business alerts, such as: Dead stock; Significant sales changes; Cash-flow concerns; Other configured business alerts; Upcoming product demands for any specific trends (Example. Event calendar, prior event trends) | SYS / AI | RO | SCR-NOTIF-01 | FR-AI-03; RA-13; GAP-10 | Each alert type appears as notification and can be marked read (`read_at`) | P04 / P05 |

### 2.12 Reports & Analytics

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-REPORT-01 | Sales Reports | The system shall generate sales reports for selected time periods. The merchant shall be able to view: Daily sales; Weekly sales; Monthly sales; Custom date-range sales | M | RO | SCR-REP-01, SCR-REP-02 | ERR-REPORT-001..006 | Each period works; end ≥ start | P04 |
| FR-REPORT-02 | Expense and Purchase Reports | The system shall generate reports containing recorded expenses and purchases. | M | RO | SCR-REP-02 | RA-14 | Expenses and purchases listed and totalled per period | P04 |
| FR-REPORT-03 | Inventory Reports | The system shall provide reports on current inventory levels and product stock status. | M | RO | SCR-REP-02 | RA-14 | Stock per product with low/dead/normal status | P04 |
| FR-REPORT-04 | Customer Due Reports | The system shall generate reports showing outstanding customer dues. | M | RO | SCR-REP-02 | — | Customers with due > 0 and total | P04 |
| FR-REPORT-05 | Supplier Outstanding Reports | The system shall generate reports showing outstanding payments owed to suppliers. | M | RO | SCR-REP-02 | — | Suppliers with outstanding > 0 and total | P04 |
| FR-REPORT-06 | Business Analytics | The system shall provide analytical summaries based on: Sales; Expenses; Inventory; Customer dues; Supplier payments; Other recorded business data | M | RO | SCR-REP-01 | RA-14 | Summary cards per listed area for selected period | P04 |

### 2.13 Offline & Data Synchronization

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-SYNC-01 | Offline Transaction Support | The system shall allow the merchant to perform essential transaction-related operations when an internet connection is unavailable. The merchant shall be able to: Record manual transactions; View locally available customer information; View locally available inventory information; Record sales and purchases | M | A | Cross-cutting (SCR-TRANS-02, SCR-CUST-01, SCR-INV-02) | NFR-03 | All four work in airplane mode | P03 |
| FR-SYNC-02 | Local Data Storage | The system shall temporarily store relevant transaction and business data locally when the system is operating without an internet connection. | SYS | SI | — | Offline record fields 5.9; NFR-16.1 | Offline record has client UUID and PENDING status; survives app restart | P03 |
| FR-SYNC-03 | Data Synchronization | The system shall synchronize locally stored data with the central server when an internet connection becomes available. | SYS | SI | SCR-SYNC-01 | NFR-03.3; NFR-16.3 | Pending records upload automatically, oldest first | P06 |
| FR-SYNC-04 | Synchronization Consistency | The system shall ensure that successfully synchronized transactions are not duplicated or lost during the synchronization process. The system shall validate pending data before committing synchronized transactions to the central database | SYS | SI | SCR-SYNC-01 | NFR-16.2; Sync Conflict 6.5; ERR-SYNC-003..008 | Re-sending same UUID creates no duplicate; invalid data rejected with reason; conflicts flagged PENDING_REVIEW | P06 |
| FR-SYNC-05 | Offline Voice Transaction Storage | The system shall allow the merchant to record voice-based transactions when an internet connection is unavailable. The system shall: Process the recorded voice input into structured transaction data in JSON format; Temporarily store the generated JSON transaction data locally on the device; Preserve the transaction data until an internet connection becomes available; Automatically detect the availability of an internet connection; Upload the locally stored JSON transaction data to the server when connectivity is restored; Convert the successfully synchronized JSON data into a permanent transaction record in the system; Ensure that successfully synchronized transactions are not uploaded or recorded more than once. | M + AI + SYS | A / SI | SCR-AI-01, SCR-SYNC-01 | AS-08; NFR-15; AMB-15 | Offline voice → local JSON (data_type VOICE_TRANSACTION) → uploaded once → permanent transaction | P05 / P06 |

### 2.14 Data Management

| ID | Title | Original description | Role | Access | Screen | Dependencies | Acceptance criteria | Phase |
|---|---|---|---|---|---|---|---|---|
| FR-SEC-01 | Data Persistence | The system shall securely maintain customer, supplier, transaction, inventory, and financial records. | SYS | SI | — | NFR-04, NFR-10 | Data persisted in PostgreSQL with FK integrity and shop isolation | P06 |
| FR-SEC-02 | Data Backup | The system shall maintain appropriate backups of important shop data to reduce the risk of data loss. | SYS | SI (M: RO status) | SCR-DATA-01 | ERR-SEC-007; AMB-16 | Scheduled backups run and are restorable; failures report ERR-SEC-007 | P07 |

---

## Non-Functional Requirements

| ID | Original description | Category | Applies to | Verification | Phase |
|---|---|---|---|---|---|
| NFR-01.1 | The system shall display the merchant dashboard within 3 seconds when the server and database are available and the user has a stable internet connection. | Performance | SCR-DASH-01 | Timed test | P04/P06 |
| NFR-01.2 | The system shall display a transaction history page within 3 seconds for a query containing up to 1,000 transactions. | Performance | SCR-TRANS-01 | Load test 1,000 rows | P03/P06 |
| NFR-01.3 | The system shall save a manually entered transaction within 3 seconds after the user submits the transaction under normal network conditions. | Performance | SCR-TRANS-03 | Timed test | P03/P06 |
| NFR-01.4 | The system shall provide the result of a supported voice transaction processing request within 10 seconds when the required local AI model is available. | Performance | Voice pipeline | Timed test | P05 |
| NFR-01.5 | The system shall provide the result of an invoice OCR processing request within 15 seconds for an invoice image of up to 10 MB, subject to the available device hardware. | Performance | OCR pipeline | Timed test | P05 |
| NFR-02.1 | The online services of HishabAI shall maintain at least 99% availability per calendar month, excluding scheduled maintenance. | Availability | Backend | Monitoring | P07 |
| NFR-02.2 | The system shall notify the user when an online service is unavailable. | Availability | App shell | Manual test | P03 |
| NFR-02.3 | The system shall not delete locally stored unsynchronized transactions when the online service becomes unavailable. | Availability | Local store | Test | P03 |
| NFR-03.1 | The mobile application shall allow the merchant to create sales, purchases, expenses, customer payments, and credit transactions without an active internet connection. | Offline | Transactions, payments | Airplane-mode test | P03 |
| NFR-03.2 | The mobile application shall store offline transactions locally until synchronization is possible. | Offline | Local store | Test | P03 |
| NFR-03.3 | The system shall automatically synchronize unsynchronized transactions when an internet connection is restored. | Offline | Sync | Test | P06 |
| NFR-03.4 | The system shall mark each offline transaction with a synchronization status such as Pending, Synced, or Failed. Retry or Cancel if failed. | Offline | SCR-SYNC-01 | UI test | P03/P06 |
| NFR-03.5 | The system shall not create duplicate transactions when an offline transaction is synchronized more than once. | Offline | Sync API | Idempotency test | P06 |
| NFR-04.1 | The system shall require user authentication before allowing access to protected business data. | Security | All protected routes/APIs | Test | P02/P06 |
| NFR-04.2 | The system shall encrypt communication between the client application and backend services using HTTPS/TLS. | Security | Network | Config check | P06 |
| NFR-04.3 | The system shall store user passwords using a secure one-way password hashing algorithm and shall not store plaintext passwords. | Security | Backend auth | Code review | P06 |
| NFR-04.4 | The system shall terminate or require re-authentication for an inactive authenticated session after the configured session timeout. | Security | Session | Test (AMB-17) | P06 |
| NFR-04.5 | The system shall prevent a merchant from accessing another merchant's shop, customer, supplier, inventory, or transaction data. | Security | All APIs | Cross-tenant test | P06 |
| NFR-05.1 | The system shall restrict access to merchant business data to authenticated and authorized users. | Privacy | All APIs | Test | P06 |
| NFR-05.2 | The system shall not expose customer, supplier, transaction, or financial information to another merchant. | Privacy | All APIs | Cross-tenant test | P06 |
| NFR-05.3 | The system shall process designated AI voice and image data locally when the corresponding local AI component is available. | Privacy | ai_services | Review | P05 |
| NFR-05.4 | The system shall not send locally processed voice or invoice data to an external AI service unless the system explicitly requires such a service and the applicable user/business authorization has been provided. | Privacy | ai_services | Review (AMB-18) | P05 |
| NFR-06.1 | The mobile application shall provide a transaction-entry workflow that can be completed without requiring the merchant to enter unnecessary information. | Usability | SCR-TRANS-02 | UX review | P03 |
| NFR-06.2 | The system shall display the primary functions Sales, Purchase, Expense, Customer Due, Inventory, and Dashboard from the main navigation interface. | Usability | App shell | UI test | P02 |
| NFR-06.3 | The system shall use consistent navigation, button labels, and interaction patterns throughout the application. | Usability | Design system | Review | P02+ |
| NFR-06.4 | The system shall display an understandable error message when an operation cannot be completed. | Usability | All screens | Error-matrix test | P02+ |
| NFR-06.5 | The system shall require user confirmation before permanently saving AI-generated or OCR-extracted financial information. | Usability | SCR-TRANS-03, SCR-AI-04 | Test | P05 |
| NFR-06.6 | The system shall provide a simple and intuitive interface suitable for small-shop merchants with limited technical expertise. | Usability | All screens | UX review | P02+ |
| NFR-07.1 | The system shall allow the merchant to enter supported transaction information using Bangla voice input. | Language | Voice | Test | P05 |
| NFR-07.2 | The system shall display major user-facing transactions and business information in Bangla. | Language | All screens | l10n review | P02+ |
| NFR-07.3 | The system shall display AI-generated suggestions in Bangla when the merchant's selected language is Bangla. | Language | SCR-AI-05 | Test | P05 |
| NFR-07.4 | The system shall preserve Bangla text correctly in transaction, customer, supplier, and product records. | Language | DB/API (UTF-8) | Round-trip test | P03/P06 |
| NFR-08.1 | The system shall allow a merchant to create a supported transaction using voice input without requiring manual entry of every transaction field. | Min. entry | Voice | Test | P05 |
| NFR-08.2 | The system shall extract supported information such as product name, quantity, transaction type, amount, paid amount, and due amount from a valid voice input when the required information is present. | Min. entry | ai_services | Test set | P05 |
| NFR-08.3 | The system shall allow the merchant to edit extracted information before final confirmation. | Min. entry | SCR-AI-02 | Test | P05 |
| NFR-08.4 | The system shall allow the merchant to create or update inventory information using supported invoice image processing. | Min. entry | SCR-AI-04 | Test | P05 |
| NFR-09.1 | The system shall display AI-generated transaction information to the merchant before saving it as a final transaction. | AI verification | SCR-AI-02 | Test | P05 |
| NFR-09.2 | The system shall display OCR-extracted invoice information to the merchant before updating inventory or financial records. | AI verification | SCR-AI-04 | Test | P05 |
| NFR-09.3 | The system shall not treat unconfirmed AI/OCR output as final financial data. | AI verification | Backend | Test | P05/P06 |
| NFR-09.4 | The system shall indicate when AI/OCR processing cannot identify required information. | AI verification | SCR-AI-02, SCR-AI-04 | Test | P05 |
| NFR-10.1 | The system shall validate mandatory transaction fields before saving a transaction. | Integrity | Client + server | Test | P03/P06 |
| NFR-10.2 | The system shall reject transactions containing invalid numeric values, such as negative quantity or negative transaction amount where such values are not permitted by the business rules. | Integrity | Client + server | Test | P03/P06 |
| NFR-10.3 | The system shall maintain consistency between transaction records and corresponding inventory quantities. | Integrity | Backend | Test | P06 |
| NFR-10.4 | The system shall calculate customer outstanding amounts from the applicable transaction and payment records. | Integrity | Backend | Test | P06 |
| NFR-10.5 | The system shall maintain referential integrity between related database records. | Integrity | DB | FK constraints | P06 |
| NFR-11.1 | The system shall preserve a transaction after successful confirmation even if the user subsequently loses internet connectivity. | Reliability | Local store | Test | P03 |
| NFR-11.2 | The system shall not create a second transaction when a previously submitted transaction is retried because of a network failure. | Reliability | API idempotency | Test | P06 |
| NFR-11.3 | If synchronization fails, the system shall retain the unsynchronized transaction and retry synchronization when connectivity becomes available. | Reliability | Sync | Test | P06 |
| NFR-11.4 | The system shall report synchronization failures to the user when automatic synchronization cannot be completed. | Reliability | SCR-SYNC-01 | Test | P06 |
| NFR-12.1 | The backend architecture shall support an increasing number of merchants without requiring changes to the core business logic. | Scalability | Backend | Review | P06 |
| NFR-12.2 | The database shall support multiple shops with logically separated merchant data. | Scalability | DB (`shop_id`) | Review | P06 |
| NFR-12.3 | The system architecture shall allow AI processing, database services, and backend services to be scaled independently when system demand increases. | Scalability | Architecture | Review | P07 |
| NFR-12.4 | The system shall support increasing transaction and inventory data without requiring changes to the database structure for each new merchant. | Scalability | DB | Review | P06 |
| NFR-13.1 | The system shall separate major components into modules including authentication, transaction management, customer management, supplier management, inventory, AI/OCR processing, notifications, and reporting. | Maintainability | Repo structure | Review | All |
| NFR-13.2 | Changes to one functional module shall not require modification of unrelated modules unless a documented dependency exists. | Maintainability | Code | Review | All |
| NFR-13.3 | The source code shall follow a consistent coding standard defined by the development team. | Maintainability | Code | `flutter analyze`, linters | All |
| NFR-13.4 | The project shall maintain documentation for major APIs, database structures, configuration requirements, and deployment procedures. | Maintainability | docs/ | Review | P07 |
| NFR-14.1 | The mobile application shall support Android devices running the minimum Android version defined by the project development team. | Compatibility | Android | Device test (AMB-19) | P07 |
| NFR-14.2 | The system shall support camera input for invoice scanning on Android devices that provide a compatible camera. | Compatibility | SCR-AI-03 | Device test | P05 |
| NFR-15.1 | The system shall support local processing for the configured voice recognition and OCR/image-processing models. | Local AI | ai_services | Test | P05 |
| NFR-15.2 | The system shall display an error message when the required local AI model is unavailable. | Local AI | SCR-AI-01, SCR-AI-03 | Test | P05 |
| NFR-15.3 | The system shall not save incomplete AI-generated transaction information as a final transaction. | Local AI | Backend/UI | Test | P05 |
| NFR-15.4 | The system shall allow the merchant to manually enter the required information when AI processing fails. | Local AI | SCR-AI-02 → SCR-TRANS-02 | Test | P05 |
| NFR-16.1 | The system shall assign a unique identifier to each transaction created offline. | Sync | Local store | Test | P03 |
| NFR-16.2 | The synchronization process shall use the unique transaction identifier to prevent duplicate records. | Sync | Sync API | Test | P06 |
| NFR-16.3 | The system shall synchronize pending records in chronological order unless a defined business rule requires another order. | Sync | Sync | Test | P06 |
| NFR-16.4 | The system shall record the synchronization status of each offline record. | Sync | Local store | Test | P03 |
| NFR-17.1 | The system shall record the creation, modification, and deletion of important business records where audit logging is required. | Audit | Backend | Test | P06 |
| NFR-17.2 | Each audit record shall contain the user identifier, action type and timestamp. | Audit | DB | Review (GAP-11) | P06 |
| NFR-17.3 | Audit records shall not be editable through the normal merchant interface. | Audit | UI/API | Test | P06 |
| NFR-18.1 | The mobile application shall use readable text and clearly identifiable controls for primary functions. | Accessibility | Design system | Review | P02+ |
| NFR-18.2 | The system shall provide confirmation before irreversible actions such as permanent deletion of a business record. | Accessibility | Shared dialog | Test | P02+ |
| NFR-18.3 | The system shall display validation errors next to or near the corresponding input field. | Accessibility | Form fields | Test | P02+ |
| NFR-19.1 | The system shall label cash-flow predictions as estimates. | AI prediction | SCR-FIN-01 | UI test | P05 |
| NFR-19.2 | The system shall not represent a cash-flow prediction as a guaranteed future financial result. | AI prediction | SCR-FIN-01, insights | Copy review | P05 |
| NFR-19.3 | The system shall use available historical business data as input for cash-flow estimation. | AI prediction | ai_services | Review | P05 |
| NFR-19.4 | The merchant shall remain responsible for reviewing AI-generated suggestions before using them for business decisions. | AI prediction | SCR-AI-05/06 disclaimer | Copy review | P05 |

### Constraints carried as requirements (§1.7)

1.7.1 offline-first · 1.7.2 limited technical skills (simple navigation, Bangla UI, large controls, voice, minimum typing, clear confirmation, simple errors) · 1.7.3 AI/OCR accuracy (edit before confirm) · 1.7.4 device resources · 1.7.5 privacy (avoid storing raw voice/image unnecessarily) · 1.7.6 financial integrity (validation, duplicate prevention, consistent IDs, DB transactions, sync, audit) · 1.7.7 predictions as estimates · 1.7.8 out of scope: lending, payment gateway, automated supplier ordering, distributor integration, aggregated market intelligence, enterprise multi-business, advanced compliance.
