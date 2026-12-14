import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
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

  late bool _customUnit =
      widget.product != null &&
      !AppStrings.bn.unitChoices.contains(widget.product!.unit) &&
      !AppStrings.en.unitChoices.contains(widget.product!.unit);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = widget.product != null;
    if (!editing && _unit.text.isEmpty && !_customUnit) {
      _unit.text = s.unitChoices.first;
    }
    return Scaffold(
      appBar: AppBar(title: Text(editing ? s.productDetails : s.addNewProduct)),
      body: Form(
        key: _formKey,
        child: HxPage(
          children: [
            HxCard(
              divided: false,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
              children: [
                _field(
                  _name,
                  s.productName,
                  required: true,
                  hint: s.productNameHint,
                ),
                _field(_category, s.category, required: true),
                if (!editing) _field(_opening, s.quantityLabel, hint: '20'),
                Text(s.unit, style: Hx.subtitle),
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: _unit,
                  builder: (context, _) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final unit in s.unitChoices)
                        HxChip(
                          label: unit,
                          selected: !_customUnit && _unit.text == unit,
                          onTap: () => setState(() {
                            _customUnit = false;
                            _unit.text = unit;
                          }),
                        ),
                      HxChip(
                        label: s.other,
                        selected: _customUnit,
                        onTap: () => setState(() {
                          _customUnit = true;
                          _unit.clear();
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_customUnit) _field(_unit, s.unit, required: true),
                _field(_purchase, s.purchasePricePerUnit, money: true),
                _field(_selling, s.sellingPricePerUnit, money: true),
                ListenableBuilder(
                  listenable: Listenable.merge([_purchase, _selling]),
                  builder: (context, _) {
                    final buy = parseMoneyPaisa(_purchase.text);
                    final sell = parseMoneyPaisa(_selling.text);
                    if (buy == null || sell == null || sell > buy) {
                      return const SizedBox();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: HxNotice(
                        tone: HxTone.warning,
                        title: s.lossWarning,
                      ),
                    );
                  },
                ),
                _field(_minimum, s.minimumStock),
              ],
            ),
            HxFormActions(
              saveLabel: editing ? s.save : s.addProduct,
              busy: _busy,
              onSave: _save,
            ),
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
    String? hint,
  }) => HxField(
    child: TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: money ? '৳ ' : null,
      ),
      keyboardType: money || controller == _minimum || controller == _opening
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
            (parseQuantity(value ?? '') == null ||
                parseQuantity(value!)! < 0)) {
          return label;
        }
        return null;
      },
    ),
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
      if (!mounted) return;
      showHxToast(context, AppStrings.of(context).saved);
      Navigator.pop(context);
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
