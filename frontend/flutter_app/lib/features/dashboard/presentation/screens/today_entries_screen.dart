import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/transaction_details_screen.dart';

/// The entries behind the owner dashboard's "cash received" and "credit sales" figures for today.
/// Same rules as DashboardCalculator, so the total matches the tile that opened it.
class TodayEntriesScreen extends StatelessWidget {
  const TodayEntriesScreen.cashReceived({super.key, required this.operations})
    : _credit = false;
  const TodayEntriesScreen.creditSales({super.key, required this.operations})
    : _credit = true;

  final MerchantOperationsController operations;
  final bool _credit;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final title = _credit ? s.creditSales : s.cashReceived;
    final color = _credit ? AppColors.due : AppColors.success;
    return Scaffold(
      appBar: AppBar(title: Text('${s.todayShort} · $title')),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          final now = DateTime.now();
          bool isToday(DateTime at) => DateUtils.isSameDay(at.toLocal(), now);
          final sales = operations.transactions.where(
            (t) =>
                t.kind == TransactionKind.sale &&
                !t.isCancelled &&
                isToday(t.occurredAt),
          );
          final entries = <(DateTime, String, String, int, TransactionRecord?)>[
            for (final t in sales)
              if (_credit
                  ? t.duePaisa > 0
                  : t.paymentMethod == 'CASH' && t.paidPaisa > 0)
                (
                  t.occurredAt,
                  t.partyName ?? s.walkInSale,
                  s.sale,
                  _credit ? t.duePaisa : t.paidPaisa,
                  t,
                ),
            if (!_credit)
              for (final p in operations.payments)
                if (p.direction == PaymentDirection.customerReceipt &&
                    p.method == 'CASH' &&
                    isToday(p.occurredAt))
                  (
                    p.occurredAt,
                    p.partyName,
                    s.receivePayment,
                    p.amountPaisa,
                    null,
                  ),
          ]..sort((a, b) => b.$1.compareTo(a.$1));
          final incomplete =
              !_credit &&
              sales.any((t) => t.paymentMethod == 'UNKNOWN' && t.paidPaisa > 0);
          return HxPage(
            children: [
              HxStatTile(
                label: title,
                value: incomplete
                    ? '—'
                    : formatMoney(entries.fold(0, (sum, e) => sum + e.$4)),
                color: color,
              ),
              if (incomplete)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(s.cashHistoryIncomplete, style: Hx.subtitle),
                ),
              Hx.gap,
              if (entries.isEmpty)
                SizedBox(
                  height: 240,
                  child: StateView(
                    icon: Icons.receipt_long_outlined,
                    message: s.noTransactions,
                  ),
                )
              else
                HxCard(
                  children: [
                    for (final (at, name, kind, paisa, sale) in entries)
                      HxRow(
                        leading: HxAvatar(name),
                        title: name,
                        subtitle:
                            '$kind · ${TimeOfDay.fromDateTime(at.toLocal()).format(context)}',
                        trailingText: formatMoney(paisa),
                        trailingColor: color,
                        onTap: sale == null
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => TransactionDetailsScreen(
                                    transaction: sale,
                                    operations: operations,
                                    ownerActions: true,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
