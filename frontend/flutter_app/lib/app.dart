import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/localization/app_strings.dart';
import 'core/network/api_client.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/routing/role_navigation.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/customer_portal/data/repositories/customer_portal_repository.dart';
import 'features/ai_insights/data/datasources/api_insight_data_source.dart';
import 'features/authentication/data/repositories/api_auth_repository.dart';
import 'features/authentication/data/repositories/mock_auth_repository.dart';
import 'features/authentication/domain/repositories/auth_repository.dart';
import 'features/ai_insights/data/datasources/insight_data_source.dart';
import 'features/finance/data/datasources/cash_flow_forecast_data_source.dart';
import 'features/transactions/data/datasources/voice_transaction_data_source.dart';
import 'features/invoices/data/datasources/invoice_ocr_data_source.dart';
import 'features/authentication/presentation/providers/auth_controller.dart';
import 'features/finance/data/datasources/api_cash_flow_forecast_data_source.dart';
import 'features/invoices/data/datasources/api_invoice_ocr_data_source.dart';
import 'features/shop_profile/data/repositories/api_shop_repository.dart';
import 'features/shop_profile/data/repositories/mock_shop_repository.dart';
import 'features/synchronization/data/services/sync_service.dart';
import 'features/shop_profile/domain/repositories/shop_repository.dart';
import 'features/shop_profile/presentation/providers/shop_controller.dart';
import 'features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';
import 'features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'shared/services/merchant_operations_repository.dart';
import 'shared/services/sync_outbox.dart';

/// Root widget. Merchant operations default to local SQLite. With `--dart-define=API_BASE_URL=...` auth,
/// shop, sync, OCR, insights and forecasts use the backend; otherwise the mock/demo implementations.
class HishabApp extends StatefulWidget {
  const HishabApp({
    super.key,
    this.authRepository,
    this.shopRepository,
    this.merchantOperationsRepository,
    this.sessionTimeout = const Duration(minutes: 30),
    this.apiClient,
    this.customerPortalRepository,
    this.merchantPortalRepository,
  });

  final AuthRepository? authRepository;
  final ShopRepository? shopRepository;
  final MerchantOperationsRepository? merchantOperationsRepository;

  /// Inactivity limit before re-authentication (NFR-04.4; 30 min per AMB-17).
  final Duration sessionTimeout;

  /// Backend client; defaults to one for [apiBaseUrl] when that is set at build time.
  final ApiClient? apiClient;

  /// Customer portal data; defaults to the API, or "unavailable" when no backend is configured.
  final CustomerPortalRepository? customerPortalRepository;
  final CustomerPortalRepository? merchantPortalRepository;

  @override
  State<HishabApp> createState() => _HishabAppState();
}

class _HishabAppState extends State<HishabApp> {
  late final ApiClient? _api =
      widget.apiClient ?? (apiBaseUrl.isEmpty
              ? null
              : ApiClient(apiBaseUrl, persistSession: true))
        ?..onSessionExpired = _onServerSessionExpired;
  late final _auth = AuthController(
    widget.authRepository ??
        (_api == null ? MockAuthRepository() : ApiAuthRepository(_api)),
  );
  late final _shops = ShopController(
    widget.shopRepository ??
        (_api == null ? MockShopRepository() : ApiShopRepository(_api)),
  );
  late final MerchantOperationsRepository _localStore =
      widget.merchantOperationsRepository ??
      SqfliteMerchantOperationsRepository();
  late final _operations = MerchantOperationsController(_localStore)
    ..sendReminder = _api == null
        ? null
        : (id) async =>
              ((await _api.post('/customers/$id/reminder', const {})) as Map)['delivered'] ==
              true;
  late final SyncService? _sync = switch ((_api, _localStore)) {
    (final ApiClient api, final SyncOutbox outbox) => SyncService(api, outbox),
    _ => null,
  };
  // Language choice remains in memory; preference persistence is deferred.
  final _locale = ValueNotifier(const Locale('bn'));
  final _aiConsent = ValueNotifier(false);
  late final _router = AppRouter(
    auth: _auth,
    shops: _shops,
    locale: _locale,
    aiConsent: _aiConsent,
    operations: _operations,
    insightDataSource: _api == null
        ? const DemoInsightDataSource()
        : ApiInsightDataSource(_api),
    voiceDataSource: _api == null
        ? const DemoVoiceTransactionDataSource()
        : ApiVoiceTransactionDataSource(_api),
    cashFlowDataSource: _api == null
        ? const DemoCashFlowForecastDataSource()
        : ApiCashFlowForecastDataSource(_api),
    invoiceOcrDataSource: _api == null
        ? const DemoInvoiceOcrDataSource()
        : ApiInvoiceOcrDataSource(_api),
    syncNow: _sync?.syncNow,
    backupApi: _api,
    journal: _api == null
        ? null
        : (period) async => ((await _api.get(
                    '/finance/journal',
                    query: {'period': period},
                  ))
                  as Map)
              .cast<String, dynamic>(),
    customerPortal:
        widget.customerPortalRepository ??
        (_api == null
            ? const UnavailableCustomerPortalRepository()
            : ApiCustomerPortalRepository(_api)),
    merchantPortal:
        widget.merchantPortalRepository ??
        (_api == null
            ? const UnavailableCustomerPortalRepository()
            : ApiCustomerPortalRepository(_api, base: '/merchant')),
    adminRepository: _api == null
        ? const UnavailableAdminRepository()
        : ApiAdminRepository(_api),
  );

  // The server ended the session (another logout, password reset, idle limit): log out here too.
  void _onServerSessionExpired() {
    _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    _auth.expireSession();
  }

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
    if (_api?.persistSession ?? false) _auth.restore();
  }

  String? _lastUserId;
  final _navigatorKey = GlobalKey<NavigatorState>();
  Timer? _idleTimer;

  // Restarts on every pointer-down while signed in; on expiry drops protected routes.
  void _resetIdleTimer() {
    _idleTimer?.cancel();
    if (_auth.user == null) return;
    _idleTimer = Timer(widget.sessionTimeout, () {
      _navigatorKey.currentState?.popUntil((r) => r.isFirst);
      _auth.expireSession();
    });
  }

  void _onAuthChanged() {
    _resetIdleTimer();
    final id = _auth.user?.id;
    if (id == _lastUserId) return;
    _lastUserId = id;
    // Owners load their own shop; merchants load the shop they were added to (the server resolves both).
    // Customers and admins have no shop of their own.
    final role = _auth.user?.role;
    _shops.loadFor(
      role == AppRole.customer || role == AppRole.merchant || role == AppRole.admin
          ? null
          : id,
    );
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _auth
      ..removeListener(_onAuthChanged)
      ..dispose();
    _shops.dispose();
    _operations.dispose();
    _locale.dispose();
    _aiConsent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _locale,
      builder: (context, locale, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        builder: (context, child) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _resetIdleTimer(),
          child: child,
        ),
        title: 'HishabAI',
        theme: buildAppTheme(),
        locale: locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: _router.gate(),
        onGenerateRoute: _router.onGenerateRoute,
      ),
    );
  }
}
