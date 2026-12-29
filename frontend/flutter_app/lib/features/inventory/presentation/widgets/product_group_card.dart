import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../shared/models/merchant_records.dart';
import 'product_row.dart';

/// Products grouped by their base ("চাল" → মিনিকেট, নাজিরশাইল); stand-alone products are groups of one.
List<(String, List<Product>)> groupProducts(Iterable<Product> products) {
  final groups = <String, List<Product>>{};
  for (final p in products) {
    groups.putIfAbsent(p.group, () => []).add(p);
  }
  return [
    for (final entry in groups.entries)
      (
        entry.key,
        entry.value..sort(
          (a, b) => a.variantLabel.toLowerCase().compareTo(
            b.variantLabel.toLowerCase(),
          ),
        ),
      ),
  ]..sort((a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()));
}

/// Collapsible card: base picture, "চাল · ৩ ধরন", total stock, then one row per variant.
class ProductGroupCard extends StatefulWidget {
  const ProductGroupCard({
    super.key,
    required this.name,
    required this.products,
    required this.variantBuilder,
    this.onAddVariant,
    this.showTotal = true,
    this.initiallyExpanded = false,
  });

  final String name;
  final List<Product> products;
  final Widget Function(Product product) variantBuilder;

  /// "+ নতুন ধরন যোগ করুন" at the bottom; hidden when null.
  final VoidCallback? onAddVariant;
  final bool showTotal;
  final bool initiallyExpanded;

  @override
  State<ProductGroupCard> createState() => _ProductGroupCardState();
}

class _ProductGroupCardState extends State<ProductGroupCard> {
  late bool _open = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final products = widget.products;
    final single = products.length == 1 && products.first.baseName.isEmpty;
    // A single stand-alone product needs no header: its row is the whole card.
    if (single && widget.onAddVariant == null) {
      return HxCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        children: [widget.variantBuilder(products.first)],
      );
    }
    final units = {for (final p in products) p.unit};
    final total = products.fold(0.0, (sum, p) => sum + p.stock);
    final photo = products.where((p) => p.image != null).firstOrNull;
    return HxCard(
      padding: const EdgeInsets.all(10),
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                photo == null
                    ? ProductThumb.named(widget.name, size: 64)
                    : ProductThumb(photo, size: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.name} · ${s.variantCount(products.length)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hx.section.copyWith(fontSize: 18),
                      ),
                      // Stock of different units cannot be added up.
                      if (widget.showTotal && units.length == 1)
                        Text(
                          s.totalStockOf(
                            '${formatQuantity(total)} ${units.first}',
                          ),
                          style: Hx.body.copyWith(fontSize: 14),
                        ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: AppColors.primary,
                    semanticLabel: widget.name,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[
          for (final p in products)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.outline),
                borderRadius: BorderRadius.circular(14),
              ),
              child: widget.variantBuilder(p),
            ),
          if (widget.onAddVariant != null) ...[
            const SizedBox(height: 8),
            HxButton(
              height: 46,
              icon: Icons.add,
              label: s.addVariantToGroup,
              onPressed: widget.onAddVariant,
            ),
          ],
        ],
      ],
    );
  }
}
