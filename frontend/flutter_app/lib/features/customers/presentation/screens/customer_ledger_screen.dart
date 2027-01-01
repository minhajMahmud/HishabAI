import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-CUST-04 — FR-CUST-04, FR-PAY-02, FR-PAY-05. Balance is recomputed from ledger deltas.
class CustomerLedgerScreen extends StatelessWidget {
  const CustomerLedgerScreen({
    super.key,
    required this.customer,
    required this.operations,
  });

  final Customer customer;
  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: HxAppBar('${s.ledger}: ${customer.name}'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          CustomerLedgerList(customer: customer, operations: operations),
        ],
      ),
    );
  }
}

/// Khata rows, newest first: + red when credit was given (due up), − green when paid (due down).
/// Reloads when [operations] changes, so a new sale or payment appears without leaving the screen.
class CustomerLedgerList extends StatefulWidget {
  const CustomerLedgerList({
    super.key,
    required this.customer,
    required this.operations,
    this.limit,
    this.onViewAll,
  });

  final Customer customer;
  final MerchantOperationsController operations;

  /// Shows only the newest [limit] rows when set.
  final int? limit;

  /// Heads the card with "লেনদেনের ইতিহাস" and a link to the full list.
  final VoidCallback? onViewAll;

  @override
  State<CustomerLedgerList> createState() => _CustomerLedgerListState();
}

class _CustomerLedgerListState extends State<CustomerLedgerList> {
  late Future<List<LedgerEntry>> _entries = _fetch();

  Future<List<LedgerEntry>> _fetch() => widget.operations.ledger(
    partyType: 'customer',
    partyId: widget.customer.id,
  );

  void _reload() => setState(() {
    _entries = _fetch();
  });

  @override
  void initState() {
    super.initState();
    widget.operations.addListener(_reload);
  }

  @override
  void dispose() {
    widget.operations.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return FutureBuilder<List<LedgerEntry>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return StateView(
            icon: Icons.error_outline,
            message: snapshot.error.toString(),
            actionLabel: s.retry,
            onAction: _reload,
          );
        }
        // Keeps showing the previous rows while a reload is in flight.
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: StateView.loading(),
          );
        }
        final now = DateTime.now();
        // Fully paid sales never touch the khata, yet belong in the history.
        final cash = widget.operations.transactions.where(
          (t) =>
              t.partyId == widget.customer.id &&
              t.kind == TransactionKind.sale &&
              !t.isCancelled &&
              t.duePaisa == 0,
        );
        final all = [
          for (final e in snapshot.data!)
            (e.occurredAt, _LedgerRow(e, s.relativeDay(e.occurredAt, now))),
          for (final t in cash)
            (t.occurredAt, _CashSaleRow(t, s.relativeDay(t.occurredAt, now))),
        ]..sort((a, b) => b.$1.compareTo(a.$1));
        final entries = (widget.limit == null ? all : all.take(widget.limit!))
            .map((row) => row.$2)
            .toList();
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: StateView(
              icon: Icons.menu_book_outlined,
              message: s.noTransactions,
            ),
          );
        }
        return FadeSlideIn(
          child: HxCard(
            children: [
              if (widget.onViewAll case final viewAll?)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.transactionHistory,
                        style: Hx.section.copyWith(fontSize: 18),
                      ),
                    ),
                    TextButton(onPressed: viewAll, child: Text(s.viewAll)),
                  ],
                ),
              ...entries,
            ],
          ),
        );
      },
    );
  }
}

/// A sale paid in full: shown in the history, changes no due.
class _CashSaleRow extends StatelessWidget {
  const _CashSaleRow(this.sale, this.day);

  final TransactionRecord sale;
  final String day;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          HxTile(Icons.check_circle_outline, color: AppColors.success, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.cashSale, style: Hx.section),
                Text(
                  '$day ${formatDateTime(sale.occurredAt).split(' ').last} · ${s.fullyPaid}',
                  style: Hx.subtitle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMoney(sale.totalPaisa),
            style: Hx.amount.copyWith(
              fontSize: 17,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Khata row: icon of the entry's kind, when it happened, due after it, sync state, signed amount.
class _LedgerRow extends StatelessWidget {
  const _LedgerRow(this.entry, this.day);

  final LedgerEntry entry;
  final String day;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gave = entry.deltaPaisa > 0;
    final (icon, tint) = switch (entry.description) {
      'customerReceipt' ||
      'supplierPayment' => (Icons.download_outlined, AppColors.success),
      'Opening due' ||
      'Balance brought forward' => (Icons.layers_outlined, AppColors.warning),
      final text when text.startsWith('Adjustment') => (
        Icons.swap_horiz,
        AppColors.due,
      ),
      final text when text.startsWith('Transaction cancellation') => (
        Icons.undo,
        AppColors.textMuted,
      ),
      _ => (Icons.shopping_cart_outlined, AppColors.primary),
    };
    final amount = formatMoney(entry.deltaPaisa.abs());
    return Semantics(
      label: '${gave ? s.gaveColumn : s.gotColumn} $amount',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            HxTile(icon, color: tint, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.ledgerDescription(entry.description),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hx.section,
                  ),
                  Text(
                    '$day ${formatDateTime(entry.occurredAt).split(' ').last} · ${s.dueAmount(formatMoney(entry.balancePaisa))}',
                    style: Hx.subtitle,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // + = gave on credit (due grows), − = payment received.
            Text(
              '${gave ? '+' : '−'}$amount',
              style: Hx.amount.copyWith(
                fontSize: 17,
                color: gave ? AppColors.due : AppColors.success,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
