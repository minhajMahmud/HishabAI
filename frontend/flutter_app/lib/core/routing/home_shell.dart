import 'package:material_ui/material_ui.dart';

import '../../features/transactions/data/datasources/voice_transaction_data_source.dart';
import '../../features/customers/presentation/screens/customer_details_screen.dart';
import '../../features/customers/presentation/screens/customer_list_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/worker_home_screen.dart';
import '../../features/data_management/presentation/screens/data_backup_screen.dart';
import '../../features/finance/presentation/screens/cash_flow_forecast_screen.dart';
import '../../features/finance/presentation/screens/profit_loss_screen.dart';
import '../../features/ai_insights/data/datasources/insight_data_source.dart';
import '../../features/ai_insights/presentation/screens/insights_screen.dart';
import '../../features/finance/data/datasources/cash_flow_forecast_data_source.dart';
import '../../features/invoices/data/datasources/invoice_ocr_data_source.dart';
import '../../features/invoices/presentation/screens/invoice_capture_screen.dart';
import '../../features/inventory/presentation/screens/inventory_dashboard_screen.dart';
import '../../features/inventory/presentation/screens/product_details_screen.dart';
import '../../features/notifications/presentation/screens/notification_list_screen.dart';
import '../../features/payments/presentation/screens/payment_history_screen.dart';
import '../../features/reports/presentation/screens/reports_screen.dart';
import '../../features/suppliers/presentation/screens/supplier_list_screen.dart';
import '../../features/suppliers/presentation/screens/supplier_ledger_screen.dart';
import '../../features/synchronization/presentation/screens/sync_status_screen.dart';
import '../../features/transactions/presentation/providers/merchant_operations_controller.dart';
import '../../features/transactions/presentation/screens/transaction_list_screen.dart';
import '../../features/transactions/presentation/screens/transaction_confirmation_screen.dart';
import '../../features/transactions/presentation/screens/voice_transaction_screen.dart';
import '../../shared/models/merchant_records.dart';
import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/adaptive_navigation.dart';
import '../widgets/motion.dart';
import '../widgets/state_view.dart';
import '../widgets/responsive.dart';
import 'app_routes.dart';
import 'role_navigation.dart';
import '../../features/shop_profile/domain/repositories/shop_repository.dart';
import '../../features/shop_profile/domain/entities/shop_member.dart';
import '../../features/shop_profile/presentation/screens/shop_members_screen.dart';

