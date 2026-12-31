import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/hishab_ui.dart';
import '../../../core/widgets/state_view.dart';
import '../data/direct_payment_models.dart';
import '../data/shop_payment_api.dart';

/// Owner: the shop's own bKash/Nagad receiving numbers, shown to customers who want to pay.
/// Only numbers are kept: never a PIN, OTP or password.
class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key, required this.api});

  final ShopPaymentApi api;

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _Editor {
  _Editor(PaymentMethodSetting m)
    : method = m.method,
      enabled = m.enabled && m.accountNumber.isNotEmpty,
      type = m.accountType,
      number = TextEditingController(text: m.accountNumber),
      holder = TextEditingController(text: m.holderName),
      instructions = TextEditingController(text: m.instructions);

  final String method;
  bool enabled;
  String type;
  final TextEditingController number, holder, instructions;

  PaymentMethodSetting get value => PaymentMethodSetting(
    method: method,
    enabled: enabled,
    accountNumber: number.text.trim(),
    accountType: type,
    holderName: holder.text.trim(),
    instructions: instructions.text.trim(),
  );
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  final _form = GlobalKey<FormState>();
  List<_Editor>? _editors;
  String? _errorId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = {for (final m in await widget.api.methods()) m.method: m};
      setState(() => _editors = [
        for (final method in const ['bkash', 'nagad'])
          _Editor(saved[method] ?? PaymentMethodSetting(method: method, enabled: false)),
      ]);
    } on ApiException catch (e) {
      setState(() => _errorId = e.errorId);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final s = AppStrings.of(context);
    if (!await showConfirmDialog(context, message: s.confirmNumberChange, confirmLabel: s.save)) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    try {
      await widget.api.saveMethods([for (final e in _editors!) e.value]);
      if (!mounted) return;
      showHxToast(context, s.saved);
      Navigator.pop(context);
    } on ApiException catch (e) {
      setState(() => _errorId = e.errorId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editors = _editors;
    return Scaffold(
      appBar: AppBar(title: Text(s.paymentMethodsTitle)),
      body: editors == null
          ? (_errorId == null
                ? const StateView.loading()
                : HxPage(children: [HxNotice(tone: HxTone.danger, title: s.error(_errorId!))]))
          : Form(
              key: _form,
              child: HxPage(
                spacing: 14,
                children: [
                  Text(s.paymentMethodsSubtitle, style: Hx.body),
                  for (final e in editors)
                    HxCard(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.acceptVia(e.value.label)),
                          value: e.enabled,
                          onChanged: (on) => setState(() => e.enabled = on),
                        ),
                        if (e.enabled) ...[
                          TextFormField(
                            controller: e.number,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: s.accountNumber,
                              hintText: '01XXXXXXXXX',
                            ),
                            validator: (v) => Validators.mobile(
                                      v?.replaceAll(RegExp(r'[\s-]'), '').replaceFirst(RegExp(r'^\+?88'), ''),
                                    ) ==
                                    null
                                ? null
                                : s.error('ERR-PAYREQ-003'),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: e.type,
                            decoration: InputDecoration(labelText: s.accountType),
                            items: [
                              for (final t in const ['personal', 'merchant', 'agent'])
                                DropdownMenuItem(value: t, child: Text(s.accountTypeLabel(t))),
                            ],
                            onChanged: (t) => setState(() => e.type = t ?? e.type),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: e.holder,
                            decoration: InputDecoration(labelText: s.holderNameOptional),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: e.instructions,
                            maxLength: 300,
                            decoration: InputDecoration(labelText: s.instructionsOptional),
                          ),
                        ],
                      ],
                    ),
                  if (_errorId != null) HxNotice(tone: HxTone.danger, title: s.error(_errorId!)),
                  HxButton(
                    kind: HxButtonKind.filled,
                    label: s.save,
                    busy: _busy,
                    onPressed: _busy ? null : _save,
                  ),
                ],
              ),
            ),
    );
  }
}
