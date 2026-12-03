import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';

/// SCR-TRANS-03 — FR-TRANS-03, NFR-06.5. No financial record is written before Confirm.
class TransactionConfirmationScreen extends StatefulWidget {
  const TransactionConfirmationScreen({
    super.key,
    required this.draft,
    required this.operations,
  });

  final TransactionDraft draft;
  final MerchantOperationsController operations;

  @override
  State<TransactionConfirmationScreen> createState() =>
      _TransactionConfirmationScreenState();
}

class _TransactionConfirmationScreenState
    extends State<TransactionConfirmationScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final customerMatches = widget.operations.customers.where(
      (item) => item.id == widget.draft.customerId,
    );
    final supplierMatches = widget.operations.suppliers.where(
      (item) => item.id == widget.draft.supplierId,
    );
    final Customer? customer = customerMatches.isEmpty
        ? null
        : customerMatches.first;
    final Supplier? supplier = supplierMatches.isEmpty
        ? null
        : supplierMatches.first;
    final partyName = customer?.name ?? supplier?.name ?? s.walkInSale;
    final kindLabel = switch (widget.draft.kind) {
      TransactionKind.sale => s.sale,
      TransactionKind.purchase => s.purchase,
      TransactionKind.expense => s.expense,
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.confirmTransaction)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(s.transactionType),
                  trailing: Text(kindLabel),
                ),
                if (widget.draft.kind != TransactionKind.expense)
                  ListTile(
                    title: Text(
                      widget.draft.kind == TransactionKind.sale
                          ? s.customer
                          : s.supplier,
                    ),
                    trailing: Text(partyName),
                  ),
                ListTile(
                  title: Text(s.total),
                  trailing: MoneyText(widget.draft.totalPaisa),
                ),
                ListTile(
                  title: Text(s.paid),
                  trailing: MoneyText(widget.draft.paidPaisa),
                ),
                ListTile(
                  title: Text(s.paymentMethod),
                  trailing: Text(
                    s.paymentMethodLabel(widget.draft.paymentMethod),
                  ),
                ),
                ListTile(
                  title: Text(s.due),
                  trailing: MoneyText(widget.draft.duePaisa, color: Colors.red),
                ),
                if (widget.draft.note.isNotEmpty)
                  ListTile(
                    title: Text(s.noteOptional),
                    subtitle: Text(widget.draft.note),
                  ),
              ],
            ),
          ),
          AppButton(label: s.saveTransaction, busy: _busy, onPressed: _confirm),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(s.editCustomer),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.operations.createTransaction(widget.draft);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppStrings.of(context).saved)));
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } on ApiException catch (error) {
      if (mounted) _showError(AppStrings.of(context).error(error.errorId));
    } on ArgumentError catch (error) {
      _showError(error.message.toString());
    } on StateError catch (error) {
      _showError(error.message.toString());
    } on Exception catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}
