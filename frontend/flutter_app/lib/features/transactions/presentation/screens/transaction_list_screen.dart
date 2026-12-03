import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/search_field.dart';
import '../../../../shared/widgets/transaction_list_item.dart';
import '../../../../core/widgets/responsive.dart';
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
  });

  final MerchantOperationsController operations;

  /// Owner-only actions (cancel / adjust due). Off for merchants: the server rejects them (ERR-SEC-002).
  final bool ownerActions;

  @override
  State<TransactionListScreen> createState() => _TransactionListScreenState();
}

class _TransactionListScreenState extends State<TransactionListScreen> {
  TransactionKind? _kind;
  String _query = '';
  DateTimeRange? _dateRange;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final labels = {
      TransactionKind.sale: s.sale,
      TransactionKind.purchase: s.purchase,
      TransactionKind.expense: s.expense,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(s.transactions),
        actions: [
          PopupMenuButton<TransactionKind?>(
            icon: const Icon(Icons.filter_list),
            onSelected: (kind) => setState(() => _kind = kind),
            itemBuilder: (context) => [
              PopupMenuItem(value: null, child: Text(s.allTransactions)),
              for (final entry in labels.entries)
                PopupMenuItem(value: entry.key, child: Text(entry.value)),
            ],
          ),
        ],
      ),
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
      body: ResponsiveContent(
        maxWidth: 900,
        child: AnimatedBuilder(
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
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    children: [
                      AppSearchField(
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: _chooseDateRange,
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(
                              _dateRange == null
                                  ? s.dateRange
                                  : '${formatDate(_dateRange!.start)} – '
                                        '${formatDate(_dateRange!.end)}',
                            ),
                          ),
                          if (_dateRange != null ||
                              _kind != null ||
                              _query.isNotEmpty)
                            TextButton(
                              onPressed: () => setState(() {
                                _kind = null;
                                _dateRange = null;
                                _query = '';
                              }),
                              child: Text(s.clearFilters),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: transactions.isEmpty
                      ? StateView(
                          icon: Icons.receipt_long_outlined,
                          message: s.noTransactions,
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: transactions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final transaction = transactions[index];
                            return FadeSlideIn(
                              index: index,
                              child: TransactionListItem(
                                transaction: transaction,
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
                            );
                          },
                        ),
                ),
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
