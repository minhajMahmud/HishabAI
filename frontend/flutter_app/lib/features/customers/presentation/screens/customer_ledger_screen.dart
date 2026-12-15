import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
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

/// Khata rows, newest first: + red when credit was given (due up), − green when paid (due down).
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
        final now = DateTime.now();
        return FadeSlideIn(
          child: HxCard(
            children: [
              for (final entry in entries)
                Semantics(
                  label:
                      '${entry.deltaPaisa > 0 ? s.gaveColumn : s.gotColumn} ${formatMoney(entry.deltaPaisa.abs())}',
                  child: HxRow(
                    title: s.ledgerDescription(entry.description),
                    subtitle:
                        '${s.relativeDay(entry.occurredAt, now)}, ${formatDateTime(entry.occurredAt).split(' ').last} · ${s.due}: ${formatMoney(entry.balancePaisa)} · ${s.syncStatusLabel(entry.syncStatus)}',
                    // + = gave on credit (due grows), − = payment received.
                    trailingText:
                        '${entry.deltaPaisa > 0 ? '+' : '−'}${formatMoney(entry.deltaPaisa.abs())}',
                    trailingColor: entry.deltaPaisa > 0
                        ? AppColors.due
                        : AppColors.success,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
