import 'package:material_ui/material_ui.dart';

import '../../domain/business_type_profile.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/fintech_header.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/quick_action_tile.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../finance/domain/usecases/dashboard_calculator.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';

/// SCR-DASH-01 Dashboard — FR-FIN-01, FR-INV-03, NFR-06.2, NFR-01.1.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.shopName,
    required this.operations,
    required this.openingCashPaisa,
    required this.onCustomers,
    required this.onInventory,
    required this.onNotifications,
    required this.onInsights,
    this.businessType = 'other',
    this.onWorkers,
    this.onReports,
    this.onSync,
  });

  final String shopName;
  final MerchantOperationsController operations;
  final int openingCashPaisa;
  final VoidCallback onCustomers;
  final VoidCallback onInventory;
  final VoidCallback onNotifications;
  final VoidCallback onInsights;

  /// Opens worker management; null hides the setup item.
  final VoidCallback? onWorkers;

  /// Opens reports hub from the hero summary card.
  final VoidCallback? onReports;

  /// Opens sync status from the header pill.
  final VoidCallback? onSync;

  /// Shop business type; reorders shortcuts and sections only.
  final String businessType;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final profile = BusinessTypeProfile.of(businessType);
    void newTransaction(TransactionKind kind) => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ManualTransactionScreen(operations: operations, initialKind: kind),
      ),
    );
    final quickActions = [
      for (final action in profile.quickActions)
        switch (action) {
          QuickAction.sale => (
            s.sale,
            Icons.point_of_sale,
            AppColors.primary,
            () => newTransaction(TransactionKind.sale),
          ),
          QuickAction.purchase => (
            s.purchase,
            Icons.shopping_cart_outlined,
            AppColors.info,
            () => newTransaction(TransactionKind.purchase),
          ),
          QuickAction.expense => (
            s.expense,
            Icons.payments_outlined,
            AppColors.warning,
            () => newTransaction(TransactionKind.expense),
          ),
          QuickAction.customerDue => (
            s.customerDue,
            Icons.menu_book_outlined,
            AppColors.primary,
            onCustomers,
          ),
          QuickAction.inventory => (
            s.inventory,
            Icons.inventory_2_outlined,
            AppColors.primaryDark,
            onInventory,
          ),
        },
    ];
    return AnimatedBuilder(
      animation: operations,
      builder: (context, _) {
        final summary = DashboardCalculator.calculate(
          transactions: operations.transactions,
          payments: operations.payments,
          customers: operations.customers,
          suppliers: operations.suppliers,
          openingCashPaisa: openingCashPaisa,
        );
        final lowStock = operations.products
            .where(
              (product) =>
                  product.isActive && product.stock <= product.minimumStock,
            )
            .toList();
        final unreadCount = operations.notifications
            .where((notification) => !notification.isRead)
            .length;
        final pendingSyncCount = operations.syncQueue.length;
        // (label, paisa or null when unknown, icon, colour)
        final today = [
          (
            s.todayExpenses,
            summary.todayExpensesPaisa,
            Icons.trending_down,
            null,
          ),
          (
            s.cashReceived,
            summary.cashReceivedKnown ? summary.cashReceivedTodayPaisa : null,
            Icons.account_balance_wallet_outlined,
            null,
          ),
          (
            s.creditSales,
            summary.creditSalesTodayPaisa,
            Icons.receipt_long_outlined,
            null,
          ),
        ];
        final position = [
          (
            s.customerDues,
            summary.customerDuesPaisa,
            Icons.people_outline,
            AppColors.due,
          ),
          (
            s.cashBalance,
            summary.cashBalanceKnown ? summary.cashBalancePaisa : null,
            Icons.savings_outlined,
            null,
          ),
          (
            s.supplierPayments,
            summary.supplierOutstandingPaisa,
            Icons.local_shipping_outlined,
            AppColors.warning,
          ),
        ];
        final lowStockSection = [
          if (lowStock.isNotEmpty) ...[
            SectionHeader(s.lowStock),
            FadeSlideIn(
              index: 8,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final product in lowStock.take(3))
                      ListTile(
                        leading: const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.warning,
                        ),
                        title: Text(product.name),
                        subtitle: Text(
                          '${product.stock} ${product.unit} · ${s.minimumStock}: ${product.minimumStock}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: onInventory,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ];
        Widget grid(List<(String, int?, IconData, Color?)> items, int offset) =>
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 280,
                mainAxisExtent: 116,
                mainAxisSpacing: AppSpacing.s,
                crossAxisSpacing: AppSpacing.s,
              ),
              children: [
                for (final (i, (label, paisa, icon, color)) in items.indexed)
                  FadeSlideIn(
                    index: offset + i,
                    child: StatCard(
                      label: label,
                      value: '—',
                      paisa: paisa,
                      icon: icon,
                      valueColor: color,
                    ),
                  ),
              ],
            );
        return Scaffold(
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              FintechHeader(
                title: shopName,
                badgeLabel: s.yourBusiness,
                badgeIcon: Icons.storefront_outlined,
                statusLabel: pendingSyncCount == 0
                    ? s.syncedShort
                    : s.pendingShort(pendingSyncCount),
                statusColor: pendingSyncCount == 0
                    ? const Color(0xFF6EE7B7)
                    : const Color(0xFFFCD34D),
                onStatusTap: onSync,
                actions: [
                  IconButton(
                    tooltip: s.notifications,
                    color: Colors.white,
                    icon: Badge(
                      isLabelVisible: unreadCount > 0,
                      label: Text('$unreadCount'),
                      child: const Icon(Icons.notifications_outlined),
                    ),
                    onPressed: onNotifications,
                  ),
                ],
                headline: s.today,
                dateLabel: formatDate(DateTime.now()),
                summaryCard: FadeSlideIn(
                  child: ReceivablePayableCard(
                    leftLabel: s.receivableLabel,
                    leftSubtitle: s.customerDues,
                    leftPaisa: summary.customerDuesPaisa,
                    rightLabel: s.payableLabel,
                    rightSubtitle: s.supplierPayments,
                    rightPaisa: summary.supplierOutstandingPaisa,
                    bottomLabel: s.todaySales,
                    bottomPaisa: summary.todaySalesPaisa,
                    bottomActionLabel: onReports == null ? null : s.viewReports,
                    onBottomAction: onReports,
                  ),
                ),
              ),
              ResponsiveContent(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.l,
                    0,
                    AppSpacing.l,
                    AppSpacing.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (operations.transactions.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.s),
                          child: Text(
                            s.noDataYet,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textMuted),
                          ),
                        ),
                      // New shop: real setup state from local records, never sample figures.
                      if (operations.products.isEmpty ||
                          operations.customers.isEmpty ||
                          operations.transactions.isEmpty) ...[
                        SectionHeader(s.gettingStarted),
                        Card(
                          child: Column(
                            children: [
                              for (final (done, icon, label, onTap) in [
                                (
                                  operations.products.isNotEmpty,
                                  Icons.inventory_2_outlined,
                                  s.addProduct,
                                  onInventory,
                                ),
                                (
                                  operations.customers.isNotEmpty,
                                  Icons.person_add_alt,
                                  s.addCustomer,
                                  onCustomers,
                                ),
                                if (onWorkers != null)
                                  (
                                    null,
                                    Icons.badge_outlined,
                                    s.addWorker,
                                    onWorkers!,
                                  ),
                                (
                                  operations.transactions.isNotEmpty,
                                  Icons.point_of_sale,
                                  s.recordFirstSale,
                                  () => newTransaction(TransactionKind.sale),
                                ),
                              ])
                                ListTile(
                                  leading: Icon(icon, color: AppColors.primary),
                                  title: Text(label),
                                  trailing: switch (done) {
                                    true => const Icon(
                                      Icons.check_circle,
                                      color: AppColors.success,
                                    ),
                                    false => const Icon(
                                      Icons.radio_button_unchecked,
                                    ),
                                    null => const Icon(Icons.chevron_right),
                                  },
                                  onTap: done == true ? null : onTap,
                                ),
                            ],
                          ),
                        ),
                      ],
                      SectionHeader(s.quickActions),
                      GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 120,
                              mainAxisExtent: 98,
                              mainAxisSpacing: AppSpacing.s,
                              crossAxisSpacing: AppSpacing.s,
                            ),
                        children: [
                          for (final (i, (label, icon, tint, onTap))
                              in quickActions.indexed)
                            FadeSlideIn(
                              index: i + 1,
                              child: QuickActionTile(
                                label: label,
                                icon: icon,
                                tint: tint,
                                onTap: onTap,
                              ),
                            ),
                        ],
                      ),
                      if (profile.stockFirst) ...lowStockSection,
                      SectionHeader(s.todayOverview),
                      grid(today, 2),
                      SectionHeader(s.businessOverview),
                      grid(position, 5),
                      if (!summary.cashBalanceKnown ||
                          !summary.cashReceivedKnown)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.s),
                          child: Text(
                            s.cashHistoryIncomplete,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      if (!profile.stockFirst) ...lowStockSection,
                      const SizedBox(height: AppSpacing.l),
                      FadeSlideIn(
                        index: 9,
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            leading: const Icon(Icons.auto_awesome_outlined),
                            title: Text(s.latestInsight),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: onInsights,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Large tap target for a frequent action (kept for any external callers).
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      QuickActionTile(label: label, icon: icon, onTap: onTap);
}
