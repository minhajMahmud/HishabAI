import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../direct_payments/data/direct_payment_models.dart';
import '../../../direct_payments/presentation/portal_pay_screen.dart';
import '../../data/models/portal_models.dart';
import '../providers/customer_portal_controller.dart';
import '../widgets/portal_widgets.dart';
import 'customer_ledger_screen.dart';
import 'customer_purchase_detail_screen.dart';
import 'customer_purchases_screen.dart';

/// Customer home: the total owed across every linked shop first, then one card per shop (its own
/// khata), then latest bills from all shops. No shop is "the" shop: the last one to give credit hides none.
class CustomerHomeScreen extends StatelessWidget {
  const CustomerHomeScreen({
    super.key,
    required this.controller,
    required this.customerMobile,
    required this.onOpenPurchases,
    required this.onOpenLedger,
    this.customerName = '',
  });

  final CustomerPortalController controller;
  final String customerMobile;

  /// The name on the signed-in account: the person's own name, not what a shop saved them as.
  final String customerName;
  final VoidCallback onOpenPurchases;
  final VoidCallback onOpenLedger;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final shops = controller.shops;
        final total = shops.fold(0, (sum, x) => sum + x.duePaisa);
        final lastPayment = shops
            .map((x) => x.lastPaymentAt)
            .whereType<DateTime>()
            .fold<DateTime?>(
              null,
              (a, b) => a == null || b.isAfter(a) ? b : a,
            );
        final names = {for (final x in shops) x.shopId: x.shopName};
        void push(Widget page) => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => page),
        );
        return Scaffold(
          appBar: AppBar(title: Text(s.appTitle)),
          body:
              portalState(context, controller, customerMobile) ??
              RefreshIndicator(
                onRefresh: controller.load,
                child: ResponsiveContent(
                  maxWidth: 760,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    children: [
                      FadeSlideIn(
                        child: Text(
                          s.greeting(
                            customerName.isEmpty
                                ? shops.first.customerName
                                : customerName,
                          ),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (!controller.merchant)
                        Text(s.financialOverview, style: Hx.body),
                      const SizedBox(height: AppSpacing.m),
                      FadeSlideIn(
                        index: 1,
                        child: _DueCard(
                          label: controller.merchant
                              ? s.shopOwesYou
                              : s.myTotalDue,
                          duePaisa: total,
                          lastPaymentAt: lastPayment,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      if (!controller.merchant) ...[
                        _Overview(controller: controller),
                        const SizedBox(height: AppSpacing.m),
                      ],
                      for (final r in controller.reminders.where(
                        (r) => !r.read,
                      )) ...[
                        HxNotice(
                          tone: switch (r.kind) {
                            'payment_verified' => HxTone.success,
                            'payment_rejected' => HxTone.warning,
                            _ => HxTone.danger,
                          },
                          icon: Icons.notifications_active_outlined,
                          title: switch (r.kind) {
                            'payment_verified' => s.paymentVerifiedFrom(
                              r.shopName,
                            ),
                            'payment_rejected' => s.paymentRejectedFrom(
                              r.shopName,
                            ),
                            _ => s.reminderFrom(r.shopName),
                          },
                          body: r.kind == 'due_reminder'
                              ? s.reminderBody(
                                  formatMoney(r.amountPaisa),
                                  formatDateTime(r.createdAt),
                                )
                              : '${formatMoney(r.amountPaisa)} · ${formatDateTime(r.createdAt)}',
                          onTap: () => controller.markReminderRead(r),
                        ),
                        const SizedBox(height: AppSpacing.s),
                      ],
                      SectionHeader(s.myShops),
                      for (final (i, shop) in shops.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.s),
                          child: FadeSlideIn(
                            index: 2 + i,
                            child: _ShopCard(
                              shop: shop,
                              merchant: controller.merchant,
                              accountName: customerName,
                              onKhata: () => push(
                                CustomerLedgerScreen(
                                  controller: controller,
                                  customerMobile: customerMobile,
                                  initialShopId: shop.shopId,
                                ),
                              ),
                              onPurchases: () => push(
                                CustomerPurchasesScreen(
                                  controller: controller,
                                  customerMobile: customerMobile,
                                  initialShopId: shop.shopId,
                                ),
                              ),
                              // Nothing owed, or a suspended shop: nothing to pay here.
                              onPay: shop.duePaisa <= 0 || shop.suspended
                                  ? null
                                  : () => push(
                                      PortalPayScreen(
                                        controller: controller,
                                        shop: shop,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      if (controller.paymentRequests.isNotEmpty) ...[
                        SectionHeader(s.myPaymentSubmissions),
                        for (final r in controller.paymentRequests)
                          _PaymentRequestTile(
                            request: r,
                            onWithdraw: r.status == 'pending'
                                ? () async {
                                    await controller.repository
                                        .cancelPaymentRequest(r.id);
                                    await controller.load();
                                  }
                                : null,
                          ),
                      ],
                      SectionHeader(
                        s.recentPurchases,
                        trailing: controller.recentPurchases.isNotEmpty
                            ? TextButton(
                                onPressed: onOpenPurchases,
                                child: Text(s.viewAll),
                              )
                            : null,
                      ),
                      if (controller.recentPurchases.isEmpty)
                        Text(s.noPurchasesYet)
                      else
                        for (final t in controller.recentPurchases)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.s,
                            ),
                            child: PortalPurchaseTile(
                              purchase: t,
                              onTap: () => push(
                                CustomerPurchaseDetailScreen(
                                  purchase: t,
                                  shopName: names[t.shopId] ?? t.shopName,
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
        );
      },
    );
  }
}

/// One shop's own khata: who it is, what was bought, paid and still owed there, and its actions.
class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.shop,
    required this.merchant,
    required this.onKhata,
    required this.onPurchases,
    this.onPay,
    this.accountName = '',
  });

  final LinkedShop shop;
  final bool merchant;
  final String accountName;
  final VoidCallback onKhata;
  final VoidCallback onPurchases;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.textMuted,
    );
    final details = [
      if (shop.shopAddress.trim().isNotEmpty || shop.suspended)
        s.shopLine(shop.shopAddress.trim(), shop.suspended),
      if (shop.shopMobile.trim().isNotEmpty) shop.shopMobile,
      if (shop.shopOwnerName.trim().isNotEmpty)
        '${s.ownerName}: ${shop.shopOwnerName}',
      // The shop's own name for this customer, shown only when it differs from the account name.
      if (accountName.isNotEmpty && shop.customerName != accountName)
        '${s.onShopRecord}: ${shop.customerName}',
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.storefront_outlined, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop.shopName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      for (final line in details) Text(line, style: muted),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(s.due, style: muted),
                    MoneyText(
                      shop.duePaisa,
                      color: shop.duePaisa > 0
                          ? AppColors.due
                          : AppColors.success,
                    ),
                  ],
                ),
              ],
            ),
            if (shop.suspended) ...[
              const SizedBox(height: AppSpacing.s),
              HxNotice(tone: HxTone.warning, title: s.shopSuspendedNotice),
            ],
            const SizedBox(height: AppSpacing.s),
            Text(
              [
                s.shopTotals(
                  formatMoney(shop.totalPurchasePaisa),
                  formatMoney(shop.totalPaidPaisa),
                ),
                if (shop.lastTransactionAt != null)
                  s.lastPurchaseOn(formatDate(shop.lastTransactionAt!)),
              ].join('\n'),
              style: muted,
            ),
            const SizedBox(height: AppSpacing.s),
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                OutlinedButton.icon(
                  onPressed: onKhata,
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text(s.viewKhata),
                ),
                OutlinedButton.icon(
                  onPressed: onPurchases,
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: Text(s.purchases),
                ),
                // A merchant receives money; paying is a customer action.
                if (!merchant)
                  FilledButton.icon(
                    onPressed: onPay,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(s.payNow),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// All linked shops added up: credit bought, paid (recorded payments only), shops, bills.
class _Overview extends StatelessWidget {
  const _Overview({required this.controller});

  final CustomerPortalController controller;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final shops = controller.shops;
    final credit = shops.fold(0, (sum, x) => sum + x.totalCreditPaisa);
    final paid = shops.fold(0, (sum, x) => sum + x.totalPaidPaisa);
    final count = shops.fold(0, (sum, x) => sum + x.transactionCount);
    Widget tile(String label, String value, [Color color = AppColors.text]) =>
        Expanded(child: HxStatTile(label: label, value: value, color: color));
    return Column(
      children: [
        Row(
          children: [
            tile(s.totalCreditPurchases, formatMoney(credit)),
            const SizedBox(width: AppSpacing.s),
            tile(s.totalPaidAllTime, formatMoney(paid), AppColors.success),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        Row(
          children: [
            tile(s.activeShops, '${shops.length}'),
            const SizedBox(width: AppSpacing.s),
            tile(s.transactionsAllTime, '$count'),
          ],
        ),
      ],
    );
  }
}

/// The headline figure: owed across every linked shop, added up.
class _DueCard extends StatelessWidget {
  const _DueCard({
    required this.label,
    required this.duePaisa,
    required this.lastPaymentAt,
  });

  final String label;
  final int duePaisa;
  final DateTime? lastPaymentAt;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            duePaisa <= 0 ? s.nothingDue : label,
            style: text.titleSmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: AppSpacing.s),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedNumberText(
              value: duePaisa,
              format: formatMoney,
              style: AppTypography.money(text.displaySmall)
                  ?.copyWith(color: Colors.white),
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            '${s.lastPayment}: ${lastPaymentAt == null ? s.notYet : formatDate(lastPaymentAt!)}',
            style: text.bodySmall?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}


/// One bKash/Nagad report and where it stands; a pending one can be withdrawn.
class _PaymentRequestTile extends StatelessWidget {
  const _PaymentRequestTile({required this.request, this.onWithdraw});

  final PaymentRequestRecord request;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final r = request;
    final color = switch (r.status) {
      'verified' => AppColors.success,
      'rejected' => AppColors.due,
      'cancelled' => AppColors.textMuted,
      _ => AppColors.warning,
    };
    return Card(
      child: ListTile(
        title: Text('${formatMoney(r.amountPaisa)} · ${s.paymentStatus(r.status)}',
            style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        subtitle: Text([
          s.paymentRequestLine(r.methodLabel, r.externalTxnId, formatDateTime(r.createdAt)),
          if (r.rejectionReason.isNotEmpty) s.rejectedBecause(r.rejectionReason),
        ].join('\n')),
        trailing: onWithdraw == null
            ? null
            : TextButton(onPressed: onWithdraw, child: Text(s.withdraw)),
      ),
    );
  }
}
