import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';
import '../widgets/stock_status_badge.dart';
import 'product_details_screen.dart';

/// How much to buy: fills stock up to twice the minimum, and never suggests zero.
double suggestedReorder(Product product) {
  final quantity = product.minimumStock * 2 - product.stock;
  return quantity <= 0 ? 1 : (quantity * 1000).round() / 1000;
}

/// Products at or below their minimum stock, emptiest first, with a ready-filled purchase for each. Reads this
/// device's synced records, so it also works offline.
class LowStockScreen extends StatefulWidget {
  const LowStockScreen({super.key, required this.operations, this.stock});

  final MerchantOperationsController operations;
  final StockAccess? stock;

  @override
  State<LowStockScreen> createState() => _LowStockScreenState();
}

class _LowStockScreenState extends State<LowStockScreen> {
  MerchantOperationsController get _operations => widget.operations;

  @override
  void initState() {
    super.initState();
    // Brings in stock changed on other phones; offline, the list below still works.
    widget.stock?.sync();
  }

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  /// The supplier of the newest purchase of each product.
  Map<String, TransactionRecord> _lastPurchases() {
    final result = <String, TransactionRecord>{};
    for (final t in _operations.transactions) {
      if (t.kind != TransactionKind.purchase ||
          t.isCancelled ||
          t.partyId == null) {
        continue;
      }
      for (final item in t.items) {
        final known = result[item.productId];
        if (known == null || t.occurredAt.isAfter(known.occurredAt)) {
          result[item.productId] = t;
        }
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.lowStockPage)),
      body: AnimatedBuilder(
        animation: _operations,
        builder: (context, _) {
          if (_operations.isLoading && _operations.products.isEmpty) {
            return const StateView.loading();
          }
          final low =
              _operations.products
                  .where((p) => p.isActive && p.stock <= p.minimumStock)
                  .toList()
                ..sort((a, b) {
                  int rank(Product p) => p.stock <= 0 ? 0 : 1;
                  final byRank = rank(a).compareTo(rank(b));
                  return byRank != 0 ? byRank : a.name.compareTo(b.name);
                });
          if (low.isEmpty) {
            return StateView(
              icon: Icons.inventory_2_outlined,
              message: s.lowStockEmpty,
            );
          }
          final purchases = _lastPurchases();
          final activeSuppliers = {
            for (final supplier in _operations.suppliers)
              if (supplier.isActive) supplier.id,
          };
          final canBuy = _operations.can(ShopPermission.purchases);
          return HxPage(
            spacing: 12,
            children: [
              Text(s.reorderRule, style: Hx.body),
              for (final p in low)
                _card(s, p, purchases[p.id], activeSuppliers, canBuy),
            ],
          );
        },
      ),
    );
  }

  Widget _card(
    AppStrings s,
    Product p,
    TransactionRecord? purchase,
    Set<String> activeSuppliers,
    bool canBuy,
  ) {
    final suggestion = suggestedReorder(p);
    final supplier = purchase?.partyName;
    return HxCard(
      divided: false,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      children: [
        HxRow(
          leading: HxAvatar(p.name, emoji: productEmoji(p.name, p.category)),
          title: p.name,
          subtitle:
              '${s.currentStock}: ${formatQuantity(p.stock)} ${p.unit} · ${s.reorderLevel}: ${formatQuantity(p.minimumStock)}',
          trailing: StockStatusBadge(p.stock <= 0 ? 'out_of_stock' : 'low'),
          onTap: () => _push(
            ProductDetailsScreen(
              product: p,
              operations: _operations,
              stock: widget.stock,
            ),
          ),
        ),
        Text(
          s.reorderSuggestion('${formatQuantity(suggestion)} ${p.unit}'),
          style: Hx.title.copyWith(color: AppColors.primary),
        ),
        if (supplier != null)
          Text(s.lastSupplier(supplier), style: Hx.subtitle),
        if (canBuy) ...[
          const SizedBox(height: 10),
          HxButton(
            icon: Icons.add_shopping_cart,
            label: s.reorder,
            onPressed: () => _push(
              ManualTransactionScreen(
                operations: _operations,
                initialKind: TransactionKind.purchase,
                // A supplier that was switched off cannot be chosen in the form.
                initialSupplierId: activeSuppliers.contains(purchase?.partyId)
                    ? purchase!.partyId
                    : null,
                initialProductId: p.id,
                initialQuantity: suggestion,
                initialUnitPricePaisa: p.purchasePricePaisa,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
