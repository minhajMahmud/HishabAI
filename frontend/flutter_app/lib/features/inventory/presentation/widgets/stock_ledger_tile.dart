import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../data/datasources/stock_data_source.dart';
import 'product_row.dart';

/// One ledger row: what moved, why, by whom, and the stock before and after.
class StockLedgerTile extends StatelessWidget {
  const StockLedgerTile(this.row, {super.key});

  final StockLedgerRow row;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (before, after) = (row.before, row.after);
    // Sales and purchases carry their kind as the reason; only a person's own words add anything.
    final reason = row.reason == row.kind ? '' : row.reason;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.productName, style: Hx.title),
                Text(
                  '${s.movementKind(row.kind)} · ${s.stockState(row.state.name)}',
                  style: Hx.body,
                ),
                if (reason.isNotEmpty || row.note.isNotEmpty)
                  Text(
                    [reason, row.note].where((t) => t.isNotEmpty).join(' · '),
                    style: Hx.subtitle,
                  ),
                if (row.transactionId case final id?)
                  Text(
                    s.transactionNo(id.length > 8 ? id.substring(0, 8) : id),
                    style: Hx.subtitle,
                  ),
                Text(
                  '${formatDateTime(row.occurredAt)} · ${row.performedBy}',
                  style: Hx.subtitle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${row.change > 0 ? '+' : ''}${formatQuantity(row.change)} ${row.unit}',
                style: Hx.amount.copyWith(
                  color: row.change < 0 ? AppColors.due : AppColors.success,
                ),
              ),
              if (before != null && after != null)
                Text(
                  '${formatQuantity(before)} → ${formatQuantity(after)}',
                  style: Hx.subtitle,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
