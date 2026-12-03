# Project Structure

Reflects the **actual** repository. Update whenever a directory is added, moved or removed.

_Last updated: 2026-12-02 (Phase 05 AI interfaces)._

```text
HishabAI/
├── frontend/flutter_app/          Flutter app (package: hishab_ai, org: com.hishabai)
│   ├── android/ ios/ web/ linux/ windows/ macos/   Platform runners (flutter create)
│   ├── assets/{images,icons,fonts,animations}/
│   ├── lib/
│   │   ├── main.dart              Entry point: runApp(HishabApp)
│   │   ├── app.dart               Composition root: controllers, MaterialApp, locale (ADR-006..008)
│   │   ├── core/
│   │   │   ├── localization/app_strings.dart        bn/en strings + SRS error messages
│   │   │   ├── routing/{app_routes,app_router,home_shell}.dart   route names; guarded routes; 5-tab shell
│   │   │   ├── theme/app_theme.dart                 colours, spacing, ThemeData
│   │   │   ├── utils/{money_parser,validators}.dart  money parsing and field validators
│   │   │   ├── widgets/                             shared form, state, money, and confirmation widgets
│   │   │   └── config/ constants/ errors/ network/ storage/   (empty)
│   │   ├── features/<feature>/    See list below; each has data/ domain/ presentation/
│   │   └── shared/
│   │       ├── models/merchant_records.dart
│   │       └── services/{client_id,merchant_operations_repository,merchant_notification_generator}.dart
│   ├── test/{widget_test.dart, core/, features/}
│   ├── integration_test/
│   └── pubspec.yaml
├── backend/
│   ├── requirements.txt
│   └── app/
│       ├── main.py                FastAPI app, GET /health
│       └── core/ config/ database/ models/ schemas/ api/ services/
│           repositories/ middleware/ integrations/ tests/
├── ai_services/{voice,transcription,transaction_parser,ocr,business_intelligence,shared}/
├── database/{migrations,seeds,documentation}/
├── docs/
│   ├── SRS.pdf                SRS Draft-1 (source of truth)
│   ├── requirements/          srs_requirements_analysis, role_analysis_and_access_control, ambiguity_and_gap_report
│   ├── ui/                    panel_architecture, screen_specifications
│   ├── architecture/          this file + overview, module architecture, ADRs
│   ├── development/           implementation_progress, implementation_roadmap, prompts/
│   └── api/ database/ testing/ deployment/   (empty)
├── scripts/
├── infrastructure/
├── .env.example
├── .gitignore
└── README.md
```

## Flutter features

`authentication, dashboard, shop_profile, customers, transactions, inventory, invoices, suppliers, payments, finance, ai_insights, notifications, reports, synchronization, data_management`

Implemented so far:

| Feature | Files |
|---------|-------|
| authentication | `domain/entities/app_user.dart`, `domain/repositories/auth_repository.dart`, `data/repositories/mock_auth_repository.dart`, `presentation/providers/auth_controller.dart`, `presentation/screens/{login,registration,forgot_password,password_reset}_screen.dart` |
| shop_profile | `domain/entities/shop.dart`, `domain/repositories/shop_repository.dart`, `data/repositories/mock_shop_repository.dart`, `presentation/providers/shop_controller.dart`, `presentation/widgets/shop_form.dart`, `presentation/screens/{shop_setup,shop_profile}_screen.dart` |
| dashboard | `domain/usecases/dashboard_calculator.dart`, `presentation/screens/dashboard_screen.dart` |
| data_management | `presentation/screens/{settings,data_backup}_screen.dart` |
| finance | `domain/usecases/profit_loss_calculator.dart`, `presentation/screens/profit_loss_screen.dart` |
| reports | `domain/usecases/report_calculator.dart`, `presentation/screens/{reports,report_viewer}_screen.dart` |
| notifications | `presentation/screens/notification_list_screen.dart` |
| customers | `presentation/screens/{customer_list,add_customer,customer_details,customer_ledger}_screen.dart` |
| transactions | `data/{datasources/voice_transaction_data_source.dart,models/voice_transaction_response.dart,repositories/sqflite_merchant_operations_repository.dart}`, `domain/usecases/transaction_calculator.dart`, `presentation/providers/merchant_operations_controller.dart`, `presentation/screens/{transaction_list,manual_transaction,transaction_confirmation,transaction_details,voice_transaction,voice_review}_screen.dart` |
| inventory | `presentation/screens/{inventory_dashboard,product_list,add_product,product_details,stock_adjustment}_screen.dart` |
| suppliers | `presentation/screens/{supplier_list,add_supplier,supplier_ledger}_screen.dart` |
| payments | `presentation/screens/{record_payment,payment_history,due_adjustment}_screen.dart` |
| synchronization | `presentation/screens/sync_status_screen.dart` |
| invoices | `data/{datasources/invoice_ocr_data_source.dart,models/invoice_extraction.dart}`, `presentation/screens/{invoice_capture,invoice_verification}_screen.dart` |
| ai_insights | `data/datasources/insight_data_source.dart`, `domain/entities/business_insight.dart`, `presentation/screens/{insights,insight_detail}_screen.dart` |
| finance (estimates) | `data/datasources/cash_flow_forecast_data_source.dart`, `domain/entities/cash_flow_estimate.dart`, `presentation/screens/cash_flow_forecast_screen.dart` |

Voice/OCR/insight/forecast data sources are demonstration-only UI boundaries. They do not capture microphone audio, run OCR/inference, or provide business-derived predictions; see ADR-008.

Each feature:

```text
<feature>/
├── data/{datasources,models,repositories}/
├── domain/{entities,repositories,usecases}/
└── presentation/{screens,widgets,providers}/
```

Empty directories hold a `.gitkeep` (Flutter/other) or `__init__.py` (Python) until real files land. Delete the placeholder when the first real file is added. Merchant operations use a shop-scoped SQLite repository (`sqflite`, Android/iOS/macOS only), with controller injection from `app.dart` (ADR-007). Schema v2 stores transaction payment methods and locally generated/read notifications.

## Deferred / empty

- Remaining feature layers (such as separate customer/inventory domain and data modules) are placeholders where no implementation file exists yet.
- Server synchronization, queue retry, server backup, external AI, persistent AI consent, and multi-line transactions are deferred to later phases. Legacy payment methods migrate as unknown, so historical cash figures can be incomplete.