/// Shop portals (docs/ui/panel_architecture.md §3). Owner: Home, Transactions, Voice, Khata, More.
/// Worker: Home, Transactions, Khata, Inventory, More, filtered by the permissions in [MerchantOperationsController].
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.openingCashPaisa,
    this.businessType = 'other',
    required this.operations,
    required this.onReauthenticate,
    this.insightDataSource = const DemoInsightDataSource(),
    this.voiceDataSource = const DemoVoiceTransactionDataSource(),
    this.cashFlowDataSource = const DemoCashFlowForecastDataSource(),
    this.invoiceOcrDataSource = const DemoInvoiceOcrDataSource(),
    this.syncNow,
    this.role = AppRole.shopOwner,
    this.userName = '',
    this.shopRepository,
  });

  final String shopId;
  final String shopName;
  final int openingCashPaisa;
  final String businessType;
  final MerchantOperationsController operations;
  final Future<String?> Function(String password) onReauthenticate;
  final InsightDataSource insightDataSource;
  final VoiceTransactionDataSource voiceDataSource;
  final CashFlowForecastDataSource cashFlowDataSource;
  final InvoiceOcrDataSource invoiceOcrDataSource;

  /// Uploads pending offline records; null when no backend is configured.
  final Future<String?> Function(String shopId)? syncNow;

  /// Portal to show; see [RoleNavigation]. Defaults to the only role authentication assigns today.
  final AppRole role;

  /// Signed-in person's name, shown on the worker home.
  final String userName;

  /// Needed for the owner's staff screen; null hides nothing but disables that entry.
  final ShopRepository? shopRepository;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  bool get _isOwner => widget.role == AppRole.shopOwner;
  bool _can(String permission) => widget.operations.can(permission);

  @override
  void initState() {
    super.initState();
    widget.operations.load(widget.shopId);
    _syncAndReload();
  }

  /// Last sync result: null when the server accepted everything; drives the worker's offline banner.
  String? _syncError;

  /// Returns an SRS error ID, or null when every pending record was accepted.
  Future<String?> _syncAndReload() async {
    final sync = widget.syncNow;
    if (sync == null) return null;
    final error = await sync(widget.shopId);
    if (mounted) {
      setState(() => _syncError = error);
      await widget.operations.load(widget.shopId);
    }
    return error;
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shopId != widget.shopId) {
      widget.operations.load(widget.shopId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final sections = RoleNavigation.sectionsFor(widget.role);
    // The customer portal has its own shell (CustomerShell); this one never renders it.
    if (sections.isEmpty ||
        widget.role == AppRole.customer ||
        widget.role == AppRole.admin) {
      return Scaffold(
        appBar: AppBar(title: Text(s.appTitle)),
        body: StateView(
          icon: Icons.lock_outline,
          message: s.portalNotAvailable,
        ),
      );
    }
    final index = _index.clamp(0, sections.length - 1);
    final section = sections[index];
    return AdaptiveNavigationScaffold(
      selectedIndex: index,
      onSelected: (i) => setState(() => _index = i),
      brandLabel: widget.shopName,
      destinations: [
        for (final item in sections)
          switch (RoleNavigation.destination(item, s)) {
            (final icon, final selected, final label) => NavDestination(
              icon: icon,
              selectedIcon: selected,
              label: label,
            ),
          },
      ],
      body: KeyedSubtree(
        key: ValueKey(section),
        child: _sectionBody(context, section),
      ),
    );
  }

  void _selectSection(AppSection section) {
    final i = RoleNavigation.sectionsFor(widget.role).indexOf(section);
    if (i >= 0) setState(() => _index = i);
  }

  Widget _sectionBody(BuildContext context, AppSection section) {
    final s = AppStrings.of(context);
    return switch (section) {
      AppSection.dashboard => DashboardScreen(
        shopName: widget.shopName,
        openingCashPaisa: widget.openingCashPaisa,
        businessType: widget.businessType,
        operations: widget.operations,
        onCustomers: () => _selectSection(AppSection.khata),
        onInventory: () => _push(
          context,
          InventoryDashboardScreen(operations: widget.operations),
        ),
        onNotifications: () => _push(
          context,
          NotificationListScreen(
            operations: widget.operations,
            onOpenTarget: (notification) =>
                _openNotificationTarget(context, notification),
          ),
        ),
        onInsights: () => _push(
          context,
          InsightsScreen(dataSource: widget.insightDataSource),
        ),
        onReports: () =>
            _push(context, ReportsScreen(operations: widget.operations)),
        onSync: () => _push(
          context,
          SyncStatusScreen(
            operations: widget.operations,
            onSyncNow: widget.syncNow == null ? null : _syncAndReload,
          ),
        ),
        onWorkers: widget.shopRepository == null
            ? null
            : () => _push(
                context,
                ShopMembersScreen(repository: widget.shopRepository!),
              ),
      ),
      AppSection.workerHome => WorkerHomeScreen(
        shopName: widget.shopName,
        workerName: widget.userName,
        operations: widget.operations,
        onTransactions: () => _selectSection(AppSection.transactions),
        onRefresh: () async {
          await _syncAndReload();
        },
        syncError: _syncError,
        onSyncStatus: () => _push(
          context,
          SyncStatusScreen(
            operations: widget.operations,
            onSyncNow: widget.syncNow == null ? null : _syncAndReload,
          ),
        ),
        onNotifications: _can(ShopPermission.notifications)
            ? () => _push(
                context,
                NotificationListScreen(
                  operations: widget.operations,
                  onOpenTarget: (notification) =>
                      _openNotificationTarget(context, notification),
                ),
              )
            : null,
        onVoice: _can(ShopPermission.voice)
            ? () => _push(
                context,
                VoiceTransactionScreen(
                  operations: widget.operations,
                  dataSource: widget.voiceDataSource,
                ),
              )
            : null,
        onScanInvoice:
            RoleNavigation.canOpen(
              widget.role,
              MenuEntry.scanInvoice,
              widget.operations.permissions,
            )
            ? () => _openInvoiceCapture(context)
            : null,
      ),
      AppSection.transactions => TransactionListScreen(
        operations: widget.operations,
        ownerActions: _isOwner,
      ),
      AppSection.voice => VoiceTransactionScreen(
        operations: widget.operations,
        dataSource: widget.voiceDataSource,
      ),
      AppSection.invoices => InvoiceCaptureScreen(
        operations: widget.operations,
        dataSource: widget.invoiceOcrDataSource,
        onConfirmDraft: (draft) => _push(
          context,
          TransactionConfirmationScreen(
            draft: draft,
            operations: widget.operations,
          ),
        ),
      ),
      AppSection.khata => CustomerListScreen(
        operations: widget.operations,
        onReauthenticate: widget.onReauthenticate,
        ownerActions: _isOwner,
      ),
      AppSection.inventory => InventoryDashboardScreen(
        operations: widget.operations,
      ),
      AppSection.more => _moreMenu(context, s),
      AppSection.customerHome ||
      AppSection.purchases ||
      AppSection.customerLedger ||
      AppSection.profile => const SizedBox.shrink(),
    };
  }

  Widget _moreMenu(BuildContext context, AppStrings s) {
    final groups = RoleNavigation.menuFor(
      widget.role,
      widget.operations.permissions,
    );
    final titles = {
      MenuGroup.business: s.sectionBusiness,
      MenuGroup.analysis: s.sectionAnalysis,
      MenuGroup.account: s.sectionAccount,
    };
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.s,
              AppSpacing.l,
              AppSpacing.xl,
            ),
            children: [
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    onTap: () => _selectSection(
                      _isOwner ? AppSection.dashboard : AppSection.workerHome,
                    ),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.m),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.more,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(AppRadius.m),
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.shopName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.businessType,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              for (final (i, MapEntry(key: group, value: entries))
                  in groups.entries.indexed) ...[
                SectionHeader(titles[group]!),
                FadeSlideIn(
                  index: i,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.l),
                      border: Border.all(color: AppColors.outline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var idx = 0; idx < entries.length; idx++) ...[
                          _menuTile(context, s, entries[idx]),
                          if (idx < entries.length - 1)
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: AppColors.outline,
                              indent: 14,
                              endIndent: 14,
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _menuTile(
    BuildContext context,
    AppStrings s,
    MenuEntry entry,
  ) => switch (entry) {
    MenuEntry.scanInvoice => ListTile(
      leading: const Icon(Icons.document_scanner_outlined),
      title: Text(s.scanInvoice),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openInvoiceCapture(context),
    ),
    MenuEntry.inventory => ListTile(
      leading: const Icon(Icons.warehouse_outlined),
      title: Text(s.inventory),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(
        context,
        InventoryDashboardScreen(operations: widget.operations),
      ),
    ),
    MenuEntry.suppliers => ListTile(
      leading: const Icon(Icons.local_shipping_outlined),
      title: Text(s.suppliers),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          _push(context, SupplierListScreen(operations: widget.operations)),
    ),
    MenuEntry.paymentHistory => ListTile(
      leading: const Icon(Icons.payments_outlined),
      title: Text(s.paymentHistory),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          _push(context, PaymentHistoryScreen(operations: widget.operations)),
    ),
    MenuEntry.finance => ListTile(
      leading: const Icon(Icons.account_balance_outlined),
      title: Text(s.finance),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          _push(context, ProfitLossScreen(operations: widget.operations)),
    ),
    MenuEntry.reports => ListTile(
      leading: const Icon(Icons.analytics_outlined),
      title: Text(s.reports),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(context, ReportsScreen(operations: widget.operations)),
    ),
    MenuEntry.insights => ListTile(
      leading: const Icon(Icons.auto_awesome_outlined),
      title: Text(s.insights),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          _push(context, InsightsScreen(dataSource: widget.insightDataSource)),
    ),
    MenuEntry.cashFlowForecast => ListTile(
      leading: const Icon(Icons.waterfall_chart_outlined),
      title: Text(s.cashFlowForecast),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(
        context,
        CashFlowForecastScreen(dataSource: widget.cashFlowDataSource),
      ),
    ),
    MenuEntry.notifications => ListTile(
      leading: const Icon(Icons.notifications_outlined),
      title: Text(s.notifications),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(
        context,
        NotificationListScreen(
          operations: widget.operations,
          onOpenTarget: (notification) =>
              _openNotificationTarget(context, notification),
        ),
      ),
    ),
    MenuEntry.syncStatus => ListTile(
      leading: const Icon(Icons.sync_outlined),
      title: Text(s.syncStatus),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(
        context,
        SyncStatusScreen(
          operations: widget.operations,
          onSyncNow: widget.syncNow == null ? null : _syncAndReload,
        ),
      ),
    ),
    MenuEntry.dataAndBackup => ListTile(
      leading: const Icon(Icons.backup_outlined),
      title: Text(s.dataAndBackup),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(
        context,
        DataBackupScreen(
          operations: widget.operations,
          onOpenSyncStatus: () => _push(
            context,
            SyncStatusScreen(
              operations: widget.operations,
              onSyncNow: widget.syncNow == null ? null : _syncAndReload,
            ),
          ),
        ),
      ),
    ),
    MenuEntry.workers => ListTile(
      leading: const Icon(Icons.badge_outlined),
      title: Text(s.workers),
      trailing: const Icon(Icons.chevron_right),
      enabled: widget.shopRepository != null,
      onTap: () =>
          _push(context, ShopMembersScreen(repository: widget.shopRepository!)),
    ),
    MenuEntry.shopProfile => ListTile(
      leading: const Icon(Icons.storefront_outlined),
      title: Text(s.shopProfile),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.pushNamed(context, AppRoutes.shopProfile),
    ),
    MenuEntry.settings => ListTile(
      leading: const Icon(Icons.settings_outlined),
      title: Text(s.settings),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.pushNamed(context, AppRoutes.settings),
    ),
  };

  void _openInvoiceCapture(BuildContext context) => _push(
    context,
    InvoiceCaptureScreen(
      operations: widget.operations,
      dataSource: widget.invoiceOcrDataSource,
      onConfirmDraft: (draft) => _push(
        context,
        TransactionConfirmationScreen(
          draft: draft,
          operations: widget.operations,
        ),
      ),
    ),
  );

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openNotificationTarget(
    BuildContext context,
    MerchantNotification notification,
  ) {
    final operations = widget.operations;
    switch (notification.type) {
      case MerchantNotificationType.lowStock:
        final product = operations.products
            .where((item) => item.id == notification.targetId)
            .firstOrNull;
        if (product != null) {
          _push(
            context,
            ProductDetailsScreen(product: product, operations: operations),
          );
        }
      case MerchantNotificationType.customerDue:
        final customer = operations.customers
            .where((item) => item.id == notification.targetId)
            .firstOrNull;
        if (customer != null) {
          _push(
            context,
            CustomerDetailsScreen(
              customer: customer,
              operations: operations,
              onReauthenticate: widget.onReauthenticate,
              ownerActions: _isOwner,
            ),
          );
        }
      case MerchantNotificationType.supplierOutstanding:
        final supplier = operations.suppliers
            .where((item) => item.id == notification.targetId)
            .firstOrNull;
        if (supplier != null) {
          _push(
            context,
            SupplierLedgerScreen(supplier: supplier, operations: operations),
          );
        }
      case MerchantNotificationType.businessAlert:
        break;
    }
  }
}
