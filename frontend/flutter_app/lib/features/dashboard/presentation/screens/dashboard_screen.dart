import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../finance/domain/usecases/dashboard_calculator.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';
import '../../../inventory/presentation/screens/stock_adjustment_screen.dart';
import '../../../inventory/presentation/widgets/product_row.dart';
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

    this.onWorkers,
    this.onReports,

    this.onScanInvoice,
    this.onTransactions,
    this.onSuppliers,
    this.pendingPayments = 0,
    this.onPaymentRequests,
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

  final VoidCallback? onScanInvoice;
  final VoidCallback? onTransactions;
  final VoidCallback? onSuppliers;

  /// Customer bKash/Nagad payments waiting for the shop to check; 0 hides the notice.
  final int pendingPayments;
  final VoidCallback? onPaymentRequests;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    void open(Widget screen) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    void newTransaction() => open(
      ManualTransactionScreen(
        operations: operations,
        initialKind: TransactionKind.sale,
      ),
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
        // The emptiest product first; the others are behind the card.
        final lowStock =
            operations.products
                .where((p) => p.isActive && p.stock <= p.minimumStock)
                .toList()
              ..sort((a, b) => a.stock.compareTo(b.stock));
        final low = lowStock.firstOrNull;
        String money(int? paisa) => paisa == null ? '—' : formatMoney(paisa);

        final hero = _BalanceHero(
          balance: money(
            summary.cashBalanceKnown ? summary.cashBalancePaisa : null,
          ),
          sales: formatMoney(summary.todaySalesPaisa),
          expenses: formatMoney(summary.todayExpensesPaisa),
          onTap: onReports,
        );
        final figures = [
          _Figure(
            Icons.account_balance_wallet_outlined,
            AppColors.success,
            s.cashReceived,
            money(
              summary.cashReceivedKnown ? summary.cashReceivedTodayPaisa : null,
            ),
            () => open(TodayEntriesScreen.cashReceived(operations: operations)),
          ),
          _Figure(
            Icons.shopping_cart_outlined,
            AppColors.scan,
            s.creditSales,
            formatMoney(summary.creditSalesTodayPaisa),
            () => open(TodayEntriesScreen.creditSales(operations: operations)),
          ),
          _Figure(
            Icons.people_outline,
            AppColors.due,
            s.customerDues,
            formatMoney(summary.customerDuesPaisa),
            onCustomers,
          ),
          _Figure(
            Icons.local_shipping_outlined,
            AppColors.warning,
            s.supplierPayments,
            formatMoney(summary.supplierOutstandingPaisa),
            onSuppliers,
          ),
        ];
        final incomplete =
            !summary.cashBalanceKnown || !summary.cashReceivedKnown
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(s.cashHistoryIncomplete, style: Hx.subtitle),
              )
            : null;

        final actions = [
          (
            s.manualEntry,
            Icons.edit_outlined,
            AppColors.primary,
            newTransaction,
          ),

          if (onReports != null)
            (s.reports, Icons.bar_chart, AppColors.success, onReports!),
          if (onTransactions != null)
            (
              s.viewTransactions,
              Icons.history,
              AppColors.warning,
              onTransactions!,
            ),
        ];
        final steps = [
          if (operations.products.isEmpty)
            (Icons.inventory_2_outlined, s.addProduct, onInventory),
          if (operations.customers.isEmpty)
            (Icons.person_add_alt, s.addCustomer, onCustomers),
          if (operations.transactions.isEmpty)
            (Icons.point_of_sale, s.recordFirstSale, newTransaction),
        ];
        final setup = steps.isEmpty
            ? null
            : _Setup(
                total: onWorkers == null ? 3 : 4,
                steps: [
                  ...steps,
                  if (onWorkers != null)
                    (Icons.badge_outlined, s.addWorker, onWorkers!),
                ],
              );
        final alert = low == null
            ? null
            : _StockAlert(
                product: low,
                lowCount: lowStock.length,

                onTap: onInventory,
                onAddStock: () => open(
                  StockAdjustmentScreen(
                    product: low,
                    operations: operations,
                    restock: true,
                  ),
                ),
              );
        final nothingYet = operations.transactions.isEmpty
            ? Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  s.noTransactionsYet,
                  textAlign: TextAlign.center,
                  style: Hx.body.copyWith(fontSize: 14),
                ),
              )
            : null;
        final header = _Header(
          shopName: shopName,
          operations: operations,
          onScan: onScanInvoice,
          onNotifications: onNotifications,
        );

        return Scaffold(
          // AI advice sits bottom-right, always in reach, instead of a card at the end of the page.
          floatingActionButton: _AiButton(
            label: s.latestInsight,
            hint: s.aiTipBody,
            onTap: onInsights,
          ),
          body: SafeArea(
            bottom: false,
            child: HxPage(
              children: [
                header,
                Hx.gap,
                if (alert != null) ...[alert, Hx.gap],
                if (pendingPayments > 0) ...[
                  HxNotice(
                    tone: HxTone.success,
                    icon: Icons.verified_outlined,
                    title: s.pendingPaymentRequests(pendingPayments),
                    onTap: onPaymentRequests,
                  ),
                  Hx.gap,
                ],
                FadeSlideIn(child: hero),
                Hx.gap,
                // More cash paid out than recorded in: usually the opening cash was never entered.
                if (summary.cashBalanceKnown &&
                    summary.cashBalancePaisa < 0) ...[
                  HxNotice(
                    tone: HxTone.warning,
                    icon: Icons.priority_high,
                    title: s.negativeCash,
                    body: s.negativeCashBody,
                  ),
                  Hx.gap,
                ],
                HxCard(
                  divided: false,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  children: [
                    _pair(figures[0], figures[1]),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Divider(height: 1),
                    ),
                    _pair(figures[2], figures[3]),
                  ],
                ),
                ?incomplete,
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                  child: Text(s.quickActions, style: _title),
                ),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      for (final (label, icon, color, onTap) in actions)
                        Expanded(child: _Action(label, icon, color, onTap)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (setup != null) ...[setup, Hx.gap],
                ?nothingYet,
                // Room so the AI button never covers the last card.
                const SizedBox(height: 72),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Premium "এআই পরামর্শ" button: brand gradient pill with a sparkle mark.
class _AiButton extends StatelessWidget {
  const _AiButton({
    required this.label,
    required this.hint,
    required this.onTap,
  });

  final String label;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: hint,
    child: Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      size: 20,
                      color: Color(0xFFFFD66B),
                    ),
                  ),
                  ExcludeSemantics(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Card and section titles on the dashboard.
final _title = Hx.section.copyWith(fontSize: 18, fontWeight: FontWeight.w700);

Widget _pair(Widget left, Widget right) => Row(
  children: [
    Expanded(child: left),
    Container(width: 1, height: 56, color: AppColors.outline),
    Expanded(child: right),
  ],
);

/// Shop mark, greeting, invoice scan and the bell.
class _Header extends StatelessWidget {
  const _Header({
    required this.shopName,
    required this.operations,
    required this.onScan,
    required this.onNotifications,
  });

  final String shopName;
  final MerchantOperationsController operations;
  final VoidCallback? onScan;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.storefront_outlined,
            size: 28,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.timeGreeting(DateTime.now()), style: Hx.body),
              Text(
                shopName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        if (onScan != null) ...[
          // Capped so a narrow phone still has room for the shop name.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: FittedBox(child: ScanPill(onTap: onScan!)),
          ),
          const SizedBox(width: 6),
        ],
        HxSurface(
          child: NotificationBell(
            operations: operations,
            onTap: onNotifications,
          ),
        ),
      ],
    );
  }
}

