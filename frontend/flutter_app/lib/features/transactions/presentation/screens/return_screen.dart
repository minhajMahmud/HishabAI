import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/payment_methods.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';

/// Return part or all of a sale (stock comes back) or purchase (stock goes out).
/// Prices come from the original; the value shown here is an estimate, the repository computes the posted one.
class ReturnScreen extends StatefulWidget {
  const ReturnScreen({
    super.key,
    required this.original,
    required this.operations,
  });

  final TransactionRecord original;
  final MerchantOperationsController operations;

  @override
  State<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends State<ReturnScreen> {
  final _form = GlobalKey<FormState>();
  late final Map<String, double> _left = widget.operations.returnable(
    widget.original,
  );
  late final Map<String, TextEditingController> _qty = {
    for (final pid in _left.keys) pid: TextEditingController(),
  };
  final _refund = TextEditingController();
  final _reason = TextEditingController();
  String _method = 'CASH';
  bool _busy = false;

  bool get _walkIn => widget.original.partyId == null;

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _refund.dispose();
    _reason.dispose();
    super.dispose();
  }

  Map<String, double> get _quantities => {
    for (final e in _qty.entries)
      if ((parseQuantity(e.value.text) ?? 0) > 0)
        e.key: parseQuantity(e.value.text)!,
  };

  int get _estimate {
    final o = widget.original;
    final bought = <String, double>{};
    final value = <String, int>{};
    for (final i in o.items) {
      bought[i.productId] = (bought[i.productId] ?? 0) + i.quantity;
      value[i.productId] = (value[i.productId] ?? 0) + i.totalPaisa;
    }
    final itemsTotal = value.values.fold(0, (a, b) => a + b);
    if (itemsTotal == 0) return 0;
    final exact = _quantities.entries.fold<double>(
      0,
      (sum, e) => sum + value[e.key]! * e.value / bought[e.key]!,
    );
    return (exact * o.totalPaisa / itemsTotal).round();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isSale = widget.original.kind == TransactionKind.sale;
    final estimate = _estimate;
    return Scaffold(
      appBar: AppBar(title: Text(isSale ? s.saleReturn : s.purchaseReturn)),
      body: Form(
        key: _form,
        child: HxPage(
          children: [
            HxCard(
              children: [
                for (final pid in _left.keys)
                  HxLabeled(
                    _productName(pid),
                    child: TextFormField(
                      controller: _qty[pid],
                      enabled: _left[pid]! > 0,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: hxInput(
                        hint: s.returnLeft(_trim(_left[pid]!)),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final q = parseQuantity(v);
                        return q == null || q > _left[pid]! + 1e-9
                            ? s.returnLeft(_trim(_left[pid]!))
                            : null;
                      },
                    ),
                  ),
              ],
            ),
            Hx.gap,
            HxCard(
              children: [
                HxKeyValue(s.returnValue, formatMoney(estimate)),
                HxLabeled(
                  s.refundNow,
                  child: TextFormField(
                    controller: _refund,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: hxInput(
                      hint: _walkIn ? formatMoney(estimate) : '0',
                    ),
                    validator: (v) {
                      final paisa = (v ?? '').trim().isEmpty
                          ? (_walkIn ? estimate : 0)
                          : parseMoneyPaisa(v!);
                      return paisa == null || paisa > estimate
                          ? s.refundNow
                          : null;
                    },
                  ),
                ),
                HxLabeled(
                  s.paymentMethod,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _method,
                    decoration: hxInput(icon: paymentMethodIcon(_method)),
                    items: [
                      for (final m in paymentMethods)
                        DropdownMenuItem(
                          value: m,
                          child: Text(s.paymentMethodLabel(m)),
                        ),
                    ],
                    onChanged: (v) => setState(() => _method = v ?? 'CASH'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _walkIn ? s.walkInRefundFull : s.returnRestOffDue,
                    style: Hx.subtitle,
                  ),
                ),
              ],
            ),
            Hx.gap,
            HxField(
              child: TextFormField(
                controller: _reason,
                decoration: InputDecoration(labelText: s.returnReason),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.returnReason : null,
              ),
            ),
            HxButton(
              label: s.returnItems,
              busy: _busy,
              onPressed: _quantities.isEmpty ? null : _save,
            ),
          ],
        ),
      ),
    );
  }

  String _trim(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toString();

  String _productName(String productId) =>
      widget.operations.products
          .where((p) => p.id == productId)
          .firstOrNull
          ?.name ??
      productId;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final refund = _refund.text.trim().isEmpty
        ? (_walkIn ? _estimate : 0)
        : parseMoneyPaisa(_refund.text)!;
    setState(() => _busy = true);
    try {
      await widget.operations.returnTransaction(
        widget.original.id,
        quantities: _quantities,
        refundPaisa: refund,
        paymentMethod: _method,
        reason: _reason.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on ArgumentError catch (error) {
      _error(error.message.toString());
    } on StateError catch (error) {
      _error(error.message.toString());
    } on Exception catch (error) {
      _error(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _error(String message) => showHxToast(context, message, error: true);
}
