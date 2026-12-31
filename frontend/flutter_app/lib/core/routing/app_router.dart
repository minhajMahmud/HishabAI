import 'package:material_ui/material_ui.dart';

import '../network/api_client.dart';

import '../../features/transactions/data/datasources/voice_transaction_data_source.dart';
import '../../features/ai_insights/data/datasources/insight_data_source.dart';
import '../../features/authentication/domain/entities/app_user.dart';
import '../../features/authentication/presentation/providers/auth_controller.dart';
import '../../features/finance/presentation/screens/journal_screen.dart';
import '../../features/finance/data/datasources/cash_flow_forecast_data_source.dart';
import '../../features/invoices/data/datasources/invoice_ocr_data_source.dart';
import '../../features/admin/data/admin_repository.dart';
import '../../features/admin/presentation/admin_shell.dart';
import '../../features/authentication/presentation/screens/accept_invite_screen.dart';
import '../../features/authentication/presentation/screens/forgot_password_screen.dart';
import '../../features/authentication/presentation/screens/login_screen.dart';
import '../../features/authentication/presentation/screens/password_reset_screen.dart';
import '../../features/authentication/presentation/screens/registration_screen.dart';
import '../../features/data_management/presentation/screens/settings_screen.dart';
import '../../features/shop_profile/domain/entities/shop_member.dart';
import '../../features/shop_profile/presentation/providers/shop_controller.dart';
import '../../features/shop_profile/presentation/screens/shop_profile_screen.dart';
import '../../features/shop_profile/presentation/screens/owner_welcome_screen.dart';
import '../../features/shop_profile/presentation/screens/shop_setup_screen.dart';
import '../../features/transactions/presentation/providers/merchant_operations_controller.dart';
import '../localization/app_strings.dart';
import '../widgets/state_view.dart';
import 'app_routes.dart';
import 'home_shell.dart';
import 'role_navigation.dart';
import '../../features/customer_portal/data/repositories/customer_portal_repository.dart';
import '../../features/customer_portal/presentation/providers/customer_portal_controller.dart';
import '../../features/customer_portal/presentation/screens/customer_shell.dart';

/// Composition root for navigation: the gate (home) plus the named-route table with guards.
class AppRouter {
  AppRouter({
    required this.auth,
    required this.shops,
    required this.locale,
    required this.aiConsent,
    required this.operations,
    this.insightDataSource = const DemoInsightDataSource(),
    this.voiceDataSource = const DemoVoiceTransactionDataSource(),
    this.cashFlowDataSource = const DemoCashFlowForecastDataSource(),
    this.invoiceOcrDataSource = const DemoInvoiceOcrDataSource(),
    this.syncNow,
    this.journal,
    this.backupApi,
    this.customerPortal = const UnavailableCustomerPortalRepository(),
    this.merchantPortal = const UnavailableCustomerPortalRepository(),
    this.adminRepository = const UnavailableAdminRepository(),
  });

  final AuthController auth;
  final ShopController shops;
  final ValueNotifier<Locale> locale;
  final ValueNotifier<bool> aiConsent;
  final MerchantOperationsController operations;
  final InsightDataSource insightDataSource;
  final VoiceTransactionDataSource voiceDataSource;
  final CashFlowForecastDataSource cashFlowDataSource;
  final InvoiceOcrDataSource invoiceOcrDataSource;
  final Future<String?> Function(String shopId)? syncNow;

  /// Server-built double-entry journal; null without a backend (demo mode).
  final JournalLoader? journal;

  /// Google Drive backup calls (owner only); null without a backend.
  final ApiClient? backupApi;

  final CustomerPortalRepository customerPortal;

  /// Same views as [customerPortal], read from `/merchant` (the shops' supplier records).
  final CustomerPortalRepository merchantPortal;
  final AdminRepository adminRepository;

  /// Portal of the signed-in account.
  AppRole get role => auth.user?.role ?? AppRole.shopOwner;

  // One portal controller per signed-in customer, so data never leaks across accounts.
  CustomerPortalController? _customerController;
  String? _customerControllerFor;

  CustomerPortalController _controllerFor(AppUser user) {
    if (_customerControllerFor != user.id) {
      _customerController?.dispose();
      final merchant = user.role == AppRole.merchant;
      _customerController = CustomerPortalController(
        merchant ? merchantPortal : customerPortal,
        merchant: merchant,
      );
      _customerControllerFor = user.id;
    }
    return _customerController!;
  }

