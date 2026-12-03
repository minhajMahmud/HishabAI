import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_supplier_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-SUP-03 — FR-SUP-02..04, FR-PAY-04.
class SupplierLedgerScreen extends StatelessWidget {
  const SupplierLedgerScreen({
    super.key,
    required this.supplier,
    required this.operations,
  });

  final Supplier supplier;
  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${s.ledger}: ${supplier.name}')),
      body: Column(
        children: [
          Card(
            child: ListTile(
              title: Text(s.outstanding),
              trailing: MoneyText(supplier.outstandingPaisa, color: Colors.red),
            ),
          ),
          FilledButton.icon(
            onPressed: !operations.can(ShopPermission.payments)
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => RecordPaymentScreen(
                        operations: operations,
                        direction: PaymentDirection.supplierPayment,
                        initialPartyId: supplier.id,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.payments_outlined),
            label: Text(s.paySupplier),
          ),
          TextButton(
            onPressed: !operations.can(ShopPermission.suppliers)
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AddSupplierScreen(
                        supplier: supplier,
                        operations: operations,
                      ),
                    ),
                  ),
            child: Text(s.editSupplier),
          ),
          Expanded(
            child: FutureBuilder<List<LedgerEntry>>(
              future: operations.ledger(
                partyType: 'supplier',
                partyId: supplier.id,
              ),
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
                    icon: Icons.menu_book_outlined,
                    message: s.noTransactions,
                  );
                }
                return ListView.builder(
                  itemCount: snapshot.data!.length,
                  itemBuilder: (context, index) {
                    final entry = snapshot.data![index];
                    return ListTile(
                      title: Text(entry.description),
                      subtitle: Text(
                        '${formatDateTime(entry.occurredAt)} · ${AppStrings.of(context).syncStatusLabel(entry.syncStatus)}',
                      ),
                      trailing: MoneyText(
                        entry.balancePaisa,
                        color: Colors.red,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
