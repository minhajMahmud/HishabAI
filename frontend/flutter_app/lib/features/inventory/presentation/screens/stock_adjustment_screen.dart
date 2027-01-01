import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../shared/models/merchant_records.dart';
import '../widgets/product_row.dart';
import '../../../transactions/presentation/widgets/product_picker_sheet.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-INV-05 — FR-INV-05. Records the physical count as a signed inventory movement.
class StockAdjustmentScreen extends StatefulWidget {
  const StockAdjustmentScreen({
    super.key,
    required this.product,
    required this.operations,
    this.restock = false,
  });

  final Product product;
  final MerchantOperationsController operations;

  /// "স্টক যোগ করুন": the field takes the quantity that arrived, added to the current stock.
  final bool restock;

  @override
  State<StockAdjustmentScreen> createState() => _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends State<StockAdjustmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _count = TextEditingController();
  final _note = TextEditingController();
  late String? _reason = widget.restock ? 'restock' : null;

  /// Unit the arrived quantity is typed in (বস্তা, কেজি, পিস); stock is kept in the product's own unit.
  late String _unit = widget.product.unit;

  double get _factor => unitFactor(widget.product, _unit) ?? 1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.restock) _count.text = widget.product.stock.toString();
  }

  @override
  void dispose() {
    _count.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final reasons = {
      'restock': s.restockReason,
      'damaged': s.damaged,
      'expired': s.expired,
      'lost': s.lost,
      'count': s.countCorrection,
      'other': s.other,
    };
    return Scaffold(
      appBar: AppBar(title: Text(widget.restock ? s.addStock : s.adjustStock)),
      body: Form(
        key: _formKey,
        child: HxPage(
          spacing: 14,
          children: [
            HxCard(
              children: [
                HxRow(
                  leading: ProductThumb(widget.product, size: 44),
                  title: widget.product.name,
                  subtitle:
                      '${s.currentStock}: ${stockText(s, widget.product, widget.product.stock)}',
                ),
              ],
            ),
            if (widget.restock &&
                unitChoicesFor(widget.product, purchase: true).length > 1)
              DropdownButtonFormField<String>(
                initialValue: _unit,
                decoration: InputDecoration(labelText: s.unit),
                items: [
                  for (final u in unitChoicesFor(widget.product, purchase: true))
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: (u) => setState(() => _unit = u ?? _unit),
              ),
            TextFormField(
              controller: _count,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: widget.restock ? s.quantityToAdd : s.currentStock,
                suffixText: widget.restock ? _unit : widget.product.unit,
                // What the stock becomes, in the product's unit: "যোগের পর: ৫০ কেজি".
                helperText: switch (parseQuantity(_count.text)) {
                  final q? when widget.restock && q > 0 => s.stockAfterAdding(
                    stockText(
                      s,
                      widget.product,
                      widget.product.stock + q * _factor,
                    ),
                  ),
                  // Counted total, so show what it does to the stock: "পরিবর্তন: +১০ পিস".
                  final q? when !widget.restock &&
                      q >= 0 &&
                      q != widget.product.stock =>
                    s.stockChangeBy(
                      '${q > widget.product.stock ? '+' : ''}${stockText(s, widget.product, q - widget.product.stock)}',
                    ),
                  _ => null,
                },
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final count = parseQuantity(value ?? '');
                if (widget.restock) {
                  return count == null || count <= 0 ? s.quantityToAdd : null;
                }
                if (count == null || count < 0) return s.currentStock;
                return count == widget.product.stock ? s.stockUnchanged : null;
              },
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
              validator: (value) => value == null ? s.adjustmentReason : null,
            ),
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
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final confirmed = await showConfirmDialog(
      context,
      message: widget.restock
          ? AppStrings.of(context).addStock
          : AppStrings.of(context).adjustStock,
      confirmLabel: AppStrings.of(context).save,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.operations.adjustStock(
        widget.product.id,
        actualStock: widget.restock
            ? widget.product.stock + parseQuantity(_count.text)! * _factor
            : parseQuantity(_count.text)!,
        reason: _reason!,
        note: _note.text.trim(),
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
