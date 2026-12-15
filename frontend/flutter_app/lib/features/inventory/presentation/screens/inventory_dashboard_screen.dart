import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/live_stock.dart';
import '../widgets/product_row.dart';
import '../widgets/stock_ledger_tile.dart';
import 'add_product_screen.dart';
import 'low_stock_screen.dart';
import 'product_details_screen.dart';
import 'stock_count_screen.dart';
import 'stock_history_screen.dart';
import 'stock_list_screen.dart';
import 'update_prices_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-01 (Figma "Stock") — FR-INV-02..04. Stock is derived from movements;
/// dead stock (অবিক্রীত) uses the 21-day rule.
class InventoryDashboardScreen extends StatefulWidget {
  const InventoryDashboardScreen({
    super.key,
    required this.operations,
    this.onScanInvoice,
    this.stock,
  });

  final MerchantOperationsController operations;
  final VoidCallback? onScanInvoice;

  /// Null hides stock counts and history (no backend, or no permission to manage stock).
  final StockAccess? stock;

  @override
  State<InventoryDashboardScreen> createState() =>
      _InventoryDashboardScreenState();
}

enum _Filter { all, low, unsold }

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
      appBar: AppBar(title: Text(s.stockTitle)),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          if (operations.isLoading && operations.products.isEmpty) {
            return const StateView.loading();
          }
          final products = operations.products
              .where((p) => p.isActive)
              .toList();
          final low = products.where((p) => p.stock <= p.minimumStock).toSet();
          final empty = products.where((p) => p.stock <= 0).length;
          // Rounded per product, as the server does.
          final valuePaisa = products.fold(
            0,
            (sum, p) => sum + (p.stock * p.purchasePricePaisa).round(),
          );
          final unsold = products.where((p) {
            final reference = _lastSale(p) ?? p.createdAt;
            return reference != null &&
                DateTime.now().difference(reference).inDays >= 21;
          }).toSet();
          final query = _query.toLowerCase();
          final shown = products.where((p) {
            final inFilter = switch (_filter) {
              _Filter.all => true,
              _Filter.low => low.contains(p),
              _Filter.unsold => unsold.contains(p),
            };
            return inFilter &&
                (_category == null || p.category == _category) &&
                (p.name.toLowerCase().contains(query) ||
                    p.category.toLowerCase().contains(query));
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
                t.occurredAt.year == now.year &&
                t.occurredAt.month == now.month &&
                t.occurredAt.day == now.day,
          );
          return HxPage(
            children: [
              HxPair(
                HxStatTile(
                  label: s.products,
                  value: '${products.length}',
                  onTap: _openList,
                ),
                HxStatTile(label: s.stockValue, value: formatMoney(valuePaisa)),
              ),
              Hx.gap,
              HxPair(
                HxStatTile(
                  label: s.lowStock,
                  value: '${low.length - empty}',
                  color: low.length > empty ? AppColors.due : AppColors.text,
                  onTap: _openLowStock,
                ),
                HxStatTile(
                  label: s.outOfStock,
                  value: '$empty',
                  color: empty > 0 ? AppColors.due : AppColors.text,
                  onTap: _openLowStock,
                ),
              ),
              Hx.gap,
              AppSearchField(
                label: s.searchProduct,
                onChanged: (value) => setState(() => _query = value),
              ),
              if (canEdit) ...[
                Hx.gap,
                HxPair(
                  HxButton(
                    kind: HxButtonKind.filled,
                    height: 52,
                    icon: Icons.add,
                    label: s.newProduct,
                    onPressed: () =>
                        _push(AddProductScreen(operations: operations)),
                  ),
                  widget.onScanInvoice == null
                      ? null
                      : HxButton(
                          kind: HxButtonKind.white,
                          height: 52,
                          icon: Icons.photo_camera_outlined,
                          label: s.scanInvoice,
                          onPressed: widget.onScanInvoice,
                        ),
                ),
                Hx.gap,
                HxButton(
                  height: 52,
                  icon: Icons.sell_outlined,
                  label: s.updatePrices,
                  onPressed: products.isEmpty
                      ? null
                      : () => _push(UpdatePricesScreen(operations: operations)),
                ),
                if (widget.stock case final stock?) ...[
                  Hx.gap,
                  HxPair(
                    HxButton(
                      kind: HxButtonKind.white,
                      height: 52,
                      icon: Icons.list_alt,
                      label: s.stockList,
                      onPressed: _openList,
                    ),
                    HxButton(
                      kind: HxButtonKind.white,
                      height: 52,
                      icon: Icons.add_shopping_cart,
                      label: s.lowStockPage,
                      onPressed: _openLowStock,
                    ),
                  ),
                  Hx.gap,
                  HxPair(
                    HxButton(
                      kind: HxButtonKind.white,
                      height: 52,
                      icon: Icons.fact_check_outlined,
                      label: s.stockCount,
                      onPressed: () =>
                          _push(StockCountListScreen(stock: stock)),
                    ),
                    HxButton(
                      kind: HxButtonKind.white,
                      height: 52,
                      icon: Icons.history,
                      label: s.stockHistory,
                      onPressed: () => _push(StockHistoryScreen(stock: stock)),
                    ),
                  ),
                ],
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
              HxCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _category ?? s.yourItems,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        if (_category != null)
                          TextButton(
                            onPressed: () => setState(() => _category = null),
                            child: Text(s.clearFilters),
                          ),
                      ],
                    ),
                  ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        s.noProducts,
                        textAlign: TextAlign.center,
                        style: Hx.body,
                      ),
                    ),
                  for (final p in shown)
                    ProductRow(product: p, onTap: () => _open(p)),
                ],
              ),
              if (categories.length > 1) ...[
                HxSection(s.byCategory),
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisExtent: 109,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  children: [
                    _CategoryTile(
                      emoji: '📦',
                      name: s.allProducts,
                      count: s.productCount(products.length),
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final MapEntry(key: name, value: count)
                        in categories.entries)
                      _CategoryTile(
                        emoji: productEmoji(name),
                        name: name,
                        count: s.productCount(count),
                        selected: _category == name,
                        onTap: () => setState(() => _category = name),
                      ),
                  ],
                ),
              ],
              if (widget.stock case final stock?) ...[
                HxSection(s.recentMovements),
                LiveStock<(StockSummary, List<StockLedgerRow>)>(
                  operations: operations,
                  stock: stock,
                  load: (source) async => (
                    await source.summary(),
                    await source.ledger(
                      const StockLedgerQuery(),
                      limit: 5,
                      offset: 0,
                    ),
                  ),
                  builder: (context, data) {
                    final (summary, rows) = data;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HxPair(
                          HxStatTile(
                            label: s.stockState(StockState.damaged.name),
                            value: s.productCount(summary.damaged),
                            onTap: () => _openHeld(stock),
                          ),
                          HxStatTile(
                            label: s.stockState(StockState.quarantined.name),
                            value: s.productCount(summary.quarantined),
                            onTap: () => _openHeld(stock),
                          ),
                        ),
                        Hx.gap,
                        HxCard(
                          children: [
                            if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  s.noStockMovements,
                                  textAlign: TextAlign.center,
                                  style: Hx.body,
                                ),
                              ),
                            for (final row in rows) StockLedgerTile(row),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
              Hx.gap,
              HxCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                children: [
                  HxRow(
                    leading: const HxAvatar('', size: 46, emoji: '🧾'),
                    title: s.recentSales,
                    subtitle: s.todaySalesSummary(
                      todaySales.length,
                      formatMoney(
                        todaySales.fold(0, (sum, t) => sum + t.totalPaisa),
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

  void _openLowStock() =>
      _push(LowStockScreen(operations: operations, stock: widget.stock));

  /// Null without a server: the tile is then not a button.
  VoidCallback? get _openList => switch (widget.stock) {
    final stock? => () => _push(
      StockListScreen(operations: operations, stock: stock),
    ),
    null => null,
  };

  void _openHeld(StockAccess stock) => _push(
    StockListScreen(operations: operations, stock: stock, heldOnly: true),
  );

  void _open(Product product) => _push(
    ProductDetailsScreen(
      product: product,
      operations: operations,
      stock: widget.stock,
    ),
  );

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

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.emoji,
    required this.name,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final String name;
  final String count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? AppColors.primaryLight : AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
          child: Column(
            children: [
              HxAvatar(name, size: 46, emoji: emoji),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.primary : AppColors.text,
                ),
              ),
              Text(count, style: Hx.subtitle),
            ],
          ),
        ),
      ),
    ),
  );
}
