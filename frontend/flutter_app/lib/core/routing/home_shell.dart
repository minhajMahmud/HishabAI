import '../../features/direct_payments/data/shop_payment_api.dart';
import '../../features/direct_payments/presentation/payment_methods_screen.dart';
import '../../features/direct_payments/presentation/payment_requests_screen.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../network/api_client.dart';
import '../network/session_store_io.dart'
    if (dart.library.js_interop) '../network/session_store_web.dart';

import '../../features/transactions/data/datasources/voice_transaction_data_source.dart';
import '../../features/customers/presentation/screens/customer_details_screen.dart';
import '../../features/customers/presentation/screens/customer_list_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/worker_home_screen.dart';
import '../../features/data_management/presentation/screens/data_backup_screen.dart';
import '../../features/finance/presentation/screens/cash_flow_forecast_screen.dart';
import '../../features/finance/presentation/screens/journal_screen.dart';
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
import '../../features/transactions/presentation/providers/merchant_operations_controller.dart';
import '../../features/transactions/presentation/screens/transaction_list_screen.dart';
import '../../features/transactions/presentation/screens/transaction_confirmation_screen.dart';
import '../../features/transactions/presentation/screens/voice_transaction_screen.dart';
import '../../shared/models/merchant_records.dart';
import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/adaptive_navigation.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/hishab_ui.dart';
import '../widgets/motion.dart';
import '../widgets/shell_header.dart';
import '../widgets/state_view.dart';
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
    this.onLogout,
    this.onGenerateRoute,
    this.insightDataSource = const DemoInsightDataSource(),
    this.voiceDataSource = const DemoVoiceTransactionDataSource(),
    this.cashFlowDataSource = const DemoCashFlowForecastDataSource(),
    this.invoiceOcrDataSource = const DemoInvoiceOcrDataSource(),
    this.syncNow,
    this.journal,
    this.backupApi,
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
  final JournalLoader? journal;
  final ApiClient? backupApi;

  /// Uploads pending offline records; null when no backend is configured.
  final Future<String?> Function(String shopId)? syncNow;

  /// Portal to show; see [RoleNavigation]. Defaults to the only role authentication assigns today.
  final AppRole role;

  /// Signed-in person's name, shown on the worker home.
  final String userName;

  /// Needed for the owner's staff screen; null hides nothing but disables that entry.
  final ShopRepository? shopRepository;

  /// Shown at the foot of the More page; null hides the button.
  final Future<void> Function()? onLogout;

  /// The app's named routes, opened inside the current tab.
  final RouteFactory? onGenerateRoute;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Bumped when the open tab is tapped again, which returns it to its first page.
  int _resets = 0;

  bool get _isOwner => widget.role == AppRole.shopOwner;
  bool _can(String permission) => widget.operations.can(permission);
  bool get _canScan => RoleNavigation.canOpen(
    widget.role,
    MenuEntry.scanInvoice,
    widget.operations.permissions,
  );

  @override
  void initState() {
    super.initState();
    final saved = RoleNavigation.sectionsFor(
      widget.role,
    ).indexWhere((section) => section.name == readLastSection());
    if (saved >= 0) _index = saved;
    widget.operations.load(widget.shopId);
    widget.operations.addListener(_uploadNewEntries);
    _syncAndReload();
    // Retries what an offline device queued and pulls entries made on other devices (worker sales).
    _periodicSync = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_syncing || widget.operations.isLoading) return;
      _tried.clear();
      _syncAndReload();
    });
  }

  Timer? _periodicSync;

  @override
  void dispose() {
    _periodicSync?.cancel();
    widget.operations.removeListener(_uploadNewEntries);
    super.dispose();
  }

  bool _syncing = false;

  /// Queued operations already tried once, so an offline device does not retry in a loop.
  final _tried = <String>{};

  /// Uploads each new local entry right after it is saved. Entries that could not be sent stay queued and
  /// go with the next entry, the next sign-in or a manual sync.
  void _uploadNewEntries() {
    if (_syncing || widget.operations.isLoading) return;
    if (widget.operations.syncQueue.any(
      (item) => item.status == 'PENDING' && !_tried.contains(item.id),
    )) {
      _syncAndReload();
    }
  }

  /// Last sync result: null when the server accepted everything; drives the worker's offline banner.
  String? _syncError;

  /// Returns an SRS error ID, or null when every pending record was accepted.
  Future<String?> _syncAndReload() async {
    final sync = widget.syncNow;
    if (sync == null) return null;
    _syncing = true;
    _tried.addAll(widget.operations.syncQueue.map((item) => item.id));
    final String? error;
    try {
      error = await sync(widget.shopId);
    } finally {
      _syncing = false;
    }
    if (mounted) {
      setState(() => _syncError = error);
      await widget.operations.refresh();
    }
    await _countPendingPayments();
    return error;
  }

  int _pendingPayments = 0;

  /// Shop-side notice for customer payments to verify; any failure keeps the last count.
  Future<void> _countPendingPayments() async {
    final api = widget.backupApi;
    if (api == null ||
        !RoleNavigation.canOpen(
          widget.role,
          MenuEntry.paymentRequests,
          widget.operations.permissions,
        )) {
      return;
    }
    try {
      final n = (await ShopPaymentApi(api).requests(status: 'pending')).length;
      if (mounted && n != _pendingPayments) setState(() => _pendingPayments = n);
    } catch (_) {}
  }

  void _openPaymentRequests(BuildContext context) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => PaymentRequestsScreen(
            api: ShopPaymentApi(widget.backupApi!),
            onRecorded: _syncAndReload,
          ),
        ),
      )
      .then((_) => _countPendingPayments());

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
    return ShellActions(
      operations: widget.operations,
      onScanInvoice: _canScan ? _openInvoiceCapture : null,
      onNotifications: _isOwner || _can(ShopPermission.notifications)
          ? _openNotifications
          : null,
      child: AdaptiveNavigationScaffold(
        selectedIndex: index,
        onSelected: (i) => i == index ? setState(() => _resets++) : _open(i),
        onGenerateRoute: widget.onGenerateRoute,
        brandLabel: widget.shopName,
        destinations: [
          for (final item in sections)
            switch (RoleNavigation.destination(item, s)) {
              (final icon, final selected, final label) => NavDestination(
                icon: icon,
                selectedIcon: selected,
                label: label,
                barLabel: item == AppSection.voice ? s.voiceEntry : null,
              ),
            },
        ],
        body: KeyedSubtree(
          key: ValueKey((section, _resets)),
          // Builder gives a context inside the tab's Navigator, so _push keeps the nav bar visible.
          child: Builder(builder: (tab) => _sectionBody(tab, section)),
        ),
      ),
    );
  }

  void _selectSection(AppSection section) {
    final i = RoleNavigation.sectionsFor(widget.role).indexOf(section);
    if (i >= 0) _open(i);
  }

  void _open(int i) {
    setState(() => _index = i);
    writeLastSection(RoleNavigation.sectionsFor(widget.role)[i].name);
  }

  Widget _sectionBody(BuildContext context, AppSection section) {
    final s = AppStrings.of(context);
    return switch (section) {
      AppSection.dashboard => DashboardScreen(
        shopName: widget.shopName,
        openingCashPaisa: widget.openingCashPaisa,
        operations: widget.operations,
        onCustomers: () => _selectSection(AppSection.khata),
        onInventory: () => _selectSection(AppSection.inventory),
        onScanInvoice: () => _openInvoiceCapture(context),
        onTransactions: () => _push(
          context,
          TransactionListScreen(
            operations: widget.operations,
            ownerActions: _isOwner,
          ),
        ),
        onSuppliers: () =>
            _push(context, SupplierListScreen(
              operations: widget.operations,
              onReauthenticate: _isOwner ? widget.onReauthenticate : null,
            )),
        onNotifications: () => _openNotifications(context),
        pendingPayments: _pendingPayments,
        onPaymentRequests: () => _openPaymentRequests(context),
        onInsights: () => _push(
          context,
          InsightsScreen(
            dataSource: widget.insightDataSource,
            syncFirst: _syncAndReload,
          ),
        ),
        onReports: () =>
            _push(context, ReportsScreen(operations: widget.operations)),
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
        onTransactions: () => _push(
          context,
          TransactionListScreen(
            operations: widget.operations,
            ownerActions: _isOwner,
          ),
        ),
        onCustomers: () => _selectSection(AppSection.khata),
        onInventory: () => _selectSection(AppSection.inventory),
        onRefresh: () async {
          await _syncAndReload();
        },
        syncError: _syncError,
        onRetrySync: _syncAndReload,
        onNotifications: _can(ShopPermission.notifications)
            ? () => _openNotifications(context)
            : null,
        onScanInvoice: _canScan ? () => _openInvoiceCapture(context) : null,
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
        onConfirmDraft: (draft, beforeSave) => _push(
          context,
          TransactionConfirmationScreen(
            draft: draft,
            operations: widget.operations,
            beforeSave: beforeSave,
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
        ownerActions: _isOwner,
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
    final looks = {
      MenuGroup.shop: (
        s.sectionShop,
        Icons.storefront_outlined,
        AppColors.warning,
      ),
      MenuGroup.business: (
        s.sectionBusiness,
        Icons.swap_horiz,
        AppColors.primary,
      ),
      MenuGroup.analysis: (
        s.sectionAnalysis,
        Icons.bar_chart,
        AppColors.success,
      ),
      MenuGroup.account: (
        s.sectionAccount,
        Icons.storage_outlined,
        AppColors.scan,
      ),
    };
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        leading: IconButton(
          tooltip: s.back,
          icon: const Icon(Icons.arrow_back),
          style: IconButton.styleFrom(backgroundColor: AppColors.surface),
          onPressed: () => _selectSection(
            _isOwner ? AppSection.dashboard : AppSection.workerHome,
          ),
        ),
        title: Text(s.more),
        actions: [
          if (_canScan) ScanPill(onTap: () => _openInvoiceCapture(context)),
          NotificationBell(
            operations: widget.operations,
            onTap: () => _openNotifications(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: HxPage(
        children: [
          HxHero(
            art: 'hero_shop',
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.white,
                  child: Text(
                    widget.shopName.characters.firstOrNull?.toUpperCase() ?? '',
                    style: Hx.section.copyWith(
                      fontSize: 22,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const HxRule(height: 40, color: Color(0x66FFFFFF)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.shopName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hx.section.copyWith(
                          fontSize: 20,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        _isOwner ? s.ownerRole : s.roleLabel('worker'),
                        style: hxHeroLabel,
                      ),
                    ],
                  ),
                ),
                // Room for the shop picture on the right.
                const SizedBox(width: 110),
              ],
            ),
          ),
          for (final (i, MapEntry(key: group, value: entries))
              in groups.entries.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: FadeSlideIn(
                index: i,
                child: _MoreGroup(
                  title: looks[group]!.$1,
                  icon: looks[group]!.$2,
                  color: looks[group]!.$3,
                  options: s.optionCount(entries.length),
                  children: [
                    for (final entry in entries) _menuTile(context, s, entry),
                  ],
                ),
              ),
            ),
          if (widget.onLogout != null) ...[
            const SizedBox(height: 14),
            HxButton(
              kind: HxButtonKind.white,
              icon: Icons.logout,
              label: s.logout,
              onPressed: () => _logout(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _menuTile(
    BuildContext context,
    AppStrings s,
    MenuEntry entry,
  ) => switch (entry) {
    MenuEntry.transactions => _MoreRow(
      icon: Icons.swap_horiz,
      color: AppColors.primary,
      title: s.transactions,
      onTap: () => _push(
        context,
        TransactionListScreen(
          operations: widget.operations,
          ownerActions: _isOwner,
        ),
      ),
    ),
    MenuEntry.scanInvoice => _MoreRow(
      icon: Icons.document_scanner_outlined,
      color: AppColors.primary,
      title: s.scanInvoice,
      onTap: () => _openInvoiceCapture(context),
    ),
    MenuEntry.inventory => _MoreRow(
      icon: Icons.inventory_2_outlined,
      color: AppColors.warning,
      title: s.inventory,
      onTap: () => _push(
        context,
        InventoryDashboardScreen(
          operations: widget.operations,
          ownerActions: _isOwner,
        ),
      ),
    ),
    MenuEntry.suppliers => _MoreRow(
      icon: Icons.local_shipping_outlined,
      color: AppColors.scan,
      title: s.suppliers,
      onTap: () =>
          _push(context, SupplierListScreen(
              operations: widget.operations,
              onReauthenticate: _isOwner ? widget.onReauthenticate : null,
            )),
    ),
    MenuEntry.paymentHistory => _MoreRow(
      icon: Icons.receipt_long_outlined,
      color: AppColors.warning,
      title: s.paymentHistory,
      onTap: () =>
          _push(context, PaymentHistoryScreen(operations: widget.operations)),
    ),
    MenuEntry.finance => _MoreRow(
      icon: Icons.account_balance_wallet_outlined,
      color: AppColors.success,
      title: s.finance,
      onTap: () =>
          _push(
            context,
            ProfitLossScreen(
              operations: widget.operations,
              journal: widget.journal,
            ),
          ),
    ),
    MenuEntry.reports => _MoreRow(
      icon: Icons.bar_chart,
      color: AppColors.scan,
      title: s.reports,
      onTap: () => _push(context, ReportsScreen(operations: widget.operations)),
    ),
    MenuEntry.insights => _MoreRow(
      icon: Icons.auto_awesome_outlined,
      color: AppColors.primary,
      title: s.insights,
      onTap: () =>
          _push(context, InsightsScreen(
            dataSource: widget.insightDataSource,
            syncFirst: _syncAndReload,
          )),
    ),
    MenuEntry.cashFlowForecast => _MoreRow(
      icon: Icons.trending_up,
      color: AppColors.due,
      title: s.cashFlowForecast,
      onTap: () => _push(
        context,
        CashFlowForecastScreen(dataSource: widget.cashFlowDataSource),
      ),
    ),
    // Online-only (server): hidden in a build without a server.
    MenuEntry.paymentRequests => _MoreRow(
      icon: Icons.verified_outlined,
      color: AppColors.success,
      title: s.paymentRequestsTitle,
      onTap: widget.backupApi == null
          ? null
          : () => _openPaymentRequests(context),
    ),
    MenuEntry.paymentMethods => _MoreRow(
      icon: Icons.account_balance_wallet_outlined,
      color: AppColors.primary,
      title: s.paymentMethodsTitle,
      onTap: widget.backupApi == null
          ? null
          : () => _push(
              context,
              PaymentMethodsScreen(api: ShopPaymentApi(widget.backupApi!)),
            ),
    ),
    MenuEntry.notifications => _MoreRow(
      icon: Icons.notifications_none,
      color: AppColors.scan,
      title: s.notifications,
      onTap: () => _openNotifications(context),
    ),
    MenuEntry.dataAndBackup => _MoreRow(
      icon: Icons.storage_outlined,
      color: AppColors.scan,
      title: s.dataAndBackup,
      onTap: () =>
          _push(context, DataBackupScreen(
            operations: widget.operations,
            api: widget.backupApi,
          )),
    ),
    MenuEntry.workers => _MoreRow(
      icon: Icons.people_outline,
      color: AppColors.due,
      title: s.workers,
      onTap: widget.shopRepository == null
          ? null
          : () => _push(
              context,
              ShopMembersScreen(repository: widget.shopRepository!),
            ),
    ),
    MenuEntry.shopProfile => _MoreRow(
      icon: Icons.storefront_outlined,
      color: AppColors.warning,
      title: s.shopProfile,
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.shopProfile),
    ),
    MenuEntry.settings => _MoreRow(
      icon: Icons.settings_outlined,
      color: AppColors.primary,
      title: s.settings,
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.settings),
    ),
  };

  Future<void> _logout(BuildContext context) async {
    final s = AppStrings.of(context);
    final message = widget.operations.syncQueue.isEmpty
        ? s.logoutConfirm
        : '${s.logoutConfirm}\n\n${s.logoutPendingSync}';
    final ok = await showConfirmDialog(
      context,
      message: message,
      confirmLabel: s.logout,
    );
    if (!ok || !context.mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    await widget.onLogout!();
    navigator.popUntil((r) => r.isFirst);
  }

  void _openInvoiceCapture(BuildContext context) => _push(
    context,
    InvoiceCaptureScreen(
      operations: widget.operations,
      dataSource: widget.invoiceOcrDataSource,
      onConfirmDraft: (draft, beforeSave) => _push(
        context,
        TransactionConfirmationScreen(
          draft: draft,
          operations: widget.operations,
          beforeSave: beforeSave,
        ),
      ),
    ),
  );

  void _openNotifications(BuildContext context) => _push(
    context,
    NotificationListScreen(
      operations: widget.operations,
      onOpenTarget: (notification) =>
          _openNotificationTarget(context, notification),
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
            SupplierLedgerScreen(
              supplier: supplier,
              operations: operations,
              onReauthenticate: _isOwner ? widget.onReauthenticate : null,
            ),
          );
        }
    }
  }
}

/// More-menu group: tinted icon, title and option count; the arrow opens its rows.
class _MoreGroup extends StatefulWidget {
  const _MoreGroup({
    required this.title,
    required this.icon,
    required this.color,
    required this.options,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Color color;
  final String options;
  final List<Widget> children;

  @override
  State<_MoreGroup> createState() => _MoreGroupState();
}

class _MoreGroupState extends State<_MoreGroup> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => HxCard(
    divided: false,
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
    children: [
      Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: _open ? 6 : 12),
            child: Row(
              children: [
                HxTile(widget.icon, color: widget.color, size: _open ? 44 : 60),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: Hx.section.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!_open) Text(widget.options, style: Hx.body),
                    ],
                  ),
                ),
                Icon(
                  _open ? Icons.expand_less : Icons.expand_more,
                  size: 30,
                  color: AppColors.text,
                ),
              ],
            ),
          ),
        ),
      ),
      if (_open)
        Padding(
          padding: const EdgeInsets.only(left: 30, bottom: 4),
          child: Column(
            children: [
              for (final (i, row) in widget.children.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 50),
                row,
              ],
            ],
          ),
        ),
    ],
  );
}

/// More-menu row: small tinted icon, label and a chevron.
class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            HxTile(icon, color: color, size: 34),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: Hx.body.copyWith(fontSize: 16, color: AppColors.text),
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.text),
          ],
        ),
      ),
    ),
  );
}
