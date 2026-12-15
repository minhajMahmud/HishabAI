import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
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
import '../../../transactions/presentation/screens/transaction_list_screen.dart';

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
    this.onCustomers,
    this.onInventory,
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

  final VoidCallback? onCustomers;
  final VoidCallback? onInventory;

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
    void openToday(TransactionKind kind) => open(
      TransactionListScreen(
        operations: operations,
        initialKind: kind,
        initialToday: true,
      ),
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
      if (onScanInvoice != null)
        (s.scanInvoice, Icons.document_scanner_outlined, onScanInvoice!),
    ];
    return Scaffold(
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
          final unread = operations.notifications
              .where((n) => !n.isRead)
              .length;
          final recent = [...operations.transactions]
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          final tiles = <Widget>[
            if (can(ShopPermission.reports)) ...[
              HxStatTile(
                label: s.todaySales,
                value: formatMoney(today(TransactionKind.sale)),
                onTap: () => openToday(TransactionKind.sale),
              ),
              if (can(ShopPermission.purchases)) ...[
                HxStatTile(
                  label: s.todayPurchases,
                  value: formatMoney(today(TransactionKind.purchase)),
                  onTap: () => openToday(TransactionKind.purchase),
                ),
                HxStatTile(
                  label: s.todayExpenses,
                  value: formatMoney(today(TransactionKind.expense)),
                  onTap: () => openToday(TransactionKind.expense),
                  color: AppColors.due,
                ),
              ],
              HxStatTile(
                label: s.customerDues,
                value: formatMoney(dues),
                onTap: onCustomers,
                color: AppColors.due,
              ),
            ],
            if (can(ShopPermission.inventory))
              HxStatTile(
                label: s.lowStock,
                value: '$lowStock',
                onTap: onInventory,
                color: lowStock > 0 ? AppColors.warning : AppColors.text,
              ),
            HxStatTile(
              label: s.pendingSync,
              value: '$pending',
              onTap: onSyncStatus,
            ),
          ];
          final manual = can(ShopPermission.sales)
              ? () => newTransaction(TransactionKind.sale)
              : null;
          return SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: HxPage(
                children: [
                  // Greeting row: initial, greeting + worker, shop name, bell.
                  Row(
                    children: [
                      HxAvatar(shopName, size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workerName.isEmpty
                                  ? s.timeGreeting(now)
                                  : '${s.timeGreeting(now)}, $workerName',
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
                      if (onNotifications != null)
                        IconButton(
                          tooltip: s.notifications,
                          onPressed: onNotifications,
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Badge(
                            isLabelVisible: unread > 0,
                            label: Text('$unread'),
                            child: const Icon(Icons.notifications_outlined),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (syncError != null) ...[
                    HxNotice(
                      tone: syncError == 'ERR-SYNC-002'
                          ? HxTone.warning
                          : HxTone.danger,
                      icon: syncError == 'ERR-SYNC-002'
                          ? Icons.cloud_off_outlined
                          : Icons.sync_problem_outlined,
                      title: syncError == 'ERR-SYNC-002'
                          ? s.offlineBanner(pending)
                          : s.syncProblemBanner,
                      onTap: onSyncStatus,
                    ),
                    const SizedBox(height: 12),
                  ],
                  HxSection(s.quickActions),
                  if (onVoice != null || manual != null) ...[
                    HxPair(
                      onVoice != null
                          ? _BigTile(
                              label: s.voiceEntry,
                              icon: Icons.mic,
                              filled: true,
                              onTap: onVoice!,
                            )
                          : _BigTile(
                              label: s.manualEntry,
                              icon: Icons.edit_note,
                              onTap: manual!,
                            ),
                      onVoice != null && manual != null
                          ? _BigTile(
                              label: s.manualEntry,
                              icon: Icons.edit_note,
                              onTap: manual,
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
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
                  const SizedBox(height: 16),
                  for (var i = 0; i < tiles.length; i += 2) ...[
                    HxPair(
                      tiles[i],
                      i + 1 < tiles.length ? tiles[i + 1] : null,
                    ),
                    const SizedBox(height: 10),
                  ],
                  HxSection(
                    s.recentTransactions,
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
                    for (final t in recent.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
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
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Large quick-entry tile (design: 120 tall, r20; voice is the filled one).
class _BigTile extends StatelessWidget {
  const _BigTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : AppColors.text;
    return Material(
      color: filled ? AppColors.accent : AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 120,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: filled
                      ? Colors.white.withValues(alpha: 0.2)
                      : AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: filled ? Colors.white : AppColors.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
