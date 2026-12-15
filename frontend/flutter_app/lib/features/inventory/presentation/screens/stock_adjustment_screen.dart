import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

enum _Mode { add, remove, count }

/// SCR-INV-05 — FR-INV-05. Adds, removes or recounts sellable stock as one signed inventory movement.
class StockAdjustmentScreen extends StatefulWidget {
  const StockAdjustmentScreen({
    super.key,
    required this.product,
    required this.operations,
    this.stock,
  });

  final Product product;
  final MerchantOperationsController operations;

  /// Uploads the adjustment right away when a server is available; null leaves it for the next sync.
  final StockAccess? stock;

  @override
  State<StockAdjustmentScreen> createState() => _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends State<StockAdjustmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  _Mode _mode = _Mode.count;
  String? _reason;
  bool _busy = false;

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  Product get _product =>
      widget.operations.products
          .where((p) => p.id == widget.product.id)
          .firstOrNull ??
      widget.product;

  /// Stock once saved; null while the quantity is not a number.
  double? get _after {
    final quantity = parseQuantity(_quantity.text);
    if (quantity == null) return null;
    final result = switch (_mode) {
      _Mode.add => _product.stock + quantity,
      _Mode.remove => _product.stock - quantity,
      _Mode.count => quantity,
    };
    return (result * 1000).round() / 1000;
  }

  String? _quantityError(AppStrings s) {
    final after = _after;
    if (after == null) return s.error('ERR-INV-013');
    if (after < 0) return s.error('ERR-INV-015');
    if (after == _product.stock) return s.sameStock;
    return null;
  }

  String _change(double after) {
    final change = ((after - _product.stock) * 1000).round() / 1000;
    return '${formatQuantity(_product.stock)} → ${formatQuantity(after)} ${_product.unit} (${change > 0 ? '+' : ''}${formatQuantity(change)})';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final reasons = {
      'damaged': s.damaged,
      'expired': s.expired,
      'lost': s.lost,
      'count': s.countCorrection,
      'other': s.other,
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.adjustStock)),
      body: ListenableBuilder(
        // Synced sales change the starting stock while the form is open.
        listenable: Listenable.merge([widget.operations, _quantity]),
        builder: (context, _) {
          final after = _after;
          return Form(
            key: _formKey,
            child: HxPage(
              spacing: 14,
              children: [
                HxCard(
                  children: [
                    HxRow(
                      leading: HxAvatar(
                        _product.name,
                        emoji: productEmoji(_product.name, _product.category),
                      ),
                      title: _product.name,
                      subtitle:
                          '${s.currentStock}: ${formatQuantity(_product.stock)} ${_product.unit}',
                    ),
                  ],
                ),
                HxSegments<_Mode>(
                  options: [
                    (_Mode.count, s.setStock),
                    (_Mode.add, s.addStock),
                    (_Mode.remove, s.removeStock),
                  ],
                  selected: _mode,
                  onSelected: (mode) => setState(() => _mode = mode),
                ),
                TextFormField(
                  controller: _quantity,
                  decoration: InputDecoration(
                    labelText: _mode == _Mode.count
                        ? s.countedQuantity
                        : s.quantityLabel,
                    suffixText: _product.unit,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (_) => _quantityError(s),
                ),
                HxCard(
                  children: [
                    HxKeyValue(
                      s.stockAfter,
                      after == null ? '—' : _change(after),
                      valueColor: after != null && after < 0
                          ? AppColors.due
                          : null,
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  initialValue: _reason,
                  decoration: InputDecoration(labelText: s.adjustmentReason),
                  items: reasons.entries
                      .map(
                        (entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _reason = value),
                  validator: (value) =>
                      value == null ? s.error('ERR-INV-014') : null,
                ),
                if (_reason == 'damaged' && widget.stock != null)
                  HxNotice(tone: HxTone.info, title: s.adjustHint),
                TextFormField(
                  controller: _note,
                  decoration: InputDecoration(labelText: s.noteOptional),
                ),
                HxButton(
                  kind: HxButtonKind.filled,
                  label: s.save,
                  busy: _busy,
                  onPressed: _save,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);
    final (before, after) = (_product.stock, _after!);
    final confirmed = await showConfirmDialog(
      context,
      title: s.adjustStock,
      message: '${_product.name}: ${_change(after)}',
      confirmLabel: s.save,
    );
    if (!confirmed || !mounted) return;
    // The stock moved while the dialog was open: what was confirmed is no longer what would be saved.
    if (_product.stock != before) {
      showHxToast(context, s.stockMovedMeanwhile, error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.operations.adjustStock(
        widget.product.id,
        actualStock: after,
        reason: _reason!,
        note: _note.text.trim(),
      );
      // Saved on this device either way; a failed upload stays in the queue and shows on the sync screen.
      if (widget.stock case final stock?) unawaited(stock.sync());
      if (!mounted) return;
      showHxToast(context, s.saved);
      Navigator.pop(context);
    } on ArgumentError catch (error) {
      _showError(error.message.toString());
    } on StateError {
      _showError(s.error('ERR-INV-016'));
    } on Exception catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (mounted) showHxToast(context, message, error: true);
  }
}
