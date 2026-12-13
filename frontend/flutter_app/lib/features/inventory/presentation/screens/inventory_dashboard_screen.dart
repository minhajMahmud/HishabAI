import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hover_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'product_list_screen.dart';
import 'product_details_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-01 — FR-INV-02..04. Stock is derived from movements; dead stock uses the 21-day rule.
class InventoryDashboardScreen extends StatelessWidget {
  const InventoryDashboardScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.inventory),
        actions: [
          IconButton(
            tooltip: s.allProducts,
            icon: const Icon(Icons.list_alt),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ProductListScreen(operations: operations),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: !operations.can(ShopPermission.inventory)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ProductListScreen(
                    operations: operations,
                    openAddOnEmpty: true,
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: Text(s.addProduct),
            ),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          if (operations.isLoading && operations.products.isEmpty) {
            return const StateView.loading();
          }
          final products = operations.products
              .where((product) => product.isActive)
              .toList();
          final lowStock = products
              .where((product) => product.stock <= product.minimumStock)
              .toList();
          final deadStock = products.where((product) {
            final lastSale = _lastSale(product);
            final reference = lastSale ?? product.createdAt;
            return reference != null &&
                DateTime.now().difference(reference).inDays >= 21;
          }).toList();
          return ResponsiveContent(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _countCard(
                      context,
                      s.allProducts,
                      products.length,
                      Icons.inventory_2_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _countCard(
                      context,
                      s.lowStock,
                      lowStock.length,
                      Icons.warning_amber_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _countCard(
                      context,
                      s.deadStock,
                      deadStock.length,
                      Icons.hourglass_empty,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _section(context, s.lowStock, lowStock),
              const SizedBox(height: 16),
              _section(context, s.deadStock, deadStock),
            ],
            ),
          );
        },
      ),
    );
  }

  DateTime? _lastSale(Product product) {
    final dates =
        operations.transactions
            .where(
              (transaction) =>
                  transaction.kind == TransactionKind.sale &&
                  !transaction.isCancelled,
            )
            .where(
              (transaction) =>
                  transaction.items.any((item) => item.productId == product.id),
            )
            .map((transaction) => transaction.occurredAt)
            .toList()
          ..sort((a, b) => b.compareTo(a));
    return dates.isEmpty ? null : dates.first;
  }

  Widget _countCard(
    BuildContext context,
    String title,
    int count,
    IconData icon,
  ) => HoverLift(
    scale: 1.03,
    highlightBorder: true,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              child: Icon(icon, color: AppColors.primary, size: 20),
            ),
            const SizedBox(height: 6),
            Text(
              '$count',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(title, textAlign: TextAlign.center, maxLines: 2),
          ],
        ),
      ),
    ),
  );

  Widget _section(
    BuildContext context,
    String title,
    List<Product> products,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      if (products.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(AppStrings.of(context).noProducts),
        )
      else
        for (final product in products)
          HoverLift(
            scale: 1.015,
            highlightBorder: true,
            child: Card(
              child: ListTile(
                title: Text(product.name),
                subtitle: Text(
                  '${product.stock} ${product.unit} · minimum ${product.minimumStock}',
                ),
                trailing: MoneyText(product.sellingPricePaisa),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProductDetailsScreen(
                      product: product,
                      operations: operations,
                    ),
                  ),
                ),
              ),
            ),
          ),
    ],
  );
}
