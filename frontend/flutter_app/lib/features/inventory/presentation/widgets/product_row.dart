import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';

/// Drawings from the app's own assets; every other product falls back to [_emoji], then to a box.
const _art = [
  (['চাল', 'rice'], 'product_rice'),
  (['তেল', 'oil', 'সয়াবিন', 'soybean', 'সরিষা', 'mustard'], 'product_oil'),
  (['চিনি', 'sugar'], 'product_sugar'),
  (['ডাল', 'lentil', 'dal'], 'product_lentil'),
];

const _emoji = [
  (['আটা', 'ময়দা', 'flour', 'atta'], '🌾'),
  (['লবণ', 'salt'], '🧂'),
  (['সাবান', 'soap'], '🧼'),
  (['ডিম', 'egg'], '🥚'),
  (['দুধ', 'milk'], '🥛'),
  (['ওষুধ', 'medicine', 'tablet'], '💊'),
];

/// Picture of a product (its own photo when it has one) or of a category.
class ProductThumb extends StatelessWidget {
  ProductThumb(Product product, {super.key, this.size = 56})
    : name = '${product.name} ${product.category}',
      photo = product.image;
  const ProductThumb.named(this.name, {super.key, this.size = 56})
    : photo = null;

  final String name;
  final Uint8List? photo;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = name.toLowerCase();
    String? match(List<(List<String>, String)> table) {
      for (final (words, value) in table) {
        if (words.any(text.contains)) return value;
      }
      return null;
    }

    final art = match(_art);
    final emoji = art == null ? match(_emoji) : null;
    if (photo == null && emoji != null) {
      return ExcludeSemantics(
        child: HxAvatar('', size: size, emoji: emoji),
      );
    }
    final drawing = Padding(
      padding: EdgeInsets.all(size * 0.08),
      child: Image.asset('assets/images/${art ?? 'product_box'}.webp'),
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(size * 0.22),
        ),
        child: photo == null
            ? drawing
            : Image.memory(
                photo!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => drawing,
              ),
      ),
    );
  }
}

String formatQuantity(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

/// Stock row: picture, name, buy · sell, green profit per unit, stock on the right.
class ProductRow extends StatelessWidget {
  const ProductRow({super.key, required this.product, this.onTap, this.title});

  final Product product;
  final VoidCallback? onTap;

  /// Shown instead of the full name, e.g. only the variant inside its group card.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final low = product.stock <= product.minimumStock;
    final profit = product.sellingPricePaisa - product.purchasePricePaisa;
    final stockColor = low ? AppColors.due : AppColors.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ProductThumb(product, size: 62),
            const HxRule(height: 48),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title ?? product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    s.buySell(
                      formatMoney(product.purchasePricePaisa),
                      formatMoney(product.sellingPricePaisa),
                    ),
                    style: Hx.body.copyWith(fontSize: 14),
                  ),
                  Text(
                    s.profitPer(formatMoney(profit), product.unit),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: profit > 0 ? AppColors.success : AppColors.due,
                    ),
                  ),
                ],
              ),
            ),
            const HxRule(height: 48),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44),
              child: Column(
                children: [
                  Text(
                    formatQuantity(product.stock),
                    style: Hx.amount.copyWith(fontSize: 22, color: stockColor),
                  ),
                  Text(
                    product.unit,
                    style: Hx.body.copyWith(
                      fontSize: 14,
                      color: low ? AppColors.due : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
