import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/transaction_list_screen.dart';
import '../widgets/product_group_card.dart';
import '../widgets/product_row.dart';
import 'add_product_screen.dart';
import 'product_details_screen.dart';
import 'update_prices_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-01 (Figma "Stock") — FR-INV-02..04. Stock is derived from movements;
/// dead stock (অবিক্রীত) uses the 21-day rule.
class InventoryDashboardScreen extends StatefulWidget {
  const InventoryDashboardScreen({
    super.key,
    required this.operations,
    this.ownerActions = false,
  });

  final MerchantOperationsController operations;

  /// Passed on to the sales list opened from here.
  final bool ownerActions;

  @override
  State<InventoryDashboardScreen> createState() =>
      _InventoryDashboardScreenState();
}

enum _Filter { all, low, unsold, off }

class _InventoryDashboardScreenState extends State<InventoryDashboardScreen> {
  String _query = '';
  _Filter _filter = _Filter.all;
  String? _category;

  MerchantOperationsController get operations => widget.operations;

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final canEdit = operations.can(ShopPermission.inventory);
    return Scaffold(
      appBar: HxAppBar(s.stockTitle),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          if (operations.isLoading && operations.products.isEmpty) {
            return const StateView.loading();
          }
          final products = operations.products
              .where((p) => p.isActive)
              .toList();
          // Turned off for sale: kept out of the usual lists, one tap away here.
          final off = operations.products.where((p) => !p.isActive).toList();
          final low = products.where((p) => p.stock <= p.minimumStock).toSet();
          final unsold = products.where((p) {
            final reference = _lastSale(p) ?? p.createdAt;
            return reference != null &&
                DateTime.now().difference(reference).inDays >= 21;
          }).toSet();
          final query = _query.toLowerCase();
          final shown = (_filter == _Filter.off ? off : products).where((p) {
            final inFilter = switch (_filter) {
              _Filter.all || _Filter.off => true,
              _Filter.low => low.contains(p),
              _Filter.unsold => unsold.contains(p),
            };
            return inFilter &&
                (_category == null || p.category == _category) &&
                [
                  p.name,
                  p.category,
                  p.baseName,
                  p.variant,
                  p.brand,
                ].any((text) => text.toLowerCase().contains(query));
          }).toList();
          final categories = <String, int>{};
          for (final p in products) {
            categories[p.category] = (categories[p.category] ?? 0) + 1;
          }
          final now = DateTime.now();
          final todaySales = operations.transactions.where(
            (t) =>
                t.kind == TransactionKind.sale &&
                !t.isCancelled &&
                // Stored in UTC; "today" is the shop's local day.
                DateUtils.isSameDay(t.occurredAt.toLocal(), now),
          );
          return HxPage(
            children: [
              AppSearchField(
                label: s.searchProduct,
                onChanged: (value) => setState(() => _query = value),
              ),
              if (canEdit) ...[
                Hx.gap,
                HxPair(
                  HxButton(
                    kind: HxButtonKind.filled,
                    height: 54,
                    icon: Icons.add,
                    label: s.newProduct,
                    onPressed: () =>
                        _push(AddProductScreen(operations: operations)),
                  ),
                  HxButton(
                    height: 54,
                    icon: Icons.sell_outlined,
                    label: s.updatePrices,
                    onPressed: products.isEmpty
                        ? null
                        : () =>
                              _push(UpdatePricesScreen(operations: operations)),
                  ),
                ),
              ],
              Hx.gap,
              HxChipBar(
                chips: [
                  HxChip(
                    label: '${s.all} ${products.length}',
                    selected: _filter == _Filter.all,
                    onTap: () => setState(() => _filter = _Filter.all),
                  ),
                  HxChip(
                    label: '${s.lowStock} ${low.length}',
                    tone: HxTone.danger,
                    selected: _filter == _Filter.low,
                    onTap: () => setState(() => _filter = _Filter.low),
                  ),
                  HxChip(
                    label: '${s.unsold} ${unsold.length}',
                    tone: HxTone.warning,
                    selected: _filter == _Filter.unsold,
                    onTap: () => setState(() => _filter = _Filter.unsold),
                  ),
                  if (off.isNotEmpty || _filter == _Filter.off)
                    HxChip(
                      label: '${s.productOff} ${off.length}',
                      selected: _filter == _Filter.off,
                      onTap: () => setState(() => _filter = _Filter.off),
                    ),
                  if (categories.length > 1)
                    PopupMenuButton<String>(
                      tooltip: s.category,
                      initialValue: _category ?? '',
                      // '' = all: a null item value never reaches onSelected.
                      onSelected: (value) => setState(
                        () => _category = value.isEmpty ? null : value,
                      ),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: '', child: Text(s.allProducts)),
                        for (final MapEntry(key: name, value: count)
                            in categories.entries)
                          PopupMenuItem(
                            value: name,
                            child: Text('$name (${s.productCount(count)})'),
                          ),
                      ],
                      child: IgnorePointer(
                        child: HxChip(
                          label: '${_category ?? s.category} ▾',
                          color: AppColors.primaryLight,
                          selected: _category != null,
                          onTap: () {},
                        ),
                      ),
                    ),
                ],
              ),
              Hx.gap,
              for (final p in low.take(2)) ...[
                HxNotice(
                  tone: HxTone.danger,
                  icon: Icons.warning_amber_rounded,
                  title: s.lowStockTitle(p.name),
                  body: s.lowStockBody('${formatQuantity(p.stock)} ${p.unit}'),
                  onTap: () => _open(p),
                ),
                Hx.gap,
              ],
              for (final p in unsold.take(1)) ...[
                HxNotice(
                  tone: HxTone.warning,
                  title: s.deadStockTitle(p.name),
                  body: s.deadStockBody,
                  onTap: () => _open(p),
                ),
                Hx.gap,
              ],
              if (shown.isEmpty)
                HxCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        s.noProducts,
                        textAlign: TextAlign.center,
                        style: Hx.body,
                      ),
                    ),
                  ],
                ),
              for (final (i, (name, items)) in groupProducts(
                shown,
              ).indexed) ...[
                ProductGroupCard(
                  name: name,
                  products: items,
                  // Filtered to low or unsold: every group open, so each such product is in view.
                  key: ValueKey('group-$name-$_filter'),
                  initiallyExpanded:
                      i == 0 || query.isNotEmpty || _filter != _Filter.all,
                  onAddVariant: canEdit
                      ? () => _push(
                          AddProductScreen(
                            operations: operations,
                            variantOf: items.first,
                          ),
                        )
                      : null,
                  variantBuilder: (p) => ProductRow(
                    product: p,
                    title: p.variantLabel,
                    dead: unsold.contains(p),
                    onTap: () => _open(p),
                  ),
                ),
                Hx.gap,
              ],
              HxCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                children: [
                  HxRow(
                    leading: const HxTile(
                      Icons.receipt_long_outlined,
                      color: AppColors.info,
                    ),
                    title: s.recentSales,
                    subtitle: s.todaySalesSummary(
                      todaySales.length,
                      formatMoney(
                        todaySales.fold(0, (sum, t) => sum + t.totalPaisa),
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _push(
                      TransactionListScreen(
                        operations: operations,
                        ownerActions: widget.ownerActions,
                        initialKind: TransactionKind.sale,
                        initialToday: true,
                      ),
                    ),
                  ),
                ],
              ),
              Hx.gap,
              _TopSeller(_topSeller(todaySales)),
            ],
          );
        },
      ),
    );
  }

  /// Best seller by money, because quantities of different units cannot be compared.
  (Product, double)? _topSeller(Iterable<TransactionRecord> sales) {
    final sold = <String, (double, int)>{};
    for (final item in sales.expand((t) => t.items)) {
      final (quantity, paisa) = sold[item.productId] ?? (0.0, 0);
      sold[item.productId] = (
        quantity + item.quantity,
        paisa + item.totalPaisa,
      );
    }
    (Product, double)? best;
    var most = 0;
    for (final p in operations.products) {
      final (quantity, paisa) = sold[p.id] ?? (0.0, 0);
      if (paisa > most) {
        most = paisa;
        best = (p, quantity);
      }
    }
    return best;
  }

  void _open(Product product) =>
      _push(ProductDetailsScreen(product: product, operations: operations));

  DateTime? _lastSale(Product product) {
    DateTime? latest;
    for (final t in operations.transactions) {
      if (t.kind != TransactionKind.sale || t.isCancelled) continue;
      if (!t.items.any((item) => item.productId == product.id)) continue;
      if (latest == null || t.occurredAt.isAfter(latest)) latest = t.occurredAt;
    }
    return latest;
  }
}

/// Golden card: today's best seller, or a line saying nothing was sold yet.
class _TopSeller extends StatelessWidget {
  const _TopSeller(this.best);

  final (Product, double)? best;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final title = Row(
      children: [
        Image.asset(
          'assets/images/trophy.webp',
          height: 48,
          excludeFromSemantics: true,
        ),
        const HxRule(height: 40, color: Color(0xFFE5C98F)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.topProductToday,
                style: Hx.section.copyWith(
                  fontSize: 16,
                  color: const Color(0xFF46200A),
                ),
              ),
              if (best == null) Text(s.noSalesToday, style: Hx.body),
            ],
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6DF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF3D68F)),
      ),
      child: switch (best) {
        null => title,
        (final product, final quantity) => Column(
          spacing: 12,
          children: [
            title,
            Row(
              children: [
                ProductThumb(product, size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hx.section.copyWith(fontSize: 19),
                  ),
                ),
                const HxRule(height: 48, color: Color(0xFFE5C98F)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.sale, style: Hx.body),
                    Text(
                      '${formatQuantity(quantity)} ${product.unit}',
                      style: Hx.amount.copyWith(
                        fontSize: 19,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      },
    );
  }
}
