import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../widgets/product_row.dart';

/// Same rule as the backend (ERR-INV-017): a refused photo would leave the product stuck in the upload queue.
bool isProductPhoto(Uint8List bytes) {
  bool at(int offset, List<int> magic) =>
      bytes.length >= offset + magic.length &&
      [for (final (i, b) in magic.indexed) bytes[offset + i] == b]
          .every((same) => same);
  return bytes.length <= 300 * 1024 &&
      (at(0, [0xFF, 0xD8, 0xFF]) ||
          at(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) ||
          (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)));
}

/// SCR-INV-03 — FR-INV-01, FR-INV-06. Stock is changed only by inventory movements.
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({
    super.key,
    required this.operations,
    this.product,
    this.pickImage,
  });

  final MerchantOperationsController operations;
  final Product? product;

  /// Replaces the device's picker in tests.
  final Future<XFile?> Function(ImageSource source)? pickImage;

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
        : moneyInput(widget.product!.purchasePricePaisa),
  );
  late final _selling = TextEditingController(
    text: widget.product == null
        ? ''
        : moneyInput(widget.product!.sellingPricePaisa),
  );
  late final _minimum = TextEditingController(
    text: widget.product == null
        ? ''
        : formatQuantity(widget.product!.minimumStock),
  );
  final _opening = TextEditingController();
  late String? _supplierId = widget.product?.supplierId;
  late String? _imageId = widget.product?.imageId;
  late Uint8List? _photo = widget.product?.image;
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
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive || item.id == _supplierId)
        .toList();
    final categories = {
      for (final p in widget.operations.products)
        if (p.isActive) p.category,
    };
    final category = HxLabeled(
      s.category,
      child: _field(
        _category,
        s.category,
        required: true,
        hint: s.categoryHint,
        suffix: categories.isEmpty
            ? null
            : PopupMenuButton<String>(
                tooltip: s.chooseCategory,
                icon: const Icon(Icons.keyboard_arrow_down),
                onSelected: (value) => _category.text = value,
                itemBuilder: (_) => [
                  for (final name in categories)
                    PopupMenuItem(value: name, child: Text(name)),
                ],
              ),
      ),
    );
    return Scaffold(
      appBar: HxAppBar(editing ? s.productDetails : s.addNewProduct),
      body: Form(
        key: _formKey,
        child: HxPage(
          children: [
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(14),
              children: [
                Row(
                  children: [
                    Stack(
                      children: [
                        ListenableBuilder(
                          listenable: _name,
                          builder: (context, _) => ProductThumb(
                            Product(
                              name: _name.text,
                              category: _category.text,
                              unit: '',
                              purchasePricePaisa: 0,
                              sellingPricePaisa: 0,
                              minimumStock: 0,
                              image: _photo,
                            ),
                            size: 136,
                          ),
                        ),
                        if (_imageId != null)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: IconButton.filled(
                              tooltip: s.removePhoto,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.text,
                              ),
                              iconSize: 20,
                              onPressed: () => setState(() {
                                _imageId = null;
                                _photo = null;
                              }),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Text(
                            s.productPhoto,
                            style: Hx.section.copyWith(fontSize: 17),
                          ),
                          HxButton(
                            height: 44,
                            icon: Icons.photo_camera_outlined,
                            label: s.takePhoto,
                            onPressed: () => _pick(ImageSource.camera),
                          ),
                          HxButton(
                            height: 44,
                            icon: Icons.image_outlined,
                            label: s.fromGallery,
                            onPressed: () => _pick(ImageSource.gallery),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Hx.gap,
            HxCard(
              divided: false,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
              children: [
                HxLabeled(
                  s.productName,
                  child: _field(
                    _name,
                    s.productName,
                    required: true,
                    hint: s.productNameHint,
                  ),
                ),
                if (editing)
                  category
                else
                  HxPair(
                    category,
                    HxLabeled(
                      s.quantityLabel,
                      child: _field(_opening, s.quantityLabel, hint: '20'),
                    ),
                  ),
                Text(s.unit, style: Hx.section),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final unit in s.unitChoices)
                      HxChip(
                        label: unit,
                        color: AppColors.primaryLight,
                        selected: !_customUnit && _unit.text == unit,
                        onTap: () => setState(() {
                          _customUnit = false;
                          _unit.text = unit;
                        }),
                      ),
                    HxChip(
                      label: s.other,
                      color: AppColors.primaryLight,
                      selected: _customUnit,
                      onTap: () => setState(() {
                        _customUnit = true;
                        _unit.clear();
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_customUnit) _field(_unit, s.unit, required: true),
                ListenableBuilder(
                  listenable: _unit,
                  builder: (context, _) {
                    final unit = _unit.text.trim().isEmpty
                        ? s.unit
                        : _unit.text.trim();
                    final buy = s.purchasePricePer(unit);
                    final sell = s.sellingPricePer(unit);
                    return HxPair(
                      HxLabeled(
                        buy,
                        child: _field(_purchase, buy, money: true),
                      ),
                      HxLabeled(
                        sell,
                        child: _field(_selling, sell, money: true),
                      ),
                    );
                  },
                ),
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
                if (suppliers.isNotEmpty)
                  HxLabeled(
                    s.supplier,
                    child: HxField(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: suppliers.any((x) => x.id == _supplierId)
                            ? _supplierId
                            : null,
                        decoration: hxInput(hint: s.selectSupplier),
                        items: [
                          DropdownMenuItem(child: Text(s.noSupplier)),
                          for (final supplier in suppliers)
                            DropdownMenuItem(
                              value: supplier.id,
                              child: Text(
                                supplier.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) => _supplierId = value,
                      ),
                    ),
                  ),
                HxLabeled(
                  s.minimumStock,
                  child: _field(_minimum, s.minimumStock, hint: '0'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            HxButton(
              kind: HxButtonKind.filled,
              height: 54,
              icon: editing ? Icons.check : Icons.add,
              label: editing ? s.save : s.addProduct,
              busy: _busy,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  /// [error] is shown under the field when its value is missing or wrong.
  Widget _field(
    TextEditingController controller,
    String error, {
    bool required = false,
    bool money = false,
    String? hint,
    Widget? suffix,
  }) => HxField(
    child: TextFormField(
      controller: controller,
      decoration: hxInput(
        hint: hint ?? (money ? '0.00' : null),
        money: money,
        suffix: suffix,
      ),
      keyboardType: money || controller == _minimum || controller == _opening
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return error;
        if (money && parseMoneyPaisa(text) == null) return error;
        if ((controller == _minimum || controller == _opening) &&
            text.isNotEmpty &&
            parseQuantity(text) == null) {
          return error;
        }
        return null;
      },
    ),
  );

  Future<void> _pick(ImageSource source) async {
    final s = AppStrings.of(context);
    try {
      final file =
          await (widget.pickImage?.call(source) ??
              ImagePicker().pickImage(
                source: source,
                maxWidth: 480,
                maxHeight: 480,
                imageQuality: 75,
              ));
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (!isProductPhoto(bytes)) return _showError(s.error('ERR-INV-017'));
      setState(() {
        _photo = bytes;
        _imageId = newClientId();
      });
    } on Exception {
      // Camera refused or missing: the product can still be saved without a photo.
      if (mounted) _showError(s.scanProductPhotoError);
    }
  }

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
          supplierId: _supplierId,
          imageId: _imageId,
          image: _photo,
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
