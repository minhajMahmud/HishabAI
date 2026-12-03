import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-PAY-02 — FR-PAY-05.
class PaymentHistoryScreen extends StatelessWidget {
  const PaymentHistoryScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.paymentHistory)),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          if (operations.isLoading && operations.payments.isEmpty) {
            return const StateView.loading();
          }
          if (operations.payments.isEmpty) {
            return StateView(
              icon: Icons.payments_outlined,
              message: s.noPayments,
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: operations.payments.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final payment = operations.payments[index];
              final received =
                  payment.direction == PaymentDirection.customerReceipt;
              return Card(
                child: ListTile(
                  title: Text(payment.partyName),
                  subtitle: Text(
                    '${received ? s.receivePayment : s.paySupplier} · ${payment.method}',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      MoneyText(
                        payment.amountPaisa,
                        color: received ? AppColors.success : AppColors.due,
                      ),
                      Text(
                        payment.syncStatus,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
