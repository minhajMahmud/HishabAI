import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-PAY-03 — FR-PAY-07. Reauthentication and an adjustment reason are required.
class DueAdjustmentScreen extends StatefulWidget {
  const DueAdjustmentScreen({
    super.key,
    required this.customer,
    required this.operations,
    required this.onReauthenticate,
  });

  final Customer customer;
  final MerchantOperationsController operations;
  final Future<String?> Function(String password) onReauthenticate;

  @override
  State<DueAdjustmentScreen> createState() => _DueAdjustmentScreenState();
}

class _DueAdjustmentScreenState extends State<DueAdjustmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _password = TextEditingController();
  bool _increase = true;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.adjustDue)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              title: Text(s.currentDue),
              trailing: MoneyText(widget.customer.duePaisa),
            ),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(s.increase)),
                ButtonSegment(value: false, label: Text(s.decrease)),
              ],
              selected: {_increase},
              onSelectionChanged: (selection) =>
                  setState(() => _increase = selection.first),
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
                if (!_increase && amount > widget.customer.duePaisa) {
                  return s.currentDue;
                }
                return null;
              },
            ),
            TextFormField(
              controller: _reason,
              decoration: InputDecoration(labelText: s.adjustmentReason),
              validator: (value) => (value?.trim().isNotEmpty ?? false)
                  ? null
                  : s.adjustmentReason,
            ),
            TextFormField(
              controller: _password,
              decoration: InputDecoration(labelText: s.reenterPassword),
              obscureText: true,
              validator: (value) =>
                  (value?.isNotEmpty ?? false) ? null : s.password,
            ),
            const SizedBox(height: 12),
            AppButton(label: s.save, busy: _busy, onPressed: _save),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final confirmed = await showConfirmDialog(
      context,
      message: AppStrings.of(context).adjustDue,
      confirmLabel: AppStrings.of(context).save,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final s = AppStrings.of(context);
    try {
      final errorId = await widget.onReauthenticate(_password.text);
      if (!mounted) return;
      if (errorId != null) {
        _showError(s.error(errorId));
        return;
      }
      final amount = parseMoneyPaisa(_amount.text)!;
      await widget.operations.adjustCustomerDue(
        widget.customer.id,
        deltaPaisa: _increase ? amount : -amount,
        reason: _reason.text.trim(),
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
