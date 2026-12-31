import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_parser.dart';
import '../../../core/widgets/hishab_ui.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/state_view.dart';
import '../../shop_profile/presentation/widgets/shop_form.dart' show formatPaisaInput;
import '../../customer_portal/data/models/portal_models.dart';
import '../../customer_portal/presentation/providers/customer_portal_controller.dart';
import '../data/direct_payment_models.dart';

/// Customer pays the shop in their own bKash/Nagad app, then reports the transaction ID here.
/// Nothing is paid by this screen and the due does not change until the shop verifies it.
class PortalPayScreen extends StatefulWidget {
  const PortalPayScreen({super.key, required this.controller, required this.shop});

  final CustomerPortalController controller;
  final LinkedShop shop;

  @override
  State<PortalPayScreen> createState() => _PortalPayScreenState();
}

class _PortalPayScreenState extends State<PortalPayScreen> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: formatPaisaInput(widget.shop.duePaisa),
  );
  final _txn = TextEditingController();
  final _sender = TextEditingController();
  final _note = TextEditingController();
  late final Future<List<PaymentMethodSetting>> _methods = widget
      .controller
      .repository
      .paymentMethods(widget.shop.shopId);
  PaymentMethodSetting? _method;
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    for (final c in [_amount, _txn, _sender, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    try {
      await widget.controller.repository.submitPayment(
        widget.shop.shopId,
        method: _method!.method,
        amountPaisa: parseMoneyPaisa(_amount.text)!,
        transactionId: _txn.text.trim(),
        senderNumber: _sender.text.trim(),
        note: _note.text.trim(),
      );
      await widget.controller.load();
      if (!mounted) return;
      showHxToast(context, AppStrings.of(context).paymentSubmitted);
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
    final shop = widget.shop;
    return Scaffold(
      appBar: AppBar(title: Text(s.payTo(shop.shopName))),
      body: FutureBuilder<List<PaymentMethodSetting>>(
        future: _methods,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const StateView.loading();
          }
          final methods = snap.data ?? const [];
          if (methods.isEmpty) {
            return HxPage(
              children: [HxNotice(tone: HxTone.info, title: s.noPaymentMethod)],
            );
          }
          _method ??= methods.first;
          final m = _method!;
          final amount = parseMoneyPaisa(_amount.text);
          return Form(
            key: _form,
            child: HxPage(
              spacing: 14,
              children: [
                HxCard(
                  children: [
                    HxKeyValue(s.shopName, shop.shopName),
                    if (shop.shopOwnerName.isNotEmpty)
                      HxKeyValue(s.ownerName, shop.shopOwnerName),
                    HxKeyValue(s.yourDue, formatMoney(shop.duePaisa)),
                  ],
                ),
                TextFormField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: s.amountToSend,
                    prefixText: '৳ ',
                    suffix: TextButton(
                      onPressed: () => setState(
                        () => _amount.text = formatPaisaInput(shop.duePaisa),
                      ),
                      child: Text(s.payFullDue),
                    ),
                  ),
                  validator: (v) {
                    final paisa = parseMoneyPaisa(v ?? '');
                    if (paisa == null || paisa <= 0) return s.error('ERR-PAY-005');
                    if (paisa > shop.duePaisa) return s.error('ERR-PAY-006');
                    return null;
                  },
                ),
                SegmentedButton<String>(
                  segments: [
                    for (final x in methods)
                      ButtonSegment(value: x.method, label: Text(x.label)),
                  ],
                  selected: {m.method},
                  onSelectionChanged: (v) => setState(
                    () => _method = methods.firstWhere((x) => x.method == v.first),
                  ),
                ),
                HxCard(
                  children: [
                    Text(s.sendToNumber, style: Hx.body),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            m.accountNumber,
                            style: Hx.amount.copyWith(fontSize: 24),
                          ),
                        ),
                        IconButton(
                          tooltip: s.accountNumber,
                          icon: const Icon(Icons.copy_outlined),
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: m.accountNumber),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${m.label} · ${s.accountTypeLabel(m.accountType)}'
                      '${m.holderName.isEmpty ? '' : ' · ${s.accountHolder(m.holderName)}'}',
                      style: Hx.body,
                    ),
                    const SizedBox(height: 8),
                    for (final (i, step) in s
                        .paySteps(
                          m.label,
                          m.accountType,
                          amount == null ? '' : formatMoney(amount),
                          m.accountNumber,
                        )
                        .indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${i + 1}. $step'),
                      ),
                    if (m.instructions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          m.instructions,
                          style: const TextStyle(color: AppColors.primary),
                        ),
                      ),
                  ],
                ),
                TextFormField(
                  controller: _txn,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(labelText: s.transactionIdLabel),
                  validator: (v) => RegExp(r'^[A-Za-z0-9 -]{6,40}$').hasMatch(v?.trim() ?? '')
                      ? null
                      : s.error('ERR-PAYREQ-005'),
                ),
                TextFormField(
                  controller: _sender,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: s.senderNumberOptional),
                ),
                TextFormField(
                  controller: _note,
                  decoration: InputDecoration(labelText: s.noteOptional),
                ),
                if (_errorId != null)
                  HxNotice(tone: HxTone.danger, title: s.error(_errorId!)),
                HxButton(
                  kind: HxButtonKind.filled,
                  label: s.submitForVerification,
                  busy: _busy,
                  onPressed: _busy ? null : _submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
