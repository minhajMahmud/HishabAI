import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hishab_ui.dart';
import '../../core/widgets/money_text.dart';
import '../models/merchant_records.dart';

/// Figma history card: party + amount, "kind · item · time", due or paid state, "বিস্তারিত দেখুন ›".
/// Cancelled transactions keep their card with a struck-through amount (records are never hidden).
class TransactionListItem extends StatelessWidget {
  const TransactionListItem({
    super.key,
    required this.transaction,
    this.onTap,
    this.productName,
  });

  final TransactionRecord transaction;
  final VoidCallback? onTap;

  /// Resolves an item's product name; without it the item count is shown.
  final String Function(String productId)? productName;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final t = transaction;
    final kind = switch (t.kind) {
      TransactionKind.sale => s.sale,
      TransactionKind.purchase => s.purchase,
      TransactionKind.expense => s.expense,
      TransactionKind.saleReturn => s.saleReturn,
      TransactionKind.purchaseReturn => s.purchaseReturn,
    };
    final items = t.items.length == 1 && productName != null
        ? productName!(t.items.single.productId)
        : t.items.isEmpty
        ? null
        : s.itemsCount(t.items.length);
    final local = t.occurredAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.partyName ?? s.generalTransaction,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hx.section,
                    ),
                  ),
                  Text(
                    formatMoney(t.totalPaisa),
                    style: Hx.amount.copyWith(
                      fontSize: 16,
                      color: AppColors.text,
                      decoration: t.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  kind,
                  ?items,
                  time,
                  if (t.isCancelled) s.cancelled,
                ].join(' · '),
                style: Hx.subtitle,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.duePaisa > 0
                          ? s.dueAmount(formatMoney(t.duePaisa))
                          : '${s.paymentMethodLabel(t.paymentMethod)} · ${s.fullyPaid}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: t.duePaisa > 0
                            ? AppColors.due
                            : AppColors.success,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    Text(
                      '${s.viewDetails} ›',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
