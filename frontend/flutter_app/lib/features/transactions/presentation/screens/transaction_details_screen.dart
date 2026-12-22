import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';
import 'return_screen.dart';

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
    final t = widget.transaction;
    final kind = switch (t.kind) {
      TransactionKind.sale => s.sale,
      TransactionKind.purchase => s.purchase,
      TransactionKind.expense => s.expense,
      TransactionKind.saleReturn => s.saleReturn,
      TransactionKind.purchaseReturn => s.purchaseReturn,
    };
    final (badge, badgeBg, badgeFg) = t.duePaisa <= 0
        ? (s.fullyPaid, Hx.successTint, AppColors.success)
        : t.paidPaisa > 0
        ? (s.partlyPaid, Hx.dueTint, AppColors.due)
        : (s.unpaid, Hx.dueTint, AppColors.due);
    final customer = t.kind == TransactionKind.sale && t.partyId != null
        ? widget.operations.customers
              .where((c) => c.id == t.partyId)
              .firstOrNull
        : null;
    final local = t.occurredAt.toLocal();
    return Scaffold(
      appBar: AppBar(title: Text(s.transactionDetails)),
      body: HxPage(
        children: [
          HxCard(
            divided: false,
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(child: Text(kind, style: Hx.section)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      t.isCancelled ? s.cancelled : badge,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: t.isCancelled ? AppColors.due : badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                formatMoney(t.totalPaisa),
                style: Hx.amount.copyWith(
                  fontSize: 30,
                  color: AppColors.text,
                  decoration: t.isCancelled ? TextDecoration.lineThrough : null,
                ),
              ),
              Text(formatDateTime(local), style: Hx.body),
              Text(
                s.transactionNo(t.id.length > 8 ? t.id.substring(0, 8) : t.id),
                style: Hx.subtitle,
              ),
            ],
          ),
          Hx.gap,
          if (t.partyName != null)
            HxCard(
              children: [
                HxRow(
                  leading: HxAvatar(t.partyName!),
                  title: t.partyName!,
                  subtitle: t.kind.base == TransactionKind.purchase
                      ? s.supplier
                      : s.customerAccountTxn,
                ),
              ],
            )
          else
            HxInfoCard(
              title: s.generalTransaction,
              body: s.generalTransactionBody,
            ),
          if (t.items.isNotEmpty) ...[
            Hx.gap,
            HxCard(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    t.items.length > 1
                        ? '${s.productDetailsTitle} · ${s.itemsCount(t.items.length)}'
                        : s.productDetailsTitle,
                    style: Hx.section,
                  ),
                ),
                for (final item in t.items)
                  HxRow(
                    title: _productName(item.productId),
                    subtitle:
                        '${item.quantity} × ${formatMoney(item.unitPricePaisa)}',
                    trailingText: formatMoney(item.totalPaisa),
                  ),
              ],
            ),
          ],
          Hx.gap,
          HxCard(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(s.paymentBreakdown, style: Hx.section),
              ),
              Column(
                children: [
                  HxKeyValue(s.totalPrice, formatMoney(t.totalPaisa)),
                  HxKeyValue(
                    '${s.cashPaid} (${s.paymentMethodLabel(t.paymentMethod)})',
                    formatMoney(t.paidPaisa),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HxKeyValue(
                    s.thisTxnDue,
                    formatMoney(t.duePaisa),
                    valueColor: t.duePaisa > 0
                        ? AppColors.due
                        : AppColors.success,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      t.duePaisa > 0 ? s.dueAddedToKhata : s.paidInFull,
                      style: Hx.subtitle,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (customer != null) ...[
            Hx.gap,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(s.currentKhataDue, style: Hx.body)),
                  Text(
                    formatMoney(customer.duePaisa),
                    style: Hx.amount.copyWith(color: AppColors.due),
                  ),
                ],
              ),
            ),
          ],
          Hx.gap,
          HxButton(
            label: s.backToHistory,
            onPressed: () => Navigator.maybePop(context),
          ),
          if (t.returnsId != null) ...[
            Hx.gap,
            HxKeyValue(
              s.returnOf,
              s.transactionNo(
                t.returnsId!.length > 8
                    ? t.returnsId!.substring(0, 8)
                    : t.returnsId!,
              ),
            ),
          ],
          if (!t.isCancelled &&
              widget.ownerActions &&
              (t.kind == TransactionKind.sale ||
                  t.kind == TransactionKind.purchase) &&
              widget.operations
                  .returnable(t)
                  .values
                  .any((q) => q > 1e-9)) ...[
            Hx.gap,
            HxButton(
              kind: HxButtonKind.tinted,
              label: s.returnItems,
              onPressed: () async {
                final done = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReturnScreen(
                      original: t,
                      operations: widget.operations,
                    ),
                  ),
                );
                if (done == true && context.mounted) Navigator.pop(context);
              },
            ),
          ],
          if (!t.isCancelled && widget.ownerActions) ...[
            HxSection(s.confirmCancelTransaction),
            HxField(
              child: TextFormField(
                controller: _reason,
                decoration: InputDecoration(labelText: s.cancelReason),
              ),
            ),
            HxButton(
              kind: HxButtonKind.danger,
              label: s.confirmCancelTransaction,
              busy: _busy,
              onPressed: _cancel,
            ),
          ],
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
      showHxToast(context, AppStrings.of(context).cancelReason, error: true);
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      message: AppStrings.of(context).confirmCancelTransaction,
      confirmLabel: AppStrings.of(context).confirmAction,
      danger: true,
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

  void _showError(String message) => showHxToast(context, message, error: true);
}