  /// Guarded home: no session → Login; session without shop → Shop setup; else Shell.
  Widget gate() => ListenableBuilder(
    listenable: Listenable.merge([auth, shops]),
    builder: (context, _) {
      final user = auth.user;
      if (user == null && auth.restoring) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (user == null) return LoginScreen(auth: auth);
      if (user.role == AppRole.admin) {
        return AdminShell(
          key: ValueKey(user.id),
          user: user,
          repository: adminRepository,
          locale: locale,
          onLogout: auth.logout,
        );
      }
      if (user.role == AppRole.customer || user.role == AppRole.merchant) {
        // shortcut: phone verification gate off until SMS delivery exists; restore PhoneVerificationScreen then.
        return CustomerShell(
          key: ValueKey(user.id),
          user: user,
          controller: _controllerFor(user),
          locale: locale,
          onLogout: auth.logout,
        );
      }
      if (shops.loadFailed) {
        return Scaffold(
          body: StateView(
            icon: Icons.cloud_off_outlined,
            message: AppStrings.of(context).error('ERR-SYNC-002'),
            actionLabel: AppStrings.of(context).retry,
            onAction: () => shops.loadFor(user.id),
          ),
        );
      }
      if (!shops.isLoadedFor(user.id)) {
        return const Scaffold(body: StateView.loading());
      }
      final shop = shops.shop;
      // A worker never creates a shop; GET /shop is 404 until an owner adds them or while access is turned off.
      if (shop == null && user.role == AppRole.worker) {
        return Scaffold(
          appBar: AppBar(
            title: Text(AppStrings.of(context).appTitle),
            actions: [
              IconButton(
                tooltip: AppStrings.of(context).logout,
                onPressed: auth.logout,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          body: StateView(
            icon: Icons.badge_outlined,
            message: AppStrings.of(context).waitingForOwner(user.mobile),
            actionLabel: AppStrings.of(context).retry,
            onAction: () => shops.loadFor(user.id),
          ),
        );
      }
      if (shop == null) {
        // Registered merchant: creating the shop makes them its owner (AR-REG-01).
        return ShopSetupScreen(
          shops: shops,
          userId: user.id,
          ownerName: user.fullName,
          mobile: user.mobile,
          email: user.email,
          locale: locale,
          onLogout: auth.logout,
        );
      }
      // Reached only after the server confirmed the shop and this account as its owner.
      if (shops.showWelcome && user.role == AppRole.shopOwner) {
        return OwnerWelcomeScreen(shop: shop, onContinue: shops.dismissWelcome);
      }
      // UI hint only: the server checks every request against the same permissions.
      operations.permissions = role == AppRole.shopOwner
          ? const {...ShopPermission.all}
          : {...shop.permissions, ...ShopPermission.alwaysGranted};
      return HomeShell(
        shopId: shop.id,
        shopName: shop.shopName,
        openingCashPaisa: shop.openingCashPaisa,
        businessType: shop.businessType ?? 'other',
        operations: operations,
        onReauthenticate: auth.reauthenticate,
        insightDataSource: insightDataSource,
        voiceDataSource: voiceDataSource,
        cashFlowDataSource: cashFlowDataSource,
        invoiceOcrDataSource: invoiceOcrDataSource,
        syncNow: syncNow,
        journal: journal,
        backupApi: backupApi,
        role: role,
        userName: user.fullName,
        shopRepository: shops.repository,
        onLogout: auth.logout,
        onGenerateRoute: onGenerateRoute,
      );
    },
  );

  Route<void>? onGenerateRoute(RouteSettings settings) {
    final signedIn = auth.user != null && shops.shop != null;
    final Widget? page = switch (settings.name) {
      AppRoutes.register => RegistrationScreen(auth: auth, shops: shops),
      AppRoutes.forgotPassword => ForgotPasswordScreen(auth: auth),
      AppRoutes.resetPassword => PasswordResetScreen(auth: auth),
      AppRoutes.acceptInvite => AcceptInviteScreen(auth: auth),
      // Protected routes fall back to Login when there is no session or no shop.
      AppRoutes.shopProfile
          when signedIn &&
              RoleNavigation.canOpen(
                role,
                MenuEntry.shopProfile,
                operations.permissions,
              ) =>
        ShopProfileScreen(shops: shops),
      AppRoutes.settings
          when signedIn &&
              RoleNavigation.canOpen(
                role,
                MenuEntry.settings,
                operations.permissions,
              ) =>
        SettingsScreen(
          locale: locale,
          aiConsent: aiConsent,
          user: auth.user!,
          operations: operations,
        ),
      // Signed in but not permitted for this portal: say so instead of showing login.
      AppRoutes.shopProfile || AppRoutes.settings when signedIn => Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(),
          body: StateView(
            icon: Icons.lock_outline,
            message: AppStrings.of(context).error('ERR-SEC-002'),
          ),
        ),
      ),
      AppRoutes.shopProfile || AppRoutes.settings => LoginScreen(auth: auth),
      _ => null,
    };
    return page == null
        ? null
        : MaterialPageRoute<void>(builder: (_) => page, settings: settings);
  }
}
