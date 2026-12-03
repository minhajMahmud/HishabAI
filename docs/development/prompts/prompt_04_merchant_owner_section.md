# Prompt 04: Merchant Panel, Owner-level Section (replaces "Shop Owner Panel UI")

Shop Owner = Merchant (ADR-003). This phase completes the owner-level screens inside the same panel. It is not a separate panel.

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
Screens: SCR-DASH-01 (real figures), SCR-FIN-02, SCR-REP-01, SCR-REP-02, SCR-NOTIF-01, SCR-DATA-01, SCR-SET-01 (complete: AI consent toggle, account).

- Dashboard figures per FR-FIN-01; cash balance per AMB-12; "upcoming supplier payments" = outstanding until Q-04/GAP-04 is decided.
- P&L per AMB-13 (COGS from price history).
- Reports FR-REPORT-01..06; no export (GAP-12).
- Local notification generation for low stock; customer due/supplier reminders from outstanding balances.

## Tests
Dashboard and P&L against fixture data; report date-range validation (ERR-REPORT-001..003); notification created when stock ≤ minimum.
