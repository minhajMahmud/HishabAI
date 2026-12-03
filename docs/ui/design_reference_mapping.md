# HishabAI UI/UX Design Reference Mapping

## Purpose and scope

This document records external design patterns used to guide HishabAI. References are analysis only; no proprietary assets, source code, or branded visual styling are copied.

The existing Flutter app implements one Merchant portal based on SRS Draft-1. A separate Customer, Merchant, and Shop Owner portal scope has since been approved. The target role mapping is recorded in [panel_architecture.md](./panel_architecture.md); new Customer identity and online-payment requirements still need an SRS amendment and backend design.

## Shared design direction

- Use the crimson palette (green only for small receivable/positive indicators), semantic credit/debit colors, Bengali-capable typography, 4-point spacing scale, 48 dp touch-target baseline, and shared widgets in `core/theme/` and `core/widgets/`.
- Use Material 3 as the Flutter component foundation. Keep the existing five-destination bottom navigation on compact screens; adapt to a navigation rail on larger windows instead of showing both at once.
- Adapt layouts to safe areas, orientation, text scaling, and available width. Prefer readable content widths and a clear hierarchy over stretching dense financial data across wide screens.
- Use cards to group related summary information and actionable resource lists for records that navigate to details. Use tables only when comparing dense datasets benefits from a tabular layout.
- Keep financial amounts, due/credit meaning, selected shop context, and action consequences explicit. AI-generated financial changes remain drafts until a human confirms them.

## Reference-to-implementation mapping

