# Prompt 03: Merchant Panel, Operations

## Read first (mandatory)
1. `docs/SRS.pdf`
2. `docs/architecture/project_structure.md`, `architecture_overview.md`, `module_architecture.md`, `architecture_decision_records.md`
3. `docs/development/implementation_progress.md`, `implementation_roadmap.md`
4. `docs/requirements/*.md` and `docs/ui/*.md`
5. `docs/development/development_rules.md` (minimal dependencies, git-safe, isolated changes)

## Rules
- Do not reorganize the repo or create new top-level/feature modules. Files go in the paths listed in `docs/ui/panel_architecture.md`.
- Only one human role exists: Merchant (ADR-003). Do not build Customer or Admin panels.
- Every screen cites its SCR-ID and SRS IDs in a one-line doc comment.
- Reuse `core/widgets` and `core/theme`; do not duplicate widgets.
- Strings via localization (bn default, en); error texts keyed by SRS error ID.
- Delete a `.gitkeep` when the first real file lands in its folder.
- When done: `flutter analyze` clean, `flutter test` green, update `project_structure.md` and `implementation_progress.md`, and add ADRs for any new dependency or pattern.

## Scope
Screens: SCR-CUST-01..04, SCR-TRANS-01..04, SCR-INV-01..05, SCR-SUP-01..03, SCR-PAY-01..03, SCR-SYNC-01.

- Local-first repositories (`sqflite`, the first new dependency, needs ADR-007; follow ADR-006 patterns: ChangeNotifier controllers, constructor injection, Mock/real repository split) for customers, suppliers, products, transactions, items, payments, ledger entries, inventory movements, price history, adjustments, offline queue. Every write gets a client UUID and sync status PENDING (NFR-16.1).
- Calculations in domain/usecases, never in widgets: due = total − paid; ledger `balance_after`; stock = Σ movements; supplier outstanding; low stock (≤ minimum); dead stock (≥ 21 days no sale).
- Walk-in vs customer sale (RA-03); supplier transactions in the main list (RA-11); price update writes history (RA-08); due adjustment needs password re-entry (AMB-11).
- Transaction types per AMB-09; correction/cancel rule per AMB-10.
- All atomic: one confirm updates transaction, items, stock, ledger and queue in one DB transaction.

## Resolve first
Q-01 (meaning of red highlights). If unanswered, keep every requirement (working assumption).

## Tests
Unit: FR-INV-02 oil example (10 − 3 = 7), FR-PAY-02 example (4,000 − 2,000 = 2,000), paid > total rejected, stock never negative, deactivate with due blocked, idempotent confirm. Widget: manual sale → confirmation → ledger.
