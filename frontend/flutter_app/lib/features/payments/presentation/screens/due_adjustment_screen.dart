import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-PAY-03 — FR-PAY-07. Reauthentication and an adjustment reason are required.
class DueAdjustmentScreen extends StatefulWidget {
  const DueAdjustmentScreen({
    super.key,
    required this.partyId,
    required this.partyName,
    required this.duePaisa,
    required this.operations,
    required this.onReauthenticate,
    this.partyType = 'customer',
  });

  /// A customer's due or a supplier's outstanding (what the shop owes them).
  final String partyType;
  final String partyId;
  final String partyName;
  final int duePaisa;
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
        child: HxPage(
          spacing: 14,
          children: [
            HxHeroCard(
              label: '${widget.partyName} · ${s.currentDue}',
              value: formatMoney(widget.duePaisa),
            ),
            HxSegments<bool>(
              options: [(true, s.increase), (false, s.decrease)],
              selected: _increase,
              onSelected: (value) => setState(() => _increase = value),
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
                if (!_increase && amount > widget.duePaisa) {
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
            HxNotice(
              tone: HxTone.warning,
              icon: Icons.lock_outline,
              title: s.reenterPassword,
            ),
            HxButton(
              kind: HxButtonKind.filled,
              label: s.save,
              busy: _busy,
              onPressed: _save,
            ),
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
      await widget.operations.adjustDue(
        widget.partyId,
        deltaPaisa: _increase ? amount : -amount,
        reason: _reason.text.trim(),
        partyType: widget.partyType,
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

  void _showError(String message) => showHxToast(context, message, error: true);
}
