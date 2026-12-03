import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_product_screen.dart';
import 'stock_adjustment_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-04 — FR-INV-02, FR-INV-05..06.
class ProductDetailsScreen extends StatelessWidget {
  const ProductDetailsScreen({
    super.key,
    required this.product,
    required this.operations,
  });

  final Product product;
  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: operations,
      builder: (context, _) {
        final matches = operations.products.where(
          (item) => item.id == product.id,
        );
        final current = matches.isEmpty ? product : matches.first;
        return Scaffold(
          appBar: AppBar(title: Text(s.productDetails)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        current.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    ListTile(
                      title: Text(s.currentStock),
                      trailing: Text('${current.stock} ${current.unit}'),
                    ),
                    ListTile(
                      title: Text(s.purchasePrice),
                      trailing: MoneyText(current.purchasePricePaisa),
                    ),
                    ListTile(
                      title: Text(s.sellingPrice),
                      trailing: MoneyText(current.sellingPricePaisa),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: !operations.can(ShopPermission.inventory)
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => StockAdjustmentScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                      ),
                child: Text(s.adjustStock),
              ),
              OutlinedButton(
                onPressed: !operations.can(ShopPermission.inventory)
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => AddProductScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                      ),
                child: Text(s.saveChanges),
              ),
              Text(
                s.adjustStock,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              FutureBuilder<List<InventoryMovement>>(
                future: operations.inventoryMovements(current.id),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.error_outline,
                      message: snapshot.error.toString(),
                    );
                  }
                  if (!snapshot.hasData) return const StateView.loading();
                  if (snapshot.data!.isEmpty) {
                    return StateView(
                      icon: Icons.inventory_2_outlined,
                      message: s.noTransactions,
                    );
                  }
                  return Column(
                    children: snapshot.data!
                        .map(
                          (movement) => ListTile(
                            title: Text(movement.reason),
                            subtitle: Text(
                              '${formatDateTime(movement.occurredAt)}${movement.note.isEmpty ? '' : ' · ${movement.note}'}',
                            ),
                            trailing: Text(
                              '${movement.quantityChange > 0 ? '+' : ''}${movement.quantityChange}',
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              Text(
                s.priceHistory,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              FutureBuilder<List<ProductPriceChange>>(
                future: operations.priceHistory(current.id),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.error_outline,
                      message: snapshot.error.toString(),
                    );
                  }
                  if (!snapshot.hasData) return const StateView.loading();
                  return Column(
                    children: snapshot.data!
                        .map(
                          (change) => ListTile(
                            title: Text('${change.effectiveAt.toLocal()}'),
                            subtitle: Text(
                              '${s.purchasePrice} · ${s.sellingPrice}',
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                MoneyText(
                                  change.purchasePricePaisa,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                MoneyText(
                                  change.sellingPricePaisa,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
