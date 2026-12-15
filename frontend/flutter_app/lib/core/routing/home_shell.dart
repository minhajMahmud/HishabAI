import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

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
import '../../features/inventory/data/datasources/stock_data_source.dart';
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
import '../widgets/hishab_ui.dart';
import '../widgets/motion.dart';
import '../widgets/state_view.dart';
import '../widgets/responsive.dart';
import 'app_routes.dart';
import 'role_navigation.dart';
import '../../features/shop_profile/domain/repositories/shop_repository.dart';
import '../../features/shop_profile/domain/entities/shop_member.dart';
import '../../features/shop_profile/presentation/screens/shop_members_screen.dart';

/// Shop portals (docs/ui/panel_architecture.md §3). Owner: Home, Khata, Voice, Stock, More.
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
    this.stockDataSource,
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

  /// Damaged stock, stock history and stock counts; null (hidden) when no backend is configured.
  final StockDataSource? stockDataSource;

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
      // Not load(): it skips a shop that is already open, which would leave the old figures on screen.
      try {
        await widget.operations.refresh();
      } on DatabaseException {
        // Shown through operations.error.
      }
    }
    return error;
  }

  /// The server-backed stock screens, for people who may manage stock.
  StockAccess? get _stock {
    final source = widget.stockDataSource;
    if (source == null || !_can(ShopPermission.inventory)) return null;
    return StockAccess(source: source, isOwner: _isOwner, sync: _syncAndReload);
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
        // Builder gives a context inside the tab's Navigator, so _push keeps the nav bar visible.
        child: Builder(builder: (tab) => _sectionBody(tab, section)),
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
        onInventory: () => _selectSection(AppSection.inventory),
        onVoice: () => _selectSection(AppSection.voice),
        onScanInvoice: () => _openInvoiceCapture(context),
        onTransactions: () => _push(
          context,
          TransactionListScreen(
            operations: widget.operations,
            ownerActions: _isOwner,
            stock: _stock,
          ),
        ),
        onSuppliers: () =>
            _push(context, SupplierListScreen(operations: widget.operations)),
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
        onReports: () => _push(
          context,
          ReportsScreen(operations: widget.operations, stock: _stock),
        ),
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
        stock: _stock,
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
        stock: _stock,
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
        stock: _stock,
        onScanInvoice:
            RoleNavigation.canOpen(
              widget.role,
              MenuEntry.scanInvoice,
              widget.operations.permissions,
            )
            ? () => _openInvoiceCapture(context)
            : null,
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
              Hx.gap,
              HxInfoCard(
                leading: HxAvatar(widget.shopName, size: 42),
                title: widget.shopName,
                body: s.businessTypeLabel(widget.businessType),
              ),
              for (final (i, MapEntry(key: group, value: entries))
                  in groups.entries.indexed) ...[
                HxSection(titles[group]!),
                FadeSlideIn(
                  index: i,
                  child: HxCard(
                    children: [
                      for (final entry in entries) _menuTile(context, s, entry),
                    ],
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
    MenuEntry.transactions => _MoreRow(
      title: s.transactions,
      onTap: () => _push(
        context,
        TransactionListScreen(
          operations: widget.operations,
          ownerActions: _isOwner,
          stock: _stock,
        ),
      ),
    ),
    MenuEntry.scanInvoice => _MoreRow(
      title: s.scanInvoice,
      onTap: () => _openInvoiceCapture(context),
    ),
    MenuEntry.inventory => _MoreRow(
      title: s.inventory,
      onTap: () => _push(
        context,
        InventoryDashboardScreen(operations: widget.operations, stock: _stock),
      ),
    ),
    MenuEntry.suppliers => _MoreRow(
      title: s.suppliers,
      onTap: () =>
          _push(context, SupplierListScreen(operations: widget.operations)),
    ),
    MenuEntry.paymentHistory => _MoreRow(
      title: s.paymentHistory,
      onTap: () =>
          _push(context, PaymentHistoryScreen(operations: widget.operations)),
    ),
    MenuEntry.finance => _MoreRow(
      title: s.finance,
      onTap: () =>
          _push(context, ProfitLossScreen(operations: widget.operations)),
    ),
    MenuEntry.reports => _MoreRow(
      title: s.reports,
      onTap: () => _push(
        context,
        ReportsScreen(operations: widget.operations, stock: _stock),
      ),
    ),
    MenuEntry.insights => _MoreRow(
      title: s.insights,
      onTap: () =>
          _push(context, InsightsScreen(dataSource: widget.insightDataSource)),
    ),
    MenuEntry.cashFlowForecast => _MoreRow(
      title: s.cashFlowForecast,
      onTap: () => _push(
        context,
        CashFlowForecastScreen(dataSource: widget.cashFlowDataSource),
      ),
    ),
    MenuEntry.notifications => _MoreRow(
      title: s.notifications,
      onTap: () => _push(
        context,
        NotificationListScreen(
          operations: widget.operations,
          onOpenTarget: (notification) =>
              _openNotificationTarget(context, notification),
        ),
      ),
    ),
    MenuEntry.syncStatus => _MoreRow(
      title: s.syncStatus,
      onTap: () => _push(
        context,
        SyncStatusScreen(
          operations: widget.operations,
          onSyncNow: widget.syncNow == null ? null : _syncAndReload,
        ),
      ),
    ),
    MenuEntry.dataAndBackup => _MoreRow(
      title: s.dataAndBackup,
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
    MenuEntry.workers => _MoreRow(
      title: s.workers,
      onTap: widget.shopRepository == null
          ? null
          : () => _push(
              context,
              ShopMembersScreen(repository: widget.shopRepository!),
            ),
    ),
    MenuEntry.shopProfile => _MoreRow(
      title: s.shopProfile,
      // Named routes live on the app's root navigator, not the tab navigator.
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).pushNamed(AppRoutes.shopProfile),
    ),
    MenuEntry.settings => _MoreRow(
      title: s.settings,
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).pushNamed(AppRoutes.settings),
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
            ProductDetailsScreen(
              product: product,
              operations: operations,
              stock: _stock,
            ),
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

/// More-menu row: 15/500 label and a chevron, like the Figma "আরও" list.
class _MoreRow extends StatelessWidget {
  const _MoreRow({required this.title, required this.onTap});

  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: HxRow(
      title: title,
      onTap: onTap,
      trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
    ),
  );
}
