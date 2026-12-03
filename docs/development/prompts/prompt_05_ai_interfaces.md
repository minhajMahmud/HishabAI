# Prompt 05: AI Interfaces

AI is a service (ADR-004). Build the merchant-facing AI screens and the service **contracts**. The real models come in P06 unless decided otherwise.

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
Screens: SCR-AI-01..06, SCR-FIN-01.

- Define request/response schemas matching SRS 5.1–5.8 and 4.8/6.9 in `ai_services/shared` and the Flutter `data/models`.
- Flutter calls the backend only (never a model directly from a widget). Use a mock data source that returns sample drafts.
- FR-TRANS-06 behaviours: say again (unclear), field-specific clarification (missing, RA-05), low confidence blocks continue, unknown product/customer warning.
- OCR verification asks for the selling price per line (RA-09).
- Offline voice per decision on Q-06 / AMB-15; record an ADR.
- Estimates labelled (NFR-19); Bangla insights (NFR-07.3); manual fallback (NFR-15.4).

## Tests
Draft never saved without confirmation; each FR-TRANS-06 condition; estimate label present; OCR confirm creates one purchase.
