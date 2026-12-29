import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/search_field.dart';
import '../../../../shared/widgets/transaction_list_item.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';
import 'manual_transaction_screen.dart';
import 'transaction_details_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-TRANS-01 — FR-TRANS-04, FR-SUP-02.
class TransactionListScreen extends StatefulWidget {
  const TransactionListScreen({
    super.key,
    required this.operations,
    this.ownerActions = false,
    this.initialKind,
    this.initialToday = false,
  });

  final MerchantOperationsController operations;

  /// Owner-only actions (cancel / adjust due). Off for merchants: the server rejects them (ERR-SEC-002).
  final bool ownerActions;

  /// Filters set when opened from a "today" figure; the user can clear them.
  final TransactionKind? initialKind;
  final bool initialToday;

  @override
  State<TransactionListScreen> createState() => _TransactionListScreenState();
}

class _TransactionListScreenState extends State<TransactionListScreen> {
  late TransactionKind? _kind = widget.initialKind;
  String _query = '';
  late DateTimeRange? _dateRange = widget.initialToday
      ? DateTimeRange(
          start: DateUtils.dateOnly(DateTime.now()),
          end: DateUtils.dateOnly(DateTime.now()),
        )
      : null;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final labels = {
      TransactionKind.sale: s.sale,
      TransactionKind.purchase: s.purchase,
      TransactionKind.expense: s.expense,
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.transactionHistoryTitle)),
      floatingActionButton:
          !(widget.operations.can(ShopPermission.sales) ||
              widget.operations.can(ShopPermission.purchases))
          ? null
          : FloatingActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ManualTransactionScreen(operations: widget.operations),
                ),
              ),
              child: const Icon(Icons.add),
            ),
      body: Builder(
        builder: (context) => AnimatedBuilder(
          animation: widget.operations,
          builder: (context, _) {
            final transactions = widget.operations.transactions.where((
              transaction,
            ) {
              if (_kind != null && transaction.kind != _kind) return false;
              if (_dateRange != null) {
                final start = DateTime(
                  _dateRange!.start.year,
                  _dateRange!.start.month,
                  _dateRange!.start.day,
                );
                final endExclusive = DateTime(
                  _dateRange!.end.year,
                  _dateRange!.end.month,
                  _dateRange!.end.day + 1,
                );
                if (transaction.occurredAt.isBefore(start) ||
                    !transaction.occurredAt.isBefore(endExclusive)) {
                  return false;
                }
              }
              if (_query.isEmpty) return true;
              final query = _query.toLowerCase();
              final productNames = transaction.items
                  .map((item) {
                    final matches = widget.operations.products.where(
                      (product) => product.id == item.productId,
                    );
                    return matches.isEmpty ? '' : matches.first.name;
                  })
                  .join(' ');
              return (transaction.partyName ?? '').toLowerCase().contains(
                    query,
                  ) ||
                  transaction.note.toLowerCase().contains(query) ||
                  productNames.toLowerCase().contains(query);
            }).toList();
            if (widget.operations.isLoading &&
                widget.operations.transactions.isEmpty) {
              return const StateView.loading();
            }
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            bool isPreset(int days) =>
                _dateRange != null &&
                _dateRange!.end == today &&
                _dateRange!.start == today.subtract(Duration(days: days));
            final sales = transactions
                .where((t) => t.kind == TransactionKind.sale && !t.isCancelled)
                .fold<int>(0, (sum, t) => sum + t.totalPaisa);
            String productName(String id) =>
                widget.operations.products
                    .where((p) => p.id == id)
                    .firstOrNull
                    ?.name ??
                '';
            final children = <Widget>[];
            DateTime? day;
            for (final (index, transaction) in transactions.indexed) {
              final local = transaction.occurredAt.toLocal();
              final d = DateTime(local.year, local.month, local.day);
              if (d != day) {
                day = d;
                children.add(
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
                    child: Text(
                      '${s.relativeDay(d, now)} · ${formatDate(d)}',
                      style: Hx.subtitle.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                );
              } else {
                children.add(const SizedBox(height: 10));
              }
              children.add(
                FadeSlideIn(
                  index: index,
                  child: TransactionListItem(
                    transaction: transaction,
                    productName: productName,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => TransactionDetailsScreen(
                          transaction: transaction,
                          operations: widget.operations,
                          ownerActions: widget.ownerActions,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
            return HxPage(
              children: [
                HxChipBar(
                  chips: [
                    HxChip(
                      label: s.todayShort,
                      selected: isPreset(0),
                      onTap: () => setState(
                        () => _dateRange = DateTimeRange(
                          start: today,
                          end: today,
                        ),
                      ),
                    ),
                    HxChip(
                      label: s.last7Days,
                      selected: isPreset(6),
                      onTap: () => setState(
                        () => _dateRange = DateTimeRange(
                          start: today.subtract(const Duration(days: 6)),
                          end: today,
                        ),
                      ),
                    ),
                    HxChip(
                      label: _dateRange == null || isPreset(0) || isPreset(6)
                          ? s.dateRange
                          : '${formatDate(_dateRange!.start)} – ${formatDate(_dateRange!.end)}',
                      selected:
                          _dateRange != null && !isPreset(0) && !isPreset(6),
                      onTap: _chooseDateRange,
                    ),
                  ],
                ),
                Hx.gap,
                AppSearchField(
                  onChanged: (value) => setState(() => _query = value),
                ),
                Hx.gap,
                HxChipBar(
                  chips: [
                    HxChip(
                      label: s.allTransactions,
                      selected: _kind == null,
                      onTap: () => setState(() => _kind = null),
                    ),
                    for (final entry in labels.entries)
                      HxChip(
                        label: entry.value,
                        selected: _kind == entry.key,
                        onTap: () => setState(() => _kind = entry.key),
                      ),
                  ],
                ),
                if (_dateRange != null || _kind != null || _query.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _kind = null;
                        _dateRange = null;
                        _query = '';
                      }),
                      child: Text(s.clearFilters),
                    ),
                  ),
                Hx.gap,
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SummaryFigure(
                          label: s.totalTransacted,
                          value: s.countItems(transactions.length),
                        ),
                      ),
                      Expanded(
                        child: _SummaryFigure(
                          label: s.totalSales,
                          value: formatMoney(sales),
                        ),
                      ),
                    ],
                  ),
                ),
                if (transactions.isEmpty)
                  SizedBox(
                    height: 240,
                    child: StateView(
                      icon: Icons.receipt_long_outlined,
                      message: s.noTransactions,
                    ),
                  )
                else ...[
                  ...children,
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      s.allShown,
                      textAlign: TextAlign.center,
                      style: Hx.subtitle,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _chooseDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dateRange,
    );
    if (range != null) setState(() => _dateRange = range);
  }
}

class _SummaryFigure extends StatelessWidget {
  const _SummaryFigure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Hx.subtitle),
      Text(
        value,
        style: Hx.amount.copyWith(fontSize: 17, color: AppColors.primary),
      ),
    ],
  );
}
