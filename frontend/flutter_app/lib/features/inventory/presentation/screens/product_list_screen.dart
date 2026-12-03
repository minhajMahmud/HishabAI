import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_product_screen.dart';
import 'product_details_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-02 — FR-INV-01, FR-SYNC-01.
class ProductListScreen extends StatefulWidget {
  const ProductListScreen({
    super.key,
    required this.operations,
    this.openAddOnEmpty = false,
  });

  final MerchantOperationsController operations;
  final bool openAddOnEmpty;

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.openAddOnEmpty && widget.operations.products.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _addProduct());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.allProducts)),
      floatingActionButton: !widget.operations.can(ShopPermission.inventory)
          ? null
          : FloatingActionButton(
              onPressed: _addProduct,
              child: const Icon(Icons.add),
            ),
      body: AnimatedBuilder(
        animation: widget.operations,
        builder: (context, _) {
          final products = widget.operations.products.where((product) {
            return product.isActive &&
                (product.name.toLowerCase().contains(_query.toLowerCase()) ||
                    product.category.toLowerCase().contains(
                      _query.toLowerCase(),
                    ));
          }).toList();
          if (widget.operations.isLoading && products.isEmpty) {
            return const StateView.loading();
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  decoration: InputDecoration(
                    labelText: s.search,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: products.isEmpty
                    ? StateView(
                        icon: Icons.inventory_2_outlined,
                        message: s.noProducts,
                        actionLabel: s.addProduct,
                        onAction: _addProduct,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                        itemCount: products.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final product = products[index];
                          return Card(
                            child: ListTile(
                              title: Text(product.name),
                              subtitle: Text(
                                '${product.stock} ${product.unit} · ${product.category}',
                              ),
                              trailing: MoneyText(product.sellingPricePaisa),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ProductDetailsScreen(
                                    product: product,
                                    operations: widget.operations,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _addProduct() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AddProductScreen(operations: widget.operations),
    ),
  );
}
