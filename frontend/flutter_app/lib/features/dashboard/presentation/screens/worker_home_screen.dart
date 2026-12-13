import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hover_card.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/widgets/transaction_list_item.dart';
import '../../../customers/presentation/screens/add_customer_screen.dart';
import '../../../inventory/presentation/screens/add_product_screen.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';
import '../../../transactions/presentation/screens/transaction_details_screen.dart';
import 'dashboard_screen.dart';

/// Shop Worker home (srs_amendment_roles.md AR-WORK-06): shortcuts for the operations the owner allowed,
/// connection and sync state, and recent entries. Money summaries need `reports`; stock alerts need
/// `inventory`. Figures come from the shop records downloaded at sync, never from samples.
class WorkerHomeScreen extends StatelessWidget {
  const WorkerHomeScreen({
    super.key,
    required this.shopName,
    required this.operations,
    required this.onTransactions,
    required this.onRefresh,
    required this.onSyncStatus,
    this.workerName = '',
    this.syncError,
    this.onNotifications,
    this.onVoice,
    this.onScanInvoice,
  });

  final String shopName;
  final String workerName;
  final MerchantOperationsController operations;
  final VoidCallback onTransactions;

  /// Uploads pending entries, downloads shop records and reloads (pull to refresh).
  final Future<void> Function() onRefresh;
  final VoidCallback onSyncStatus;

  /// Last sync error ID; null when the server accepted everything.
  final String? syncError;

