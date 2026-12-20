import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../shared/models/merchant_records.dart';
import '../widgets/product_row.dart';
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
                  subtitle: '${s.currentStock}: ${widget.product.stock}',
                ),
              ],
            ),
            TextFormField(
              controller: _count,
              decoration: InputDecoration(
                labelText: widget.restock ? s.quantityToAdd : s.currentStock,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final count = parseQuantity(value ?? '');
                if (widget.restock) {
                  return count == null || count <= 0 ? s.quantityToAdd : null;
                }
                return count == null || count < 0 ? s.currentStock : null;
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
            ? widget.product.stock + parseQuantity(_count.text)!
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
