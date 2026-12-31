import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/hishab_ui.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/state_view.dart';
import '../data/direct_payment_models.dart';
import '../data/shop_payment_api.dart';

/// Customers' bKash/Nagad reports waiting for the shop. Verify only after seeing the money in the
/// wallet statement: verifying records the payment in the khata; rejecting changes nothing.
class PaymentRequestsScreen extends StatefulWidget {
  const PaymentRequestsScreen({super.key, required this.api, this.onRecorded});

  final ShopPaymentApi api;

  /// After a verify: pull the new payment into this device's books (sync).
  final Future<void> Function()? onRecorded;

  @override
  State<PaymentRequestsScreen> createState() => _PaymentRequestsScreenState();
}

class _PaymentRequestsScreenState extends State<PaymentRequestsScreen> {
  List<PaymentRequestRecord>? _rows;
  String? _errorId;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.api.requests();
      if (mounted) setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorId = e.errorId);
    }
  }

  Future<void> _decide(PaymentRequestRecord r, {required bool verify}) async {
    final s = AppStrings.of(context);
    String? reason;
    if (verify) {
      final ok = await showConfirmDialog(
        context,
        message: s.confirmVerifyPayment(formatMoney(r.amountPaisa), r.methodLabel, r.externalTxnId),
        confirmLabel: s.verifyPayment,
      );
      if (!ok) return;
    } else {
      reason = await _askReason();
      if (reason == null) return;
    }
    setState(() => _busyId = r.id);
    try {
      if (verify) {
        await widget.api.verify(r.id);
        await widget.onRecorded?.call();
      } else {
        await widget.api.reject(r.id, reason!);
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showHxToast(context, s.error(e.errorId), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<String?> _askReason() {
    final s = AppStrings.of(context);
    final text = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.rejectPayment),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: 300,
          decoration: InputDecoration(labelText: s.rejectReason),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(
            onPressed: () {
              if (text.text.trim().isNotEmpty) Navigator.pop(ctx, text.text.trim());
            },
            child: Text(s.rejectPayment),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(s.paymentRequestsTitle)),
      body: rows == null
          ? (_errorId == null
                ? const StateView.loading()
                : HxPage(children: [HxNotice(tone: HxTone.danger, title: s.error(_errorId!))]))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!rows.any((r) => r.status == 'pending'))
                    HxNotice(tone: HxTone.info, title: s.noPaymentRequests),
                  for (final r in rows) ...[
                    HxCard(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.customerName,
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                              ),
                            ),
                            MoneyText(r.amountPaisa, color: AppColors.success),
                          ],
                        ),
                        Text(
                          [
                            s.paymentRequestLine(r.methodLabel, r.externalTxnId, formatDateTime(r.paidAt)),
                            '→ ${r.toNumber}${r.senderNumber.isEmpty ? '' : ' · ${r.senderNumber}'}',
                            if (r.customerPhone.isNotEmpty) r.customerPhone,
                            if (r.note.isNotEmpty) r.note,
                            if (r.rejectionReason.isNotEmpty) s.rejectedBecause(r.rejectionReason),
                          ].join('\n'),
                          style: Hx.body,
                        ),
                        const SizedBox(height: 6),
                        if (r.status == 'pending')
                          HxPair(
                            HxButton(
                              label: s.rejectPayment,
                              onPressed: _busyId == null ? () => _decide(r, verify: false) : null,
                            ),
                            HxButton(
                              kind: HxButtonKind.filled,
                              label: s.verifyPayment,
                              busy: _busyId == r.id,
                              onPressed: _busyId == null ? () => _decide(r, verify: true) : null,
                            ),
                          )
                        else
                          Text(
                            s.paymentStatus(r.status),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: r.status == 'verified' ? AppColors.success : AppColors.due,
                            ),
                          ),
                      ],
                    ),
                    Hx.gap,
                  ],
                ],
              ),
            ),
    );
  }
}