/// Cash in hand with today's sales and expenses; the eye hides the amounts from people nearby.
class _BalanceHero extends StatefulWidget {
  const _BalanceHero({
    required this.balance,
    required this.sales,
    required this.expenses,
    required this.onTap,
  });

  final String balance;
  final String sales;
  final String expenses;
  final VoidCallback? onTap;

  @override
  State<_BalanceHero> createState() => _BalanceHeroState();
}

class _BalanceHeroState extends State<_BalanceHero> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    String shown(String amount) => _hidden ? '৳ ••••' : amount;
    Widget fact(IconData icon, Color color, String label, String amount) =>
        Expanded(
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    color.withValues(alpha: 0.13),
                    Colors.white,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      text: '$label ',
                      children: [
                        TextSpan(
                          text: amount,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    style: hxHeroLabel.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        );
    return HxHero(
      onTap: widget.onTap,
      art: 'hero_shop',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(child: Text(s.cashBalance, style: hxHeroLabel)),
              IconButton(
                tooltip: _hidden ? s.showBalance : s.hideBalance,
                color: Colors.white,
                iconSize: 22,
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(shown(widget.balance), style: hxHeroValue),
          ),
          const Divider(height: 24, color: Color(0x66FFFFFF)),
          Row(
            children: [
              fact(
                Icons.north_east,
                AppColors.success,
                s.todaySales,
                shown(widget.sales),
              ),
              const HxRule(height: 24, color: Color(0x66FFFFFF)),
              fact(
                Icons.south_east,
                AppColors.due,
                s.expense,
                shown(widget.expenses),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.icon, this.color, this.label, this.value, this.onTap);

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Row(
        children: [
          HxTile(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Hx.body.copyWith(color: AppColors.text),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: Hx.amount.copyWith(fontSize: 21)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action(this.label, this.icon, this.color, this.onTap);

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: switch (color) {
        AppColors.success => const Color(0xFFDDF8EF),
        AppColors.warning => const Color(0xFFFDEEDB),
        _ => const Color(0xFFEAE0FD),
      },
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            children: [
              Icon(icon, size: 36, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.25,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Getting-started progress; the arrow shows the steps left.
class _Setup extends StatefulWidget {
  const _Setup({required this.total, required this.steps});

  final int total;
  final List<(IconData, String, VoidCallback)> steps;

  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final left = widget.steps.length;
    return HxCard(
      divided: false,
      padding: const EdgeInsets.all(12),
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 40,
                child: CircularProgressIndicator(
                  // A sliver even at the start, so the ring reads as progress.
                  value: ((widget.total - left) / widget.total).clamp(0.08, 1),
                  strokeWidth: 5,
                  backgroundColor: const Color(0xFFE4E2EC),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.gettingStarted, style: _title),
                    Text(s.stepsLeft(left), style: Hx.body),
                  ],
                ),
              ),
              Icon(
                _expanded ? Icons.expand_less : Icons.expand_more,
                color: AppColors.primary,
              ),
            ],
          ),
        ),
        if (_expanded)
          for (final (icon, label, onTap) in widget.steps)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: HxSurface(
                color: AppColors.primaryLight,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      spacing: 14,
                      children: [
                        Icon(icon, color: AppColors.primary),
                        Expanded(child: Text(label, style: Hx.section)),
                        const Icon(
                          Icons.arrow_forward,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

/// The product running out, with a shortcut to buy it.
class _StockAlert extends StatelessWidget {
  const _StockAlert({
    required this.product,
    required this.lowCount,

    required this.onTap,
    required this.onAddStock,
  });

  final Product product;
  final int lowCount;

  final VoidCallback onTap;
  final VoidCallback onAddStock;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final quantity = '${formatQuantity(product.stock)} ${product.unit}';
    final title = product.stock <= 0
        ? s.outOfStockTitle(product.name)
        : s.lowStockTitle(product.name);
    return Material(
      color: Hx.dueTint,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 30,
                color: AppColors.due,
              ),
              HxRule(color: AppColors.due.withValues(alpha: 0.3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _title.copyWith(color: const Color(0xFF8C0F2C)),
                    ),
                    Text(
                      lowCount > 1
                          ? '${s.stockLeft(quantity)} · ${s.lowStock} $lowCount'
                          : s.stockLeft(quantity),
                      style: Hx.body,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFA3122F),
                  side: const BorderSide(color: Color(0xFFA3122F)),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 42),
                ),
                onPressed: onAddStock,
                child: Text(s.addStock),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
