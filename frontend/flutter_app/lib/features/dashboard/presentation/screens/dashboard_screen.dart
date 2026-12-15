import 'package:material_ui/material_ui.dart';

import '../../domain/business_type_profile.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/quick_action_tile.dart';
import '../../../finance/domain/usecases/dashboard_calculator.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';
import 'today_entries_screen.dart';

/// SCR-DASH-01 Dashboard (Figma "Homepage") — FR-FIN-01, FR-INV-03, NFR-06.2, NFR-01.1.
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
    this.onVoice,
    this.onScanInvoice,
    this.onTransactions,
    this.onSuppliers,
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
  final VoidCallback? onReports;
  final VoidCallback? onSync;
  final VoidCallback? onVoice;
  final VoidCallback? onScanInvoice;
  final VoidCallback? onTransactions;
  final VoidCallback? onSuppliers;

  /// Shop business type; decides whether stock alerts sit above the quick actions.
  final String businessType;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final profile = BusinessTypeProfile.of(businessType);
    void newTransaction([TransactionKind kind = TransactionKind.sale]) =>
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ManualTransactionScreen(
              operations: operations,
              initialKind: kind,
            ),
          ),
        );
    void open(Widget screen) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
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
            .where((p) => p.isActive && p.stock <= p.minimumStock)
            .toList();
        final unread = operations.notifications.where((n) => !n.isRead).length;
        final pending = operations.syncQueue.length;
        String money(int? paisa) => paisa == null ? '—' : formatMoney(paisa);

        final stockAlerts = [
          for (final p in lowStock.take(3)) ...[
            HxNotice(
              tone: HxTone.danger,
              icon: Icons.warning_amber_rounded,
              title: s.lowStockTitle(p.name),
              body: s.lowStockBody('${p.stock} ${p.unit}'),
              onTap: onInventory,
            ),
            Hx.gap,
          ],
        ];
        final actions = [
          if (onVoice != null) (s.voiceEntry, Icons.mic_none, onVoice!),
          if (onScanInvoice != null)
            (s.scanInvoice, Icons.document_scanner_outlined, onScanInvoice!),
          (s.manualEntry, Icons.edit_note, newTransaction),
          if (onReports != null)
            (s.reports, Icons.bar_chart_outlined, onReports!),
          if (onTransactions != null)
            (s.viewTransactions, Icons.receipt_long_outlined, onTransactions!),
        ];

        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: HxPage(
              children: [
                // Greeting row: shop initial, greeting + name, sync dot, bell.
                Row(
                  children: [
                    HxAvatar(shopName, size: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.timeGreeting(DateTime.now()),
                            style: Hx.subtitle,
                          ),
                          Text(
                            shopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onSync != null)
                      _SquareButton(
                        tooltip: pending == 0
                            ? s.syncedShort
                            : s.pendingShort(pending),
                        onTap: onSync!,
                        child: Icon(
                          pending == 0
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_upload_outlined,
                          size: 20,
                          color: pending == 0
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ),
                    const SizedBox(width: 8),
                    _SquareButton(
                      tooltip: s.notifications,
                      onTap: onNotifications,
                      child: Badge(
                        isLabelVisible: unread > 0,
                        label: Text('$unread'),
                        child: const Icon(
                          Icons.notifications_none,
                          size: 20,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                Hx.gap,
                FadeSlideIn(
                  child: HxHeroCard(
                    label: s.cashBalance,
                    value: money(
                      summary.cashBalanceKnown
                          ? summary.cashBalancePaisa
                          : null,
                    ),
                    left:
                        '${s.todaySales} ${formatMoney(summary.todaySalesPaisa)}',
                    right:
                        '${s.expense} ${formatMoney(summary.todayExpensesPaisa)}',
                    onTap: onReports,
                  ),
                ),
                Hx.gap,
                HxPair(
                  HxStatTile(
                    label: s.cashReceived,
                    value: money(
                      summary.cashReceivedKnown
                          ? summary.cashReceivedTodayPaisa
                          : null,
                    ),
                    color: AppColors.success,
                    onTap: () => open(
                      TodayEntriesScreen.cashReceived(operations: operations),
                    ),
                  ),
                  HxStatTile(
                    label: s.creditSales,
                    value: formatMoney(summary.creditSalesTodayPaisa),
                    onTap: () => open(
                      TodayEntriesScreen.creditSales(operations: operations),
                    ),
                  ),
                ),
                Hx.gap,
                HxPair(
                  HxStatTile(
                    label: s.customerDues,
                    value: formatMoney(summary.customerDuesPaisa),
                    color: AppColors.due,
                    onTap: onCustomers,
                  ),
                  HxStatTile(
                    label: s.supplierPayments,
                    value: formatMoney(summary.supplierOutstandingPaisa),
                    color: AppColors.due,
                    onTap: onSuppliers,
                  ),
                ),
                if (!summary.cashBalanceKnown || !summary.cashReceivedKnown)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(s.cashHistoryIncomplete, style: Hx.subtitle),
                  ),
                Hx.gap,
                HxInfoCard(
                  color: Hx.warnTint,
                  title: s.latestInsight,
                  body: s.aiTipBody,
                  onTap: onInsights,
                ),
                Hx.gap,
                if (profile.stockFirst) ...stockAlerts,
                if (operations.products.isEmpty ||
                    operations.customers.isEmpty ||
                    operations.transactions.isEmpty) ...[
                  HxSection(s.gettingStarted),
                  HxCard(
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
                          (null, Icons.badge_outlined, s.addWorker, onWorkers!),
                        (
                          operations.transactions.isNotEmpty,
                          Icons.point_of_sale,
                          s.recordFirstSale,
                          newTransaction,
                        ),
                      ])
                        HxRow(
                          leading: Icon(icon, color: AppColors.primary),
                          title: label,
                          trailing: switch (done) {
                            true => const Icon(
                              Icons.check_circle,
                              color: AppColors.success,
                            ),
                            false => const Icon(
                              Icons.radio_button_unchecked,
                              color: AppColors.textMuted,
                            ),
                            null => const Icon(
                              Icons.chevron_right,
                              color: AppColors.textMuted,
                            ),
                          },
                          onTap: done == true ? null : onTap,
                        ),
                    ],
                  ),
                ],
                HxSection(s.quickActions),
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 360,
                    mainAxisExtent: 48,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 10,
                  ),
                  children: [
                    for (final (label, icon, onTap) in actions)
                      HxButton(label: label, icon: icon, onPressed: onTap),
                  ],
                ),
                if (!profile.stockFirst && stockAlerts.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  ...stockAlerts,
                ],
                if (operations.transactions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(s.noDataYet, style: Hx.subtitle),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({
    required this.child,
    required this.onTap,
    required this.tooltip,
  });

  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(dimension: 40, child: Center(child: child)),
      ),
    ),
  );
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
