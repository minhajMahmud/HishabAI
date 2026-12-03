import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-INV-03 — FR-INV-01, FR-INV-06. Stock is changed only by inventory movements.
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key, required this.operations, this.product});

  final MerchantOperationsController operations;
  final Product? product;

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name);
  late final _category = TextEditingController(text: widget.product?.category);
  late final _unit = TextEditingController(text: widget.product?.unit);
  late final _purchase = TextEditingController(
    text: widget.product == null
        ? ''
        : (widget.product!.purchasePricePaisa / 100).toStringAsFixed(2),
  );
  late final _selling = TextEditingController(
    text: widget.product == null
        ? ''
        : (widget.product!.sellingPricePaisa / 100).toStringAsFixed(2),
  );
  late final _minimum = TextEditingController(
    text: widget.product?.minimumStock.toString() ?? '',
  );
  final _opening = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _unit.dispose();
    _purchase.dispose();
    _selling.dispose();
    _minimum.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? s.addProduct : s.productDetails),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _field(_name, s.productName, required: true),
            _field(_category, s.category, required: true),
            _field(_unit, s.unit, required: true),
            _field(_purchase, s.purchasePrice, money: true),
            _field(_selling, s.sellingPrice, money: true),
            _field(_minimum, s.minimumStock),
            if (widget.product == null) _field(_opening, s.openingStock),
            const SizedBox(height: 8),
            AppButton(label: s.save, busy: _busy, onPressed: _save),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    bool money = false,
  }) => TextFormField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      prefixText: money ? '৳ ' : null,
    ),
    keyboardType: money || label == AppStrings.en.minimumStock
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    validator: (value) {
      if (required && (value?.trim().isEmpty ?? true)) return label;
      if (money && parseMoneyPaisa(value ?? '') == null) return label;
      if (!money &&
          controller == _minimum &&
          parseQuantity(value ?? '') == null) {
        return label;
      }
      if (!money &&
          controller == _opening &&
          (value?.trim().isNotEmpty ?? false) &&
          (parseQuantity(value ?? '') == null || parseQuantity(value!)! < 0)) {
        return label;
      }
      return null;
    },
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.operations.saveProduct(
        Product(
          id: widget.product?.id ?? '',
          name: _name.text.trim(),
          category: _category.text.trim(),
          unit: _unit.text.trim(),
          purchasePricePaisa: parseMoneyPaisa(_purchase.text)!,
          sellingPricePaisa: parseMoneyPaisa(_selling.text)!,
          minimumStock: parseQuantity(_minimum.text) ?? 0,
          stock: widget.product?.stock ?? 0,
          isActive: widget.product?.isActive ?? true,
          createdAt: widget.product?.createdAt,
        ),
        openingStock: widget.product == null
            ? parseQuantity(_opening.text) ?? 0
            : 0,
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

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}