| Reference | Pattern examined | Target panel | HishabAI adaptation | Related requirement |
|---|---|---|---|---|
| [Material Design 3 Navigation Bar](https://m3.material.io/components/navigation-bar/guidelines) and [Navigation Rail](https://m3.material.io/components/navigation-rail/guidelines) | Compact bottom navigation; rail for larger windows; transform between them without displaying both simultaneously | All portals | **Implemented (Phase 2):** `AdaptiveNavigationScaffold`. Below 840 dp: bottom bar. 840–1199 dp: rail with labels. From 1200 dp: persistent extended sidebar with the shop name. It never shows a bar and a rail together. Destinations come from `RoleNavigation` per role | Existing NFR-06.2; separate portal navigation needs SRS amendment |
| [Apple HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout) | Adapt to device size, orientation, safe areas, text size, and locale; preserve readable content composition | All panels | Apply to Flutter's cross-platform layouts rather than copying platform-specific controls; validate Bengali/English and text scaling | Existing NFR-18 and responsive requirements in `panel_architecture.md` |
| [Figma Community: Finance mobile templates](https://www.figma.com/community/mobile-apps/finance) | Clear account/balance hierarchy, transaction activity, readable financial data, reusable patterns | Customer | Keep shop identity visible; show only the customer's own activity for the currently selected linked shop; avoid mixing activity from different shops | Customer buying history is user-approved target scope; SRS requirement ID pending |
| [Mobbin: Transaction History](https://mobbin.com/explore/screens/ccc66f0d-9993-46b7-aa27-623fa37bc60a) | Scannable chronological activity, familiar transaction rows, useful filtering | Customer | Adapt transaction rows to HishabAI's Bangla/English labels, local currency, and selected-shop context; no cross-customer or cross-shop leakage | Customer buying history is user-approved target scope; SRS requirement ID pending |
| [Shopify Polaris: Resource List](https://shopify.dev/docs/api/app-home/latest/patterns/compositions/resource-list) and [Polaris](https://polaris.shopify.com/) | Searchable/filterable record lists that navigate to detail; cards for grouping; tables for dense comparison | Merchant and Shop Owner | Keep customer, supplier, product, and transaction rows actionable and concise; group owner metrics without turning every item into a card | Existing FR-CUST, FR-TRANS, FR-INV, FR-SUP, FR-REPORT; role separation needs SRS amendment |
| [Maersk Design System: Conversational AI](https://designsystem.maersk.com/ai/guidelines/conversational-ai/) | Visible AI identity, clear separation of user/AI messages, voice/transcription feedback, cancel/clarify paths, confirmation for critical actions | Shop Owner AI workflows | Preserve editable voice/OCR drafts, visible processing/transcription states, manual fallback, and explicit human confirmation before financial writes | Existing FR-TRANS-01/03/06, FR-OCR-01..03, FR-AI-01..04, NFR-09 |

## Screen-level mapping

| Screen / family | Reference pattern | Adaptation for HishabAI | Related SRS requirement |
|---|---|---|---|
| Shop Owner dashboard (`SCR-DASH-01`) | Material 3 adaptive layout; Polaris cards for grouped summaries | Preserve quick sale/purchase/expense actions, due/inventory shortcuts, financial cards, low-stock list, and insight link; address wide-screen navigation | FR-FIN-01, FR-INV-03, FR-AI-01, NFR-06.2, NFR-01.1 |
| Merchant customer records (`SCR-CUST-01..04`) | Polaris Resource List; concise ledger activity rows | Keep search/list/detail actions distinct from a customer's own portal; preserve shop-scoped ledger and payment actions | FR-CUST-01..04, FR-PAY-02, FR-PAY-05 |
| Merchant transactions (`SCR-TRANS-01..04`) | Resource lists and chronological activity patterns | Keep transaction type, amount, date, and status scannable; preserve explicit review/confirmation before writes | FR-TRANS-02..05 |
| Inventory and suppliers (`SCR-INV-01..05`, `SCR-SUP-01..03`) | Polaris actionable resource lists and detail navigation | Prioritize stock level, due/outstanding status, and safe action entry points; do not use dense tables for mobile record navigation | FR-INV-01..06, FR-SUP-01..04 |
| Owner finance and reports (`SCR-FIN-01..02`, `SCR-REP-01..02`) | Polaris summary cards and data comparison patterns | Group financial summaries, label estimates, and reserve tables for report comparisons that benefit from aligned columns | FR-FIN-01..03, FR-REPORT-01..06 |
| Shop Owner AI workflows (`SCR-AI-01..06`) | Maersk conversational AI patterns | Keep AI identity visible, show transcript/draft feedback, allow correction/fallback, and require human confirmation before financial writes | FR-TRANS-01/03/06, FR-OCR-01..03, FR-AI-01..04, NFR-09 |
| Customer shop selector and buying history (new target) | Figma finance patterns; Mobbin transaction-history pattern | Clearly identify the selected shop; show only the authenticated customer's history for that shop; prevent cross-shop mixing | User-approved scope; SRS requirement ID pending |
| Customer online payment (new target) | Figma payment-flow patterns | Do not implement or present a working payment action until provider, authorization, amount/fee disclosure, lifecycle, and server integration are specified | User-approved intent; SRS and provider details pending |

## Panel-specific notes

### Customer

- Target: customer switches among linked shops, views their own buying history for the selected shop, and submits an online payment.
- Present the active shop clearly and scope every history query and payment to that shop and customer.
- Do not imply that an online payment is available until an approved provider, authentication/linking flow, payment lifecycle, and server API are defined. No payment gateway is currently integrated.
- Apple Pay / provider-specific controls are not assumed by this research.

### Merchant

- Target: daily operations including transactions, customer/supplier records, inventory, payment recording/history, and synchronization.
- Favor fast access to the existing operation workflows and scannable resource lists; retain explicit confirmation before committing financial changes.
- Exact staff membership, authentication, and action-level restrictions remain unspecified.

### Shop Owner

- Target: all Merchant operations plus shop profile, finance, reports, settings, backup, notifications, and current AI workflows.
- Keep business summaries grouped and actionable; show estimates with their existing estimate labels and explanatory context.
- The current dashboard combines owner-level metrics/insights with operational shortcuts. Its final placement or role-specific composition remains unresolved.

## Phase 2 shared foundation: references to components

Material 3 is the primary foundation. Polaris, Mobbin and Figma Community informed dashboard and finance patterns; no assets or code were copied.

| Reference | Design pattern | Component in HishabAI | Adaptation | Related requirement |
|---|---|---|---|---|
| [Material 3: color roles](https://m3.material.io/styles/color/roles), [type scale](https://m3.material.io/styles/typography/type-scale-tokens), [shape](https://m3.material.io/styles/shape/overview), [elevation](https://m3.material.io/styles/elevation/overview) | Token-based theming | `core/theme/app_theme.dart`: `AppColors`, `AppSpacing`, `AppRadius`, `AppElevation`, `AppTypography`, `AppIconSize`, `AppBreakpoints` | Green seed colour with semantic due/warning/success/info colours. Flat cards (elevation 0 + outline). Bangla font fallback. Tabular figures for money. Light theme only (no SRS dark-mode requirement) | NFR-06, NFR-18 |
| [Material 3: motion](https://m3.material.io/styles/motion/overview) and [easing and duration](https://m3.material.io/styles/motion/easing-and-duration/tokens-specs) | Short, purposeful transitions; standard easing | `AppMotion`, `AppPageTransitionsBuilder`, `FadeSlideIn`, `AnimatedNumberText`, `PressFeedback`, tab cross-fade in `AdaptiveNavigationScaffold` | 150–350 ms with ease-out cubic. Staggered entrance capped at 8 items. Reduced-motion setting honoured. No animation package | NFR-01 (responsiveness) |
| [Material 3: navigation bar](https://m3.material.io/components/navigation-bar/guidelines), [rail](https://m3.material.io/components/navigation-rail/guidelines), [canonical layouts](https://m3.material.io/foundations/layout/canonical-layouts/overview) | Bar→rail→sidebar by window size class; filled icon for the active destination | `AdaptiveNavigationScaffold`, `NavDestination`, `RoleNavigation` | Destinations per role from the approved portal mapping (panel_architecture §2.6). Every destination has a tooltip | NFR-06.2 |
| [Polaris: resource list](https://polaris.shopify.com/components/lists/resource-list) and [Polaris: page](https://polaris.shopify.com/components/layout-and-structure/page) | Searchable record lists; page/section headers; width-limited page content | `AppSearchField`, `SectionHeader`, `ResponsiveContent` | Search with a clear button. Section headers group the dashboard and More menu. Content caps: dashboard 1080, lists 900, menus 760, voice 640, forms 480 | FR-CUST-02, FR-TRANS-04 |
| [Mobbin: transaction history](https://mobbin.com/explore/screens/ccc66f0d-9993-46b7-aa27-623fa37bc60a) | Chronological rows with type icon, counterparty, time, amount | `shared/widgets/transaction_list_item.dart` | Tinted icon per kind (sale, purchase, expense). Readable date/time. Plain-language sync state. A cancelled transaction keeps its row with a struck-through amount | FR-TRANS-04, FR-SYNC-03 |
| [Figma Community: finance](https://www.figma.com/community/mobile-apps/finance) and [Polaris: card](https://polaris.shopify.com/components/layout-and-structure/card) | One dominant balance figure, then grouped metric cards | `StatCard` (dashboard card), dashboard summary card | Solid primary summary card for today's sales; fixed-height metric cards in a max-extent grid; amounts count up | FR-FIN-01, FR-INV-03 |
| Material 3: [empty states / progress indicators](https://m3.material.io/components/progress-indicators/overview), [dialogs](https://m3.material.io/components/dialogs/overview) | Clear empty, loading and error feedback; confirmation for consequential actions | `StateView` (loading, empty, error with retry), `showConfirmDialog`, `FormError`, floating snackbars | State views fade in. Error IDs map to SRS messages | NFR-08 |

### Shared component inventory

| Requested component | Implementation |
|---|---|
| App bar | Themed Material `AppBar`, one per page (top application bar on every size) |
| Sidebar / bottom navigation | `AdaptiveNavigationScaffold` (`core/widgets/adaptive_navigation.dart`) |
| Page header | `SectionHeader` (`core/widgets/responsive.dart`) |
| Dashboard card | `StatCard` |
| Primary / secondary button | `AppButton` (`outlined: true` = secondary), with `PressFeedback` |
| Icon button | Material `IconButton`; tooltip required by convention (checked in review) |
| Search field | `AppSearchField` |
| Text input | `AppTextField` |
| Transaction list item | `TransactionListItem` |
| Empty / loading / error state | `StateView`, `StateView.loading` |
| Confirmation dialog | `showConfirmDialog` |
| Animated content container | `FadeSlideIn`, `AnimatedNumberText` |

## Phase 3+ screen reference mapping

Source honesty: TallyKhata, Khatabook and OkCredit entries are based on their **public websites and store listings only**. No in-app screens were inspected (no accounts were used). Patterns attributed to them are the publicly described workflows (customer khata, "gave/got" entries, due reminders), not copied screens.

| Screen | Reference (source seen) | Pattern | Why useful | HishabAI adaptation | SRS | Flutter approach |
|---|---|---|---|---|---|---|
| Customer khata details (`SCR-CUST-03`) | TallyKhata, Khatabook (public sites) | One large due figure; two opposed actions "gave on credit" / "got payment"; history below | Paper-khata mental model; no accounting terms needed | Red **বাকিতে দিলাম** opens a credit sale for this customer; white outlined **টাকা পেলাম** with green icon/label opens payment receipt; text labels plus icons, never colour alone | FR-CUST-02..04, FR-PAY-02 | `CustomerDetailsScreen`, `CustomerLedgerList` |
| Customer ledger (`SCR-CUST-04`) | Khatabook (public site); paper khata | Two amount columns (gave / got) with running balance | Direction is readable at a glance | Newest first; due after each entry; sync status per row | FR-CUST-04, FR-PAY-05 | `CustomerLedgerList` |
| Khata list (`SCR-CUST-01`) | Polaris resource list | Search, sort, filter over concise rows | Fast lookup in long lists | Search by name/mobile, sort by highest due or name, "with due only" filter | FR-CUST-02 | `CustomerListScreen` |
| Owner dashboard (`SCR-DASH-01`) | Polaris cards; M3 adaptive layout | Dominant figure, grouped metrics, quick actions | Owner sees position first | Quick-action order depends on business type (presentation only) | FR-FIN-01, NFR-06.2 | `DashboardScreen`, `BusinessTypeProfile` |
| Reports (`SCR-REP-01/02`) | Stripe dashboard (public site); M3 data viz | Simple bar trend with labelled values | Trends are easier as bars than tables | Daily sales bars from real report data; values also listed as text for screen readers | FR-REPORT-01..06 | `BarChart` (`CustomPaint`, no package) |
| AI voice / text entry (`SCR-AI-01`) | Maersk conversational AI guidelines | Visible AI identity, input → draft → confirm | Prevents silent financial writes | Typed sentence is parsed by `/voice/parse` into an editable draft; confirmation required; no fake recording | FR-TRANS-01/03/06, NFR-09 | `VoiceTransactionScreen`, `ApiVoiceTransactionDataSource` |
| Customer portal (home, purchases, ledger, profile) | Figma finance templates; Mobbin transaction history | Balance first, then activity | Customer sees only own data per shop | Shop switcher; online payment shown disabled | Pending SRS amendment | `features/customer_portal/` |

## Current review observations

- **Navigation:** adaptive shell tested (`test/core/navigation_test.dart`): bottom bar at 390 dp, rail at 1000 dp, extended sidebar at 1400 dp. Breakpoints stay 600/840/1200 (M3 window classes).
- **Roles:** Shop Owner, Merchant (shop staff) and Customer are assigned at registration. A Merchant works in a shop once its owner adds the Merchant's mobile number (More → Staff). Sync is push-only, so entries do not yet appear across devices.
- **Customer portal:** home, purchases, purchase detail, ledger/payments and profile are implemented and covered by `test/customer_portal_test.dart` and customer snapshots at 360/390/1024/1440 dp.
- **Not supported by backend (not shown in UI):** product expiry, product image, SKU, "super shop" business type, customer-facing notifications, online payment.
- **Voice:** recorded with the `record` package (mono 16 kHz AAC), uploaded to `/voice/transcriptions`, and deleted from the device before the draft opens. Typed text uses `/voice/parse`. Noto Sans Bengali (OFL) is bundled in `assets/fonts`.
- **Not tested:** screen readers (TalkBack/VoiceOver), large text-scale settings, contrast measurement, performance on a physical low-end device, Flutter web in a real browser.

---

## FinTech UI/UX Upgrade Pass (2026-12-03)

External references researched prior to implementation:
- **Material Design 3 (`m3.material.io`):** Card hierarchy (elevated primary hero card vs flat outlined resource cards), `secondaryContainer` pill navigation indicator, 48 dp minimum touch targets, semantic error/success tonal containers.
- **Shopify Polaris (`polaris.shopify.com`):** `MetricsCard` composition (title + tinted icon + tabular figure), `ResourceList` / `ResourceItem` rows with avatars, sorting/filtering pills, and POS touch-friendly quick tiles.
- **Mobbin & Dribbble (AI Financial Copilots):** Multimodal voice + text + quick-prompt chips dock on `SCR-AI-01`, explicit draft/preview confirmation cards (`SCR-AI-02`, `SCR-AI-04`), and visible AI identity badges.
- **Digital Khata FinTech Prototype (`আমার হিসাব / টালিখাতা`):** Rounded-bottom gradient header (`FintechHeader`) with shop identity & backup/sync status pill, overlapping split Receivable ("মোট পাবো") vs Payable ("মোট দেবো") hero card with green/red indicator dots and today's sales + "রিপোর্ট দেখুন" CTA, 4-column tinted quick-action icon tiles, dark-ink active `FilterPillBar` (`সবাই`, `পাবো`), and clean Khata cards with initials avatars and semantic pills — adapted to HishabAI's **Crimson (`#C8102E`)** brand palette; green appears only as small receivable/positive indicators.

| Target Screen / Component | Reference Pattern | Adaptation in HishabAI | SRS / AR |
|---|---|---|---|
| `FintechHeader` & `ReceivablePayableCard` (`SCR-DASH-01`) | M3 Elevated Hero + Digital Khata overlapping split card | Rounded-bottom ledger-green gradient header, live sync pill, unread bell badge, overlapping split Customer Dues (Receivable) vs Supplier Payables card + Today's Sales + Report CTA | `FR-FIN-01`, `FR-REPORT-01`, `NFR-06.2` |
| `WorkerHomeScreen` (`SCR-WORK-01`) | Polaris POS streamlined metric & quick-action surface | Same `FintechHeader` with worker badge & sync pill, overlapping operational stats (Low Stock, Pending Sync, optional Today's Sales), tinted permission-gated `QuickActionTile` grid | `AR-WORK-06` |
| `CustomerListScreen` (`SCR-CUST-01`) | Polaris ResourceList + Digital Khata list & pill filter | `FilterPillBar` (`All` / `With due` / `Settled`), compact total-due summary, Khata cards with initials avatar, phone/status metadata, tabular `MoneyText`, and `StatusPill` | `FR-CUST-02`, `FR-CUST-04` |
| `CustomerHomeScreen` (`Customer Portal`) | Figma FinTech wallet + M3 elevated balance card | `FintechHeader` with shop switcher, overlapping due hero card, equal-height tinted action tiles (`Purchases`, `My Ledger`, `Pay Online` disabled) | `AR-CUST-01..02` (prototype) |
| `VoiceTransactionScreen` & `InsightsScreen` (`SCR-AI-01`, `SCR-AI-05`) | Mobbin/Dribbble Multimodal AI Copilot | Multimodal voice orb + text input + 1-tap Bangla/English example prompt chips; `FilterPillBar` & priority `StatusPill` on insights | `FR-TRANS-01`, `FR-AI-01..04` |
| `AdminShell` | M3 Adaptive Scaffold + unified `StatusPill` / `FilterPillBar` | Consistent slate/emerald FinTech cards, shared `StatusPill`, plus Bangla/English locale switcher in top app bar | `AR-ADM-01..06`, `NFR-07.2` |
