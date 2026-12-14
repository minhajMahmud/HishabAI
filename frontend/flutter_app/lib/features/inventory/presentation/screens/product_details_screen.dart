import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../widgets/product_row.dart';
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
        final canEdit = operations.can(ShopPermission.inventory);
        void open(Widget screen) => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => screen),
        );
        final low = current.stock <= current.minimumStock;
        return Scaffold(
          appBar: AppBar(title: Text(s.productDetails)),
          body: HxPage(
            spacing: 12,
            children: [
              HxCard(
                divided: false,
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      HxAvatar(
                        current.name,
                        size: 56,
                        emoji: productEmoji(current.name, current.category),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(current.name, style: Hx.title),
                            Text(
                              '${s.currentStock}: ${formatQuantity(current.stock.toDouble())} ${current.unit}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: low
                                    ? AppColors.due
                                    : AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              HxCard(
                children: [
                  HxKeyValue(
                    s.purchasePrice,
                    formatMoney(current.purchasePricePaisa),
                  ),
                  HxKeyValue(
                    s.sellingPrice,
                    formatMoney(current.sellingPricePaisa),
                  ),
                  HxKeyValue(
                    '${s.profitLoss} / ${current.unit}',
                    formatMoney(
                      current.sellingPricePaisa - current.purchasePricePaisa,
                    ),
                    valueColor:
                        current.sellingPricePaisa >= current.purchasePricePaisa
                        ? AppColors.success
                        : AppColors.due,
                  ),
                ],
              ),
              HxPair(
                HxButton(
                  kind: HxButtonKind.filled,
                  icon: Icons.inventory_outlined,
                  label: s.adjustStock,
                  onPressed: !canEdit
                      ? null
                      : () => open(
                          StockAdjustmentScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                ),
                HxButton(
                  icon: Icons.edit_outlined,
                  label: s.saveChanges,
                  onPressed: !canEdit
                      ? null
                      : () => open(
                          AddProductScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                ),
              ),
              HxSection(s.adjustStock),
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
                  return HxCard(
                    children: [
                      for (final movement in snapshot.data!)
                        HxRow(
                          title: movement.reason,
                          subtitle:
                              '${formatDateTime(movement.occurredAt)}${movement.note.isEmpty ? '' : ' · ${movement.note}'}',
                          trailingText:
                              '${movement.quantityChange > 0 ? '+' : ''}${movement.quantityChange}',
                          trailingColor: movement.quantityChange < 0
                              ? AppColors.due
                              : AppColors.success,
                        ),
                    ],
                  );
                },
              ),
              HxSection(s.priceHistory),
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
                  return HxCard(
                    children: [
                      for (final change in snapshot.data!)
                        HxRow(
                          title: formatDateTime(change.effectiveAt),
                          subtitle: '${s.purchasePrice} · ${s.sellingPrice}',
                          trailingText:
                              '${formatMoney(change.purchasePricePaisa)} · ${formatMoney(change.sellingPricePaisa)}',
                        ),
                    ],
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
