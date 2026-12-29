import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../providers/merchant_operations_controller.dart';

/// SCR-TRANS-03 — FR-TRANS-03, NFR-06.5. No financial record is written before Confirm.
class TransactionConfirmationScreen extends StatefulWidget {
  const TransactionConfirmationScreen({
    super.key,
    required this.draft,
    required this.operations,
    this.beforeSave,
  });

  final TransactionDraft draft;
  final MerchantOperationsController operations;

  /// Runs after the merchant confirms, before the local save; throwing stops the save (e.g. invoice refused).
  final Future<void> Function()? beforeSave;

  @override
  State<TransactionConfirmationScreen> createState() =>
      _TransactionConfirmationScreenState();
}

class _TransactionConfirmationScreenState
    extends State<TransactionConfirmationScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final customerMatches = widget.operations.customers.where(
      (item) => item.id == widget.draft.customerId,
    );
    final supplierMatches = widget.operations.suppliers.where(
      (item) => item.id == widget.draft.supplierId,
    );
    final Customer? customer = customerMatches.isEmpty
        ? null
        : customerMatches.first;
    final Supplier? supplier = supplierMatches.isEmpty
        ? null
        : supplierMatches.first;
    final partyName = customer?.name ?? supplier?.name ?? s.walkInSale;
    final kindLabel = switch (widget.draft.kind) {
      TransactionKind.sale => s.sale,
      TransactionKind.purchase => s.purchase,
      TransactionKind.expense => s.expense,
      TransactionKind.saleReturn => s.saleReturn,
      TransactionKind.purchaseReturn => s.purchaseReturn,
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.confirmTransaction)),
      body: HxPage(
        children: [
          HxHeroCard(
            label: kindLabel,
            value: formatMoney(widget.draft.totalPaisa),
            left: '${s.cashPaid} ${formatMoney(widget.draft.paidPaisa)}',
            right: '${s.due} ${formatMoney(widget.draft.duePaisa)}',
          ),
          Hx.gap,
          HxCard(
            children: [
              if (widget.draft.kind != TransactionKind.expense)
                HxKeyValue(
                  widget.draft.kind == TransactionKind.sale
                      ? s.customer
                      : s.supplier,
                  partyName,
                ),
              if (widget.draft.hasAdjustments) ...[
                HxKeyValue(
                  s.itemsTotal,
                  formatMoney(widget.draft.itemsTotalPaisa),
                ),
                if (widget.draft.discountPaisa > 0)
                  HxKeyValue(
                    s.discount,
                    '− ${formatMoney(widget.draft.discountPaisa)}',
                  ),
                if (widget.draft.taxPaisa > 0)
                  HxKeyValue(s.vatTax, formatMoney(widget.draft.taxPaisa)),
                if (widget.draft.chargesPaisa > 0)
                  HxKeyValue(
                    s.otherCharges,
                    formatMoney(widget.draft.chargesPaisa),
                  ),
              ],
              HxKeyValue(s.total, formatMoney(widget.draft.totalPaisa)),
              HxKeyValue(s.paid, formatMoney(widget.draft.paidPaisa)),
              HxKeyValue(
                s.paymentMethod,
                s.paymentMethodLabel(widget.draft.paymentMethod),
              ),
              HxKeyValue(
                s.due,
                formatMoney(widget.draft.duePaisa),
                valueColor: widget.draft.duePaisa > 0
                    ? AppColors.due
                    : AppColors.success,
              ),
              if (widget.draft.note.isNotEmpty)
                HxKeyValue(s.noteOptional, widget.draft.note),
            ],
          ),
          HxFormActions(
            saveLabel: s.saveTransaction,
            busy: _busy,
            onSave: _confirm,
            cancelLabel: s.fixYourself,
          ),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.beforeSave?.call();
      await widget.operations.createTransaction(widget.draft);
      if (mounted) {
        showHxToast(context, AppStrings.of(context).transactionSaved);
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } on ApiException catch (error) {
      if (mounted) _showError(AppStrings.of(context).error(error.errorId));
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
