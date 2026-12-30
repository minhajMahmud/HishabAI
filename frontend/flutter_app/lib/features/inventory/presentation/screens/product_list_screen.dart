import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../widgets/product_row.dart';
import '../../../../core/widgets/search_field.dart';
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
  bool _inPacks = false;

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
          final q = _query.toLowerCase();
          final products = widget.operations.products.where((product) {
            // A pack name finds the products sold in it ("বস্তা ২৫").
            final units = [
              product.packUnit,
              for (final u in product.unitConfig.units) ...[u.name, u.nameBn],
            ];
            return product.isActive &&
                (!_inPacks ||
                    product.sealedPacks > 0 ||
                    product.sealedUnits.isNotEmpty) &&
                (product.name.toLowerCase().contains(q) ||
                    product.category.toLowerCase().contains(q) ||
                    units.any(
                      (u) => u.isNotEmpty && u.toLowerCase().contains(q),
                    ));
          }).toList();
          if (widget.operations.isLoading && products.isEmpty) {
            return const StateView.loading();
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: AppSearchField(
                  label: s.searchProduct,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilterChip(
                    label: Text(s.inPacksOnly),
                    selected: _inPacks,
                    onSelected: (v) => setState(() => _inPacks = v),
                  ),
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
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                              ),
                              child: ProductRow(
                                product: product,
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
