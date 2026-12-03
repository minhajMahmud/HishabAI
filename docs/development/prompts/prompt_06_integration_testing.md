# Prompt 06: Backend Integration & Testing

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
- FastAPI routers/services/repositories per `module_architecture.md`; PostgreSQL schema + Alembic migrations in `database/migrations` (include GAP-06/07/08/09/11 tables).
- JWT auth, password hashing, inactivity timeout, shop-ownership authorization on every query (NFR-04.5).
- `POST /sync/batch`: idempotent by client UUID, chronological, validation, conflicts → PENDING_REVIEW.
- Audit log (NFR-17). Wire ai_services (Whisper, parser, OCR, BI) behind `integrations/`.
- Replace Flutter mock data sources with the API client; keep local-first behaviour.

## Tests
Cross-shop access denied; duplicate sync creates nothing; retry after network failure creates one transaction; NFR-01 timings; Bangla round-trip.
