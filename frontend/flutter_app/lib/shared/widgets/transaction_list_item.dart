import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/hover_card.dart';
import '../../core/widgets/money_text.dart';
import '../models/merchant_records.dart';

/// One transaction row: kind icon, party, readable time, sync state and amount.
/// Cancelled transactions keep their row with a struck-through amount (records are never hidden).
class TransactionListItem extends StatelessWidget {
  const TransactionListItem({super.key, required this.transaction, this.onTap});

  final TransactionRecord transaction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (icon, color, label) = switch (transaction.kind) {
      TransactionKind.sale => (Icons.point_of_sale, AppColors.primary, s.sale),
      TransactionKind.purchase => (
        Icons.shopping_cart_outlined,
        AppColors.info,
        s.purchase,
      ),
      TransactionKind.expense => (
        Icons.payments_outlined,
        AppColors.warning,
        s.expense,
      ),
    };
    return HoverLift(
      scale: 1.015,
      highlightBorder: true,
      enabled: onTap != null,
      child: Card(
        margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          foregroundColor: color,
          child: Icon(icon, size: AppIconSize.s + 2),
        ),
        title: Text('$label · ${transaction.partyName ?? s.walkInSale}'),
        subtitle: Text(
          '${formatDateTime(transaction.occurredAt)} · ${s.syncStatusLabel(transaction.syncStatus)}'
          '${transaction.isCancelled ? ' · ${s.cancel}' : ''}',
        ),
        trailing: MoneyText(
          transaction.totalPaisa,
          style: AppTypography.money(Theme.of(context).textTheme.titleMedium)
              ?.copyWith(
                decoration: transaction.isCancelled
                    ? TextDecoration.lineThrough
                    : null,
              ),
        ),
      ),
    ),
    );
  }
}
