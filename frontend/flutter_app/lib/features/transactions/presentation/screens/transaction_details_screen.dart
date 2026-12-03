import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';

/// SCR-TRANS-04 — FR-TRANS-04..05. Cancellation is audited and reverses local stock and ledger entries.
class TransactionDetailsScreen extends StatefulWidget {
  const TransactionDetailsScreen({
    super.key,
    required this.transaction,
    required this.operations,
    this.ownerActions = false,
  });

  final TransactionRecord transaction;
  final MerchantOperationsController operations;

  /// Owner-only actions (cancel / adjust due). Off for merchants: the server rejects them (ERR-SEC-002).
  final bool ownerActions;

  @override
  State<TransactionDetailsScreen> createState() =>
      _TransactionDetailsScreenState();
}

class _TransactionDetailsScreenState extends State<TransactionDetailsScreen> {
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final transaction = widget.transaction;
    return Scaffold(
      appBar: AppBar(title: Text(s.transactions)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(transaction.kind.name),
                  subtitle: Text(formatDateTime(transaction.occurredAt)),
                ),
                ListTile(
                  title: Text(s.customer),
                  trailing: Text(transaction.partyName ?? s.walkInSale),
                ),
                ListTile(
                  title: Text(s.total),
                  trailing: MoneyText(transaction.totalPaisa),
                ),
                ListTile(
                  title: Text(s.paid),
                  trailing: MoneyText(transaction.paidPaisa),
                ),
                ListTile(
                  title: Text(s.paymentMethod),
                  trailing: Text(
                    s.paymentMethodLabel(transaction.paymentMethod),
                  ),
                ),
                ListTile(
                  title: Text(s.due),
                  trailing: MoneyText(transaction.duePaisa, color: Colors.red),
                ),
                ListTile(
                  title: Text(s.pendingSync),
                  trailing: Text(transaction.syncStatus),
                ),
                for (final item in transaction.items)
                  ListTile(
                    title: Text(_productName(item.productId)),
                    subtitle: Text('${item.quantity}'),
                    trailing: MoneyText(item.totalPaisa),
                  ),
              ],
            ),
          ),
          if (!transaction.isCancelled && widget.ownerActions)
            TextFormField(
              controller: _reason,
              decoration: InputDecoration(labelText: s.cancelReason),
            ),
          if (!transaction.isCancelled && widget.ownerActions)
            FilledButton(
              onPressed: _busy ? null : _cancel,
              child: Text(s.confirmCancelTransaction),
            ),
        ],
      ),
    );
  }

  String _productName(String productId) {
    final matches = widget.operations.products.where(
      (product) => product.id == productId,
    );
    return matches.isEmpty ? productId : matches.first.name;
  }

  Future<void> _cancel() async {
    if (_reason.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).cancelReason)),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      message: AppStrings.of(context).confirmCancelTransaction,
      confirmLabel: AppStrings.of(context).cancel,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.operations.cancelTransaction(
        widget.transaction.id,
        reason: _reason.text,
      );
      if (mounted) Navigator.pop(context);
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
