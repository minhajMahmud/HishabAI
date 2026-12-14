import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';

// shortcut: products carry no picture, so a keyword picks the Figma emoji thumbnail;
// switch to the product image once the API stores one.
const _emoji = [
  (['চাল', 'rice'], '🍚'),
  (['সয়াবিন', 'soybean'], '🛢️'),
  (['সরিষা', 'mustard'], '🫙'),
  (['তেল', 'oil'], '🛢️'),
  (['চিনি', 'sugar'], '🍬'),
  (['ডাল', 'lentil', 'dal'], '🥣'),
  (['আটা', 'ময়দা', 'flour', 'atta'], '🌾'),
  (['লবণ', 'salt'], '🧂'),
  (['সাবান', 'soap'], '🧼'),
  (['ডিম', 'egg'], '🥚'),
  (['দুধ', 'milk'], '🥛'),
  (['ওষুধ', 'medicine', 'tablet'], '💊'),
];

/// Emoji thumbnail for a product name or category; 📦 when nothing matches.
String productEmoji(String name, [String category = '']) {
  final text = '$name $category'.toLowerCase();
  for (final (words, emoji) in _emoji) {
    if (words.any(text.contains)) return emoji;
  }
  return '📦';
}

String formatQuantity(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

/// Figma stock row: emoji thumb, name, buy • sell, green profit per unit, stock on the right.
class ProductRow extends StatelessWidget {
  const ProductRow({super.key, required this.product, this.onTap, this.action});

  final Product product;
  final VoidCallback? onTap;

  /// Replaces the stock figure (e.g. the "দাম বদলান" button).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final low = product.stock <= product.minimumStock;
    final profit = product.sellingPricePaisa - product.purchasePricePaisa;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            HxAvatar(
              product.name,
              size: 46,
              emoji: productEmoji(product.name, product.category),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    s.buySell(
                      formatMoney(product.purchasePricePaisa),
                      formatMoney(product.sellingPricePaisa),
                    ),
                    style: Hx.body,
                  ),
                  if (action == null)
                    Text(
                      s.profitPer(formatMoney(profit), product.unit),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: profit > 0 ? AppColors.success : AppColors.due,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            action ??
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatQuantity(product.stock),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: low ? AppColors.due : AppColors.text,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                    Text(
                      product.unit,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: low ? AppColors.due : AppColors.textMuted,
                      ),
                    ),
                    if (low)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Hx.dueTint,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          s.low,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.due,
                          ),
                        ),
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
