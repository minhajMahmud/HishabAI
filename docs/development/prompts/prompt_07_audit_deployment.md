# Prompt 07: Final SRS Audit & Deployment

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
- Walk every FR/NFR in `docs/requirements/srs_requirements_analysis.md`; mark Pass/Fail with test evidence; fix or log gaps.
- Docs: `docs/api` (OpenAPI export), `docs/database` (ERD), `docs/deployment` (runbook), `docs/testing` (report).
- Backups (FR-SEC-02), monitoring for 99 % availability (NFR-02.1), HTTPS, env config from `.env.example`.
- Android release build; minimum SDK decided (NFR-14.1, AMB-19).
