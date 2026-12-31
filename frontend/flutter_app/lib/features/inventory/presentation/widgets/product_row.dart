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

/// A stock amount in the stock unit, with its size in packs: "১৭৫ কেজি (= ৮.৭৫ বস্তা)".
String stockText(AppStrings s, Product p, double quantity) {
  final q = (quantity * 1000).roundToDouble() / 1000;
  final base = '${formatQuantity(q)} ${p.unit}';
  if (displayText(s, p, q) case final shown?) return '$base (= $shown)';
  if (!p.hasPack || q <= 0) return base;
  final packs = (q / p.packQuantity * 100).roundToDouble() / 100;
  return '$base (= ${formatQuantity(packs)} ${p.packUnit})';
}

/// [quantity] in one of the owner's units, the rest in the stock unit: "11 ডজন + 8 পিস", "35 হালি".
/// The same stock seen another way, never a second balance. Null when not even one fits.
String? inUnitText(Product p, double quantity, String label, double factor) {
  if (factor <= 0 || quantity <= 0) return null;
  final whole = (quantity / factor + 1e-9).floorToDouble();
  if (whole <= 0) return null;
  final rest = ((quantity - whole * factor) * 1000).roundToDouble() / 1000;
  return rest <= 0
      ? '${formatQuantity(whole)} $label'
      : '${formatQuantity(whole)} $label + ${formatQuantity(rest)} ${p.unit}';
}

/// Stock in the unit the owner chose to see it in (ডজন), or null.
String? displayText(AppStrings s, Product p, double quantity) {
  final unit = p.unitConfig.unit(p.unitConfig.displayUnit);
  return unit == null
      ? null
      : inUnitText(p, quantity, unit.label(s.isBn), unit.factor);
}

/// Every active owner unit: ["35 হালি", "11 ডজন + 8 পিস", "4 ট্রে + 20 পিস"].
List<String> stockEquivalents(AppStrings s, Product p, double quantity) => [
  for (final u in p.unitConfig.units)
    if (u.active)
      ?inUnitText(p, quantity, u.label(s.isBn), u.factor),
];

/// Stock split into closed packs of each size and loose: "৪ বস্তা ২৫ + ২ বস্তা ১০ বন্ধ + ১৩ কেজি খোলা";
/// null without closed packs.
String? sealedText(AppStrings s, Product p) {
  final parts = [
    for (final (n, label) in sealedParts(s, p)) '${formatQuantity(n)} $label',
  ];
  if (parts.isEmpty) return null;
  final loose = (p.looseStock * 1000).roundToDouble() / 1000;
  return s
      .sealedLoose(parts.join(' + '), '', formatQuantity(loose), p.unit)
      .replaceAll('  ', ' ');
}

/// (count, label) per closed pack size on hand, the product's pack first.
List<(double, String)> sealedParts(AppStrings s, Product p) => [
  if (p.hasPack && p.sealedPacks > 0) (p.sealedPacks, p.packUnit),
  for (final e in p.sealedUnits.entries)
    if (e.value > 0) (e.value, p.unitConfig.unit(e.key)?.label(s.isBn) ?? e.key),
];

/// Stock row: picture, name, buy · sell, green profit per unit, stock on the right.
class ProductRow extends StatelessWidget {
  const ProductRow({
    super.key,
    required this.product,
    this.onTap,
    this.title,
    this.dead = false,
  });

  final Product product;
  final VoidCallback? onTap;

  /// Not sold for weeks: tagged amber, beside the red low-stock tag.
  final bool dead;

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
                  if (low || dead)
                    Wrap(
                      spacing: 6,
                      children: [
                        if (low)
                          _StockTag(
                            product.stock <= 0 ? s.stockOut : s.lowStock,
                            AppColors.due,
                          ),
                        if (dead) _StockTag(s.deadStock, AppColors.warning),
                      ],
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
                  if (displayText(s, product, product.stock) case final shown?)
                    Text(
                      '= $shown',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hx.body.copyWith(
                        fontSize: 13,
                        color: AppColors.primary,
                      ),
                    ),
                  if (sealedText(s, product) case final split?)
                    Text(
                      split,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hx.body.copyWith(
                        fontSize: 13,
                        color: AppColors.primary,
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

/// Coloured stock state on a row: red low/out of stock, amber dead stock.
class _StockTag extends StatelessWidget {
  const _StockTag(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 2),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
    ),
  );
}
