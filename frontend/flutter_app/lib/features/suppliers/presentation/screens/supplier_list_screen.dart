import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_supplier_screen.dart';
import 'supplier_ledger_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-SUP-01 — FR-SUP-01, FR-SUP-03.
class SupplierListScreen extends StatefulWidget {
  const SupplierListScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

  @override
  State<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends State<SupplierListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.suppliers)),
      floatingActionButton: !widget.operations.can(ShopPermission.suppliers)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _push(
                context,
                AddSupplierScreen(operations: widget.operations),
              ),
              icon: const Icon(Icons.add),
              label: Text(s.addSupplier),
            ),
      body: AnimatedBuilder(
        animation: widget.operations,
        builder: (context, _) {
          final suppliers = widget.operations.suppliers
              .where(
                (supplier) =>
                    supplier.name.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();
          if (widget.operations.isLoading && suppliers.isEmpty) {
            return const StateView.loading();
          }
          if (suppliers.isEmpty) {
            return StateView(
              icon: Icons.local_shipping_outlined,
              message: s.noSuppliers,
              actionLabel: s.addSupplier,
              onAction: () => _push(
                context,
                AddSupplierScreen(operations: widget.operations),
              ),
            );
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
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                  itemCount: suppliers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final supplier = suppliers[index];
                    return Card(
                      child: ListTile(
                        title: Text(supplier.name),
                        subtitle: Text(supplier.phone),
                        trailing: MoneyText(
                          supplier.outstandingPaisa,
                          color: Colors.red,
                        ),
                        onTap: () => _push(
                          context,
                          SupplierLedgerScreen(
                            supplier: supplier,
                            operations: widget.operations,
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

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
}
