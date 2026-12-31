import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_supplier_screen.dart';
import 'supplier_ledger_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-SUP-01 — FR-SUP-01, FR-SUP-03.
class SupplierListScreen extends StatefulWidget {
  const SupplierListScreen({
    super.key,
    required this.operations,
    this.onReauthenticate,
  });

  final MerchantOperationsController operations;

  /// Owner only: lets the owner correct a supplier's outstanding (null hides it).
  final Future<String?> Function(String password)? onReauthenticate;

  @override
  State<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends State<SupplierListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final canEdit = widget.operations.can(ShopPermission.suppliers);
    void add() =>
        _push(context, AddSupplierScreen(operations: widget.operations));
    return Scaffold(
      appBar: AppBar(title: Text(s.supplierKhata)),
      body: AnimatedBuilder(
        animation: widget.operations,
        builder: (context, _) {
          final query = _query.toLowerCase();
          final suppliers = widget.operations.suppliers
              .where(
                (supplier) =>
                    supplier.name.toLowerCase().contains(query) ||
                    supplier.phone.contains(query),
              )
              .toList();
          if (widget.operations.isLoading && suppliers.isEmpty) {
            return const StateView.loading();
          }
          return HxPage(
            children: [
              AppSearchField(
                label: s.searchNameOrMobile,
                onChanged: (value) => setState(() => _query = value),
              ),
              Hx.gap,
              if (suppliers.isEmpty)
                SizedBox(
                  height: 240,
                  child: StateView(
                    icon: Icons.local_shipping_outlined,
                    message: s.noSuppliers,
                  ),
                )
              else
                HxCard(
                  children: [
                    for (final supplier in suppliers)
                      HxRow(
                        leading: HxAvatar(supplier.name),
                        title: supplier.name,
                        subtitle: [
                          if (supplier.contactPerson.isNotEmpty)
                            supplier.contactPerson,
                          if (supplier.phone.isNotEmpty) supplier.phone,
                          if (!supplier.isActive) s.inactive,
                        ].join(' · '),
                        trailingText: formatMoney(supplier.outstandingPaisa),
                        trailingColor: supplier.outstandingPaisa > 0
                            ? AppColors.due
                            : AppColors.success,
                        onTap: () => _push(
                          context,
                          SupplierLedgerScreen(
                            supplier: supplier,
                            operations: widget.operations,
                            onReauthenticate: widget.onReauthenticate,
                          ),
                        ),
                      ),
                  ],
                ),
              if (canEdit) ...[
                Hx.gap,
                HxButton(
                  kind: HxButtonKind.filled,
                  label: s.addSupplier,
                  icon: Icons.add,
                  onPressed: add,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
}
