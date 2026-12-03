# HishabAI Design System (Flutter)

Code: `lib/core/theme/app_theme.dart` (tokens + `ThemeData`), `lib/core/widgets/` (shared components).

## Panels this applies to
The SRS defines one human role, the Merchant (Shop Owner = Merchant, ADR-003), so there is one panel: the Merchant Panel.
- **AI** is a system service (ADR-004). Its screens live inside the Merchant Panel: voice entry, invoice scan, insights and cash-flow forecast.
- **Customer panel (prototype, Phase 3).** Not in SRS Draft-1; user-approved. See `docs/ui/panel_architecture.md` §2.2. No Admin panel (Q-03).
- **No chat-style AI assistant.** The SRS has no conversational feature, so none was added.

## Roles and navigation (Phase 2)
- `RoleNavigation` (`core/routing/role_navigation.dart`) is the single source of truth for the destinations and "More" entries of each role. `AppRouter` uses it to guard the named routes `/shop-profile` and `/settings`.
- **Shop Owner** (live): Home, Transactions, Voice, Khata, More, with every menu entry.
- **Merchant** (configured, not reachable until login assigns roles): Transactions, Khata, Inventory, More (suppliers, payment history, sync, settings).
- **Customer** (live after phone verification): Home, Purchases, My ledger, Profile. No "More" menu. Shop switcher in the Home app bar when 2+ shops are linked. "Pay online" is shown disabled with a "coming soon" tooltip.
- `AdaptiveNavigationScaffold` (`core/widgets/adaptive_navigation.dart`) renders any role's destinations.

## Tokens
| Group | Tokens |
|---|---|
| Colour (`AppColors`) | `primary` `#C8102E`, `primaryDark` `#990B22`, `primaryDeep` `#7F091C`, `primaryLight` `#FFF1F2`, `surfaceAlt` `#F1F5F9`, `due` `#DC2626`, `warning` `#D97706`, `success` `#16A34A`, `info` `#0284C7`, `background` `#F8FAFC`, `surface` `#FFFFFF`, `outline` `#E2E8F0`, `text` `#0F172A`, `textMuted` `#64748B` |
| Spacing (`AppSpacing`) | 4 / 8 / 12 / 16 / 24 / 32 |
| Radius (`AppRadius`) | 8 / 12 / 16 / 24 / 28 (`header`) |
| Elevation & Shadows (`AppElevation`, `AppShadows`) | 0 / 1 / 3 / 6; flat bordered cards (`0` + `#E2E8F0`), elevated hero summary card (`BoxShadow` soft slate lift) |
| Icon size (`AppIconSize`) | 18 / 24 / 32 / 56 |
| Motion (`AppMotion`) | fast 150 ms, medium 250 ms, slow 350 ms, stagger 40 ms; curves `easeOutCubic` and `easeInOutCubic`; `AppMotion.reduced(context)` |
| Typography (`AppTypography`) | Material 3 type scale with bundled `Noto Sans Bengali` fallback; `AppTypography.money()` adds `tabularFigures()` and bold weight |
| Breakpoints (`AppBreakpoints`) | 600 / 840 (navigation rail) / 1200 (extended rail); max content width 1080 |

- **Fonts.** Bundled `Noto Sans Bengali` (`assets/fonts/`) with tabular figures for financial amounts.
- **Theme.** Light only (no dark mode requirement in SRS).
- **Shared FinTech Components (`core/widgets/`):** `FintechHeader` (rounded-bottom gradient header with shop/role badge, sync pill, and overlapping hero slot), `ReceivablePayableCard` (split receivable vs payable summary card), `FilterPillBar` (dark-ink selected pills), `StatusPill` (semantic badge), `QuickActionTile` (tinted rounded-2xl icon container), `StatCard`, `StateView`, `AppSearchField`, `AppButton`, `AppTextField`, `ConfirmDialog`, `EstimateLabel`.

## Layout
- **Phone (< 840 dp):** `NavigationBar` with 5 destinations. The selected destination shows a filled icon and bold label.
- **Tablet and desktop (≥ 840 dp):** `NavigationRail`, extended with labels at ≥ 1200 dp. Content is centred and width-capped by `ResponsiveContent`:

  | Screen type | Width cap |
  |---|---|
  | Dashboard | 1080 |
  | Lists | 900 |
  | Menus | 760 |
  | Voice | 640 |
  | Forms (`FormBody`) | 480 |

- **Dashboard order:** today's sales summary (largest element) → quick actions → today's figures → business position → low stock → insights.
  - Grids use `maxCrossAxisExtent` with fixed tile heights, so cards never become tall, empty boxes.
- **More tab:** grouped into three sections (Run your business; Accounts & analysis; Data & account) with `SectionHeader`.

## Icons
Material Icons only: outlined when inactive, filled when selected.

| Use | Icons |
|---|---|
| Navigation | dashboard, receipt_long, mic, menu_book, more_horiz |
| Transaction kinds | sale `point_of_sale`, purchase `shopping_cart`, expense `payments` (each in its own tinted avatar) |
| Inventory | `warehouse` |
| Reports | `analytics` |
| Insights | `auto_awesome` |

Every icon-only button has a tooltip.

## Motion
| Where | What | Duration |
|---|---|---|
| Buttons and quick-action tiles | `PressFeedback`: scale to 97 % while pressed, plus the Material ripple | 150 ms |
| Every pushed route | `AppPageTransitionsBuilder`: fade + 3 % slide-up | default route duration |
| Tab switch | `AnimatedSwitcher` cross-fade | 250 ms |
| Dashboard cards, list items, insight cards, menu sections, state views, login form | `FadeSlideIn`, staggered by index (capped at 8) | 350 ms |
| Money figures (summary card, stat cards) | `AnimatedNumberText` count-up | 600 ms |
| Voice entry | `VoiceActivityIndicator`: pulse rings and waveform while listening, spinner while processing, animated icon swap | 1.4 s loop, only while listening |
| Navigation indicator | Material 3 built-in | — |

Rules:
- When reduced motion is requested (`MediaQuery.disableAnimations`), every animation above shows its end state immediately.
- Each controller is disposed with its widget. One-shot controllers run once; the voice controller stops when listening ends.

## States and feedback
- `StateView` covers loading, empty and error, with an optional retry action.
- Destructive actions use `showConfirmDialog`.
- Snackbars are floating.
- Lists show readable dates (`02/12/2026 · 16:06`, from `core/utils/formatters.dart`) and plain-language sync states ("Waiting to sync", "Synced", "Sync failed") instead of codes.

## Visual review
`UI_SNAPSHOTS=/abs/dir flutter test test/ui_snapshot_test.dart` renders the Shop Owner tabs at 390×844, 1024×768 and 1440×900, and the Customer screens at those sizes plus 360×640,, and saves the PNGs to that folder. In these renders, shadows appear as hard dark rings. This is a test-renderer artefact; devices draw soft shadows. Latin text in app-bar titles renders as boxes for the same reason (the title style has no font family in tests).
