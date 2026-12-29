import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/payment_methods.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/widgets/party_picker.dart';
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
      appBar: HxAppBar(isCustomer ? s.receivePayment : s.paySupplier),
      body: Form(
        key: _formKey,
        child: HxPage(
          spacing: 14,
          children: [
            PartyPicker(
              label: isCustomer ? s.customer : s.supplier,
              hint: isCustomer ? s.selectCustomer : s.selectSupplier,
              emptyIcon: isCustomer
                  ? Icons.person_outline
                  : Icons.local_shipping_outlined,
              names: names,
              selected: validPartyId,
              required: true,
              onChanged: (value) => setState(() => _partyId = value),
            ),
            if (validPartyId != null)
              HxHeroCard(
                label: s.currentDue,
                value: formatMoney(due),
                art: 'hero_wallet',
              ),
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(14),
              children: [
                HxLabeled(
                  s.amount,
                  merge: false,
                  child: TextFormField(
                    controller: _amount,
                    style: Hx.amount.copyWith(
                      fontSize: 24,
                      color: AppColors.primaryDeep,
                    ),
                    decoration: hxInput(
                      hint: '0.00',
                      money: true,
                      suffix: due <= 0
                          ? null
                          : Padding(
                              padding: const EdgeInsets.all(6),
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  backgroundColor: AppColors.primaryLight,
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () => _amount.text = moneyInput(due),
                                child: Text(s.fullAmount),
                              ),
                            ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final amount = parseMoneyPaisa(value ?? '');
                      if (amount == null || amount == 0) return s.amount;
                      return amount > due
                          ? '${s.currentDue} ${formatMoney(due)}'
                          : null;
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Text(s.paymentMethod, style: Hx.section),
                const SizedBox(height: 8),
                Row(
                  spacing: 8,
                  children: [
                    for (final method in paymentMethods)
                      Expanded(
                        child: _MethodTile(
                          icon: paymentMethodIcon(method),
                          label: s.paymentMethodLabel(method),
                          selected: _method == method,
                          onTap: () => setState(() => _method = method),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                HxLabeled(
                  s.referenceOptional,
                  child: TextFormField(
                    controller: _reference,
                    decoration: hxInput(
                      icon: Icons.link,
                      hint: s.referenceHint,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                HxLabeled(
                  s.noteOptional,
                  child: TextFormField(
                    controller: _note,
                    decoration: hxInput(
                      icon: Icons.edit_outlined,
                      hint: s.noteHint,
                    ),
                  ),
                ),
              ],
            ),
            if (validPartyId != null)
              HxSurface(
                color: AppColors.primaryLight,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.dueAfterPayment,
                          style: Hx.section.copyWith(color: AppColors.primary),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: _amount,
                        builder: (context, _) => Text(
                          formatMoney(
                            max(0, due - (parseMoneyPaisa(_amount.text) ?? 0)),
                          ),
                          style: Hx.amount.copyWith(
                            fontSize: 20,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            HxButton(
              kind: HxButtonKind.filled,
              height: 54,
              icon: Icons.check_circle,
              label: s.recordPayment,
              busy: _busy,
              onPressed: _save,
            ),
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
        showHxToast(context, s.saved);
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

  void _showError(String message) => showHxToast(context, message, error: true);
}

/// Payment method as a tile; the chosen one is filled and ticked.
class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.text;
    return Semantics(
      selected: selected,
      button: true,
      child: HxSurface(
        gradient: selected,
        color: AppColors.primaryLight,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 86,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 28, color: color),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
                if (selected)
                  const Positioned(
                    top: 5,
                    right: 5,
                    child: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
