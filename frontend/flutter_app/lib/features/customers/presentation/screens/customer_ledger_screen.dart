import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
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
      appBar: AppBar(title: Text('${s.ledger}: ${customer.name}')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          CustomerLedgerList(customer: customer, operations: operations),
        ],
      ),
    );
  }
}

/// Khata rows, newest first, with "gave" (due up) and "got" (due down) in separate columns.
/// Reloads when [operations] changes, so a new sale or payment appears without leaving the screen.
class CustomerLedgerList extends StatefulWidget {
  const CustomerLedgerList({
    super.key,
    required this.customer,
    required this.operations,
    this.limit,
  });

  final Customer customer;
  final MerchantOperationsController operations;

  /// Shows only the newest [limit] rows when set.
  final int? limit;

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
        final all = snapshot.data!.reversed;
        final entries = (widget.limit == null ? all : all.take(widget.limit!))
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
        final muted = Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: AppColors.textMuted);
        return FadeSlideIn(
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.l,
                    vertical: AppSpacing.s,
                  ),
                  child: Row(
                    children: [
                      const Spacer(),
                      _AmountCell(child: Text(s.gaveColumn, style: muted)),
                      _AmountCell(child: Text(s.gotColumn, style: muted)),
                    ],
                  ),
                ),
                for (final entry in entries) ...[
                  const Divider(height: 1),
                  _KhataRow(entry: entry),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KhataRow extends StatelessWidget {
  const _KhataRow({required this.entry});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    final gave = entry.deltaPaisa > 0;
    final amount = MoneyText(
      entry.deltaPaisa.abs(),
      color: gave ? AppColors.due : AppColors.success,
      style: AppTypography.money(text.titleSmall),
    );
    return Semantics(
      label:
          '${gave ? s.gaveColumn : s.gotColumn} ${formatMoney(entry.deltaPaisa.abs())}',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.m,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.description,
                    style: text.bodyLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${formatDateTime(entry.occurredAt)} · ${s.syncStatusLabel(entry.syncStatus)}',
                    style: text.bodySmall?.copyWith(color: AppColors.textMuted),
                  ),
                  Text(
                    '${s.due}: ${formatMoney(entry.balancePaisa)}',
                    style: text.bodySmall?.copyWith(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            _AmountCell(child: gave ? amount : null),
            _AmountCell(child: gave ? null : amount),
          ],
        ),
      ),
    );
  }
}

/// Fixed-width, right-aligned money column; large amounts scale down instead of overflowing.
class _AmountCell extends StatelessWidget {
  const _AmountCell({this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: Align(
      alignment: Alignment.centerRight,
      child: child == null
          ? null
          : FittedBox(fit: BoxFit.scaleDown, child: child),
    ),
  );
}
