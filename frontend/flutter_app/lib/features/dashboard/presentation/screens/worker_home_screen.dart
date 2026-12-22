import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../core/widgets/shell_header.dart';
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
    required this.onRetrySync,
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

  /// Sync runs by itself; this only retries after a failure.
  final VoidCallback onRetrySync;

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
    // (label, icon, tint) per granted entry; invoice scan sits in the header.
    final actions = [
      if (can(ShopPermission.sales))
        (
          s.addSale,
          Icons.point_of_sale,
          AppColors.scan,
          () => newTransaction(TransactionKind.sale),
        ),
      if (can(ShopPermission.payments))
        (
          s.receivePayment,
          Icons.account_balance_wallet_outlined,
          AppColors.success,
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
          AppColors.warning,
          () => open(AddCustomerScreen(operations: operations)),
        ),
      if (can(ShopPermission.purchases)) ...[
        (
          s.addPurchase,
          Icons.shopping_bag_outlined,
          AppColors.primary,
          () => newTransaction(TransactionKind.purchase),
        ),
        (
          s.addExpense,
          Icons.payments_outlined,
          AppColors.due,
          () => newTransaction(TransactionKind.expense),
        ),
      ],
      if (can(ShopPermission.inventory))
        (
          s.addProduct,
          Icons.add_box_outlined,
          AppColors.success,
          () => open(AddProductScreen(operations: operations)),
        ),
      if (onVoice != null)
        (s.voiceEntry, Icons.mic_none, AppColors.primary, onVoice!),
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
          ];
          return SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: HxPage(
                children: [
                  // Greeting row: shop initial, greeting + worker, invoice scan, bell.
                  Row(
                    children: [
                      HxAvatar(shopName, size: 48),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workerName.isEmpty
                                  ? s.timeGreeting(now)
                                  : '${s.timeGreeting(now)},',
                              style: Hx.body,
                            ),
                            Text(
                              workerName.isEmpty ? shopName : workerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _title.copyWith(fontSize: 19),
                            ),
                          ],
                        ),
                      ),
                      if (onScanInvoice != null)
                        // Capped so a narrow phone still has room for the name.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: FittedBox(
                            child: ScanPill(onTap: onScanInvoice!),
                          ),
                        ),
                      if (onNotifications != null)
                        NotificationBell(
                          operations: operations,
                          onTap: onNotifications!,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  HxHero(
                    art: 'hero_shop',
                    child: SizedBox(
                      height: 96,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          // Keeps the name clear of the picture on the right.
                          padding: const EdgeInsets.only(right: 140),
                          child: Text(
                            shopName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: hxHeroValue.copyWith(fontSize: 30),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (syncError != null)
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
                      onTap: onRetrySync,
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
                    child: Text(s.quickActions, style: _title),
                  ),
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
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisExtent: 92,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                          ),
                      children: [
                        for (final (label, icon, color, onTap) in actions)
                          _ActionTile(label, icon, color, onTap),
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
                  Padding(
                    padding: const EdgeInsets.only(left: 4, top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(s.recentTransactions, style: _title),
                        ),
                        TextButton(
                          onPressed: onTransactions,
                          child: Text(s.viewAll),
                        ),
                      ],
                    ),
                  ),
                  if (recent.isEmpty)
                    StateView(
                      icon: Icons.receipt_long_outlined,
                      message: s.noTransactions,
                    )
                  else
                    HxCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      children: [
                        for (final t in recent.take(5))
                          _RecentRow(
                            t,
                            onTap: () => open(
                              TransactionDetailsScreen(
                                transaction: t,
                                operations: operations,
                              ),
                            ),
                          ),
                      ],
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

/// Card and section titles on the worker home.
final _title = Hx.section.copyWith(fontSize: 18, fontWeight: FontWeight.w700);

/// Tinted quick-action card: large icon, then the label.
class _ActionTile extends StatelessWidget {
  const _ActionTile(this.label, this.icon, this.color, this.onTap);

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: Color.alphaBlend(color.withValues(alpha: 0.12), Colors.white),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(icon, size: 40, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _title.copyWith(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Recent entry: kind icon, party, "kind · items · time", due or paid, amount.
class _RecentRow extends StatelessWidget {
  const _RecentRow(this.t, {required this.onTap});

  final TransactionRecord t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (kind, icon, color) = switch (t.kind) {
      TransactionKind.sale => (
        s.sale,
        t.partyId == null ? Icons.shopping_cart_outlined : Icons.people_outline,
        AppColors.primary,
      ),
      TransactionKind.purchase => (
        s.purchase,
        Icons.shopping_bag_outlined,
        AppColors.primary,
      ),
      TransactionKind.expense => (
        s.expense,
        Icons.shopping_cart_outlined,
        AppColors.success,
      ),
      TransactionKind.saleReturn => (
        s.saleReturn,
        Icons.assignment_return_outlined,
        AppColors.due,
      ),
      TransactionKind.purchaseReturn => (
        s.purchaseReturn,
        Icons.assignment_return_outlined,
        AppColors.primary,
      ),
    };
    final local = t.occurredAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HxTile(icon, color: color, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.partyName ?? s.generalTransaction,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _title.copyWith(fontSize: 17),
                  ),
                  Text(
                    [
                      kind,
                      if (t.items.isNotEmpty) s.itemsCount(t.items.length),
                      time,
                      if (t.isCancelled) s.cancelled,
                    ].join(' · '),
                    style: Hx.body,
                  ),
                  Text(
                    t.duePaisa > 0
                        ? s.dueAmount(formatMoney(t.duePaisa))
                        : s.fullyPaid,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: t.duePaisa > 0 ? AppColors.due : AppColors.success,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              formatMoney(t.totalPaisa),
              style: Hx.amount.copyWith(
                fontSize: 18,
                color: AppColors.text,
                decoration: t.isCancelled ? TextDecoration.lineThrough : null,
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}
