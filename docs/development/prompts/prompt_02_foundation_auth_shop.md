# Prompt 02: Foundation, Authentication & Shop Setup (replaces "Customer Panel UI")

The SRS defines no customer user (GAP-01, ADR-005), so this phase builds the shared foundation that every Merchant screen needs.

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
1. **Dependencies (minimal, per `development_rules.md`; record in ADR-006):**
   - SDK only: routing via `Navigator` + `onGenerateRoute` guards; state via `ChangeNotifier`/`ValueNotifier` + `ListenableBuilder`; localization via `flutter_localizations` + `intl` (SDK-pinned).
   - External, only if needed this phase: one SQLite package for the local store (`sqflite`) and `flutter_secure_storage` for tokens.
   - Nothing else without a new ADR.
2. **core/theme:** tokens from `docs/ui/panel_architecture.md` §4; bundle a Bangla font in `assets/fonts/`.
3. **core/localization:** bn/en ARB; language persisted locally.
4. **core/widgets:** AppButton, AppTextField, AmountField, DateField, MoneyText, StatCard, ConfirmDialog, StateView, OfflineBanner, SyncBadge.
5. **core/routing:** guards (no session → Login; no shop → Shop setup; else Shell). Shell with 5 tabs + centre Voice FAB (placeholder routes for later phases).
6. **core/storage:** local DB bootstrap and secure token storage. **core/network:** API client interface; mock implementation until P06.
7. **Screens:** SCR-AUTH-01..04, SCR-SHOP-01, SCR-SHOP-02, SCR-DASH-01 (layout with placeholder values), SCR-SET-01 (language + logout only).
8. Validation exactly as in `docs/ui/screen_specifications.md` (field limits per AMB-05/06/07).

## Out of scope
Backend, real auth server, business screens (P03+), AI.

## Tests
Validators (mobile, email, password, shop hours), route guards, login/registration form error display, language switch.