  /// Null when the worker lacks the permission (the entry is hidden).
  final VoidCallback? onNotifications;
  final VoidCallback? onVoice;
  final VoidCallback? onScanInvoice;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final can = operations.can;
    void open(Widget screen) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    void newTransaction(TransactionKind kind) => open(
      ManualTransactionScreen(operations: operations, initialKind: kind),
    );
    final actions = [
      if (can(ShopPermission.sales))
        (
          s.addSale,
          Icons.point_of_sale,
          () => newTransaction(TransactionKind.sale),
        ),
      if (can(ShopPermission.purchases)) ...[
        (
          s.addPurchase,
          Icons.shopping_cart_outlined,
          () => newTransaction(TransactionKind.purchase),
        ),
        (
          s.addExpense,
          Icons.payments_outlined,
          () => newTransaction(TransactionKind.expense),
        ),
      ],
      if (can(ShopPermission.payments))
        (
          s.receivePayment,
          Icons.account_balance_wallet_outlined,
          () => open(
            RecordPaymentScreen(
              operations: operations,
              direction: PaymentDirection.customerReceipt,
            ),
          ),
        ),
      if (can(ShopPermission.customers))
        (
          s.addCustomer,
          Icons.person_add_alt,
          () => open(AddCustomerScreen(operations: operations)),
        ),
      if (can(ShopPermission.inventory))
        (
          s.addProduct,
          Icons.add_box_outlined,
          () => open(AddProductScreen(operations: operations)),
        ),
      if (onVoice != null) (s.voice, Icons.mic_none, onVoice!),
      if (onScanInvoice != null)
        (s.scanInvoice, Icons.document_scanner_outlined, onScanInvoice!),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shopName),
            if (workerName.isNotEmpty)
              Text(workerName, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
        actions: [
          if (onNotifications != null)
            ListenableBuilder(
              listenable: operations,
              builder: (context, _) {
                final unread = operations.notifications
                    .where((n) => !n.isRead)
                    .length;
                return IconButton(
                  tooltip: s.notifications,
                  onPressed: onNotifications,
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text('$unread'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                );
              },
            ),
        ],
      ),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          final now = DateTime.now();
          int today(TransactionKind kind) => operations.transactions
              .where(
                (t) =>
                    t.kind == kind &&
                    !t.isCancelled &&
                    DateUtils.isSameDay(t.occurredAt, now),
              )
              .fold<int>(0, (sum, t) => sum + t.totalPaisa);
          final lowStock = operations.products
              .where((p) => p.isActive && p.stock <= p.minimumStock)
              .length;
          final dues = operations.customers.fold<int>(
            0,
            (sum, c) => sum + (c.duePaisa > 0 ? c.duePaisa : 0),
          );
          final pending = operations.syncQueue.length;
          final recent = [...operations.transactions]
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          final stats = [
            if (can(ShopPermission.reports)) ...[
              (s.todaySales, today(TransactionKind.sale), Icons.trending_up),
              if (can(ShopPermission.purchases)) ...[
                (
                  s.todayPurchases,
                  today(TransactionKind.purchase),
                  Icons.shopping_cart_outlined,
                ),
                (
                  s.todayExpenses,
                  today(TransactionKind.expense),
                  Icons.trending_down,
                ),
              ],
              (s.customerDues, dues, Icons.people_outline),
            ],
          ];
          return RefreshIndicator(
            onRefresh: onRefresh,
            child: ResponsiveContent(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.l),
                children: [
                  if (syncError != null)
                    _SyncBanner(
                      message: syncError == 'ERR-SYNC-002'
                          ? s.offlineBanner(pending)
                          : s.syncProblemBanner,
                      offline: syncError == 'ERR-SYNC-002',
                      onTap: onSyncStatus,
                    ),
                  SectionHeader(s.quickActions),
                  if (onVoice != null || can(ShopPermission.sales)) ...[
                    Row(
                      children: [
                        if (onVoice != null)
                          Expanded(
                            child: HoverLift(
                              scale: 1.03,
                              highlightBorder: true,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppRadius.l),
                                onTap: onVoice,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.l,
                                    horizontal: AppSpacing.m,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        AppColors.primary,
                                        AppColors.primaryDark,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.l,
                                    ),
                                    boxShadow: AppShadows.soft,
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.18,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.mic,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.s),
                                      Text(
                                        s.voice,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (onVoice != null &&
                            (onScanInvoice != null ||
                                can(ShopPermission.sales)))
                          const SizedBox(width: AppSpacing.s),
                        if (onScanInvoice != null)
                          Expanded(
                            child: HoverLift(
                              scale: 1.03,
                              highlightBorder: true,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppRadius.l),
                                onTap: onScanInvoice,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.l,
                                    horizontal: AppSpacing.m,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.l,
                                    ),
                                    border: Border.all(
                                      color: AppColors.outline,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: const BoxDecoration(
                                          color: AppColors.primaryLight,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.document_scanner_outlined,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.s),
                                      Text(
                                        s.scanInvoice,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: AppColors.text,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.m),
                  ],
                  if (actions.isEmpty)
                    StateView(
                      icon: Icons.lock_outline,
                      message: s.error('ERR-SEC-002'),
                    )
                  else
                    GridView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 160,
                            mainAxisExtent: 92,
                            mainAxisSpacing: AppSpacing.s,
                            crossAxisSpacing: AppSpacing.s,
                          ),
                      children: [
                        for (final (i, (label, icon, onTap)) in actions.indexed)
                          FadeSlideIn(
                            index: i,
                            child: ActionTile(
                              label: label,
                              icon: icon,
                              onTap: onTap,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.m),
                  Wrap(
                    spacing: AppSpacing.s,
                    runSpacing: AppSpacing.s,
                    children: [
                      for (final (label, paisa, icon) in stats)
                        SizedBox(
                          width: 200,
                          child: StatCard(
                            label: label,
                            value: '',
                            paisa: paisa,
                            icon: icon,
                          ),
                        ),
                      if (can(ShopPermission.inventory))
                        SizedBox(
                          width: 200,
                          child: StatCard(
                            label: s.lowStock,
                            value: '$lowStock',
                            icon: Icons.warning_amber_outlined,
                            valueColor: lowStock > 0 ? AppColors.warning : null,
                          ),
                        ),
                      SizedBox(
                        width: 200,
                        child: InkWell(
                          onTap: onSyncStatus,
                          child: StatCard(
                            label: s.pendingSync,
                            value: '$pending',
                            icon: Icons.sync_outlined,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SectionHeader(
                    s.transactions,
                    trailing: TextButton(
                      onPressed: onTransactions,
                      child: Text(s.viewAll),
                    ),
                  ),
                  if (recent.isEmpty)
                    StateView(
                      icon: Icons.receipt_long_outlined,
                      message: s.noTransactions,
                    )
                  else
                    for (final (i, t) in recent.take(5).indexed)
                      FadeSlideIn(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.s),
                          child: TransactionListItem(
                            transaction: t,
                            onTap: () => open(
                              TransactionDetailsScreen(
                                transaction: t,
                                operations: operations,
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Connection or upload problem; entries stay on the phone and are never shown as saved on the server.
class _SyncBanner extends StatelessWidget {
  const _SyncBanner({
    required this.message,
    required this.offline,
    required this.onTap,
  });

  final String message;
  final bool offline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = offline ? AppColors.warning : AppColors.due;
    return Card(
      color: color.withValues(alpha: 0.1),
      child: ListTile(
        leading: Icon(
          offline ? Icons.cloud_off_outlined : Icons.sync_problem_outlined,
          color: color,
        ),
        title: Text(message),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
