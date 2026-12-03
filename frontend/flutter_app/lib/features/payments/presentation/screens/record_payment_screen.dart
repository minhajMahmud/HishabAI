import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-PAY-01 — FR-PAY-01, FR-PAY-03, FR-PAY-06. Customer and supplier balances are separate.
class RecordPaymentScreen extends StatefulWidget {
  const RecordPaymentScreen({
    super.key,
    required this.operations,
    required this.direction,
    this.initialPartyId,
  });

  final MerchantOperationsController operations;
  final PaymentDirection direction;
  final String? initialPartyId;

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  late String? _partyId = widget.initialPartyId;
  String _method = 'CASH';
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final customers = widget.operations.customers
        .where((item) => item.isActive)
        .toList();
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive)
        .toList();
    final isCustomer = widget.direction == PaymentDirection.customerReceipt;
    final names = isCustomer
        ? {for (final party in customers) party.id: party.name}
        : {for (final party in suppliers) party.id: party.name};
    final validPartyId = names.containsKey(_partyId) ? _partyId : null;
    final customer = isCustomer
        ? customers.where((party) => party.id == validPartyId).firstOrNull
        : null;
    final supplier = !isCustomer
        ? suppliers.where((party) => party.id == validPartyId).firstOrNull
        : null;
    final due = customer?.duePaisa ?? supplier?.outstandingPaisa ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(isCustomer ? s.receivePayment : s.paySupplier),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: validPartyId,
              decoration: InputDecoration(
                labelText: isCustomer ? s.customer : s.supplier,
              ),
              items: names.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _partyId = value),
              validator: (value) =>
                  value == null ? (isCustomer ? s.customer : s.supplier) : null,
            ),
            if (customer != null || supplier != null)
              ListTile(
                title: Text(s.currentDue),
                trailing: MoneyText(
                  due,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            TextFormField(
              controller: _amount,
              decoration: InputDecoration(
                labelText: s.amount,
                prefixText: '৳ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final amount = parseMoneyPaisa(value ?? '');
                if (amount == null || amount == 0) return s.amount;
                return amount > due ? s.currentDue : null;
              },
            ),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: InputDecoration(labelText: s.paymentMethod),
              items: [
                DropdownMenuItem(value: 'CASH', child: Text(s.cash)),
                DropdownMenuItem(value: 'BANK', child: Text(s.bank)),
                DropdownMenuItem(
                  value: 'MOBILE_BANKING',
                  child: Text(s.mobileBanking),
                ),
                DropdownMenuItem(value: 'OTHER', child: Text(s.other)),
              ],
              onChanged: (value) => setState(() => _method = value ?? 'CASH'),
            ),
            TextFormField(
              controller: _reference,
              decoration: InputDecoration(labelText: s.referenceOptional),
            ),
            TextFormField(
              controller: _note,
              decoration: InputDecoration(labelText: s.noteOptional),
            ),
            const SizedBox(height: 8),
            AppButton(label: s.recordPayment, busy: _busy, onPressed: _save),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _partyId == null) return;
    final s = AppStrings.of(context);
    final confirmed = await showConfirmDialog(
      context,
      message: s.recordPayment,
      confirmLabel: s.recordPayment,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.operations.recordPayment(
        direction: widget.direction,
        partyId: _partyId!,
        amountPaisa: parseMoneyPaisa(_amount.text)!,
        method: _method,
        reference: _reference.text,
        note: _note.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.saved)));
        Navigator.pop(context);
      }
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
