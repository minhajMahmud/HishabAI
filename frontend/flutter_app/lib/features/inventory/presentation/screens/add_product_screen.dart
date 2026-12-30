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
import '../widgets/unit_config_editor.dart';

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

/// Full product name from its base and variant: "মিনিকেট চাল", or the base alone.
String productNameOf(String base, String variant) {
  final b = base.trim(), v = variant.trim();
  if (v.isEmpty) return b;
  if (b.isEmpty) return v;
  return '$v $b';
}

/// SCR-INV-03 — FR-INV-01, FR-INV-06. Stock is changed only by inventory movements.
/// A product is a base ("চাল") plus an optional variant ("মিনিকেট"); its name is built from both.
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({
    super.key,
    required this.operations,
    this.product,
    this.variantOf,
    this.pickImage,
  });

  final MerchantOperationsController operations;
  final Product? product;

  /// Adds a new variant next to this product: its category, base, unit, pack and supplier are copied.
  final Product? variantOf;

  /// Replaces the device's picker in tests.
  final Future<XFile?> Function(ImageSource source)? pickImage;

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Product? _p = widget.product;
  late final Product? _template = widget.product ?? widget.variantOf;
  late final _category = TextEditingController(text: _template?.category);
  // An older product without a base keeps its full name as the base, so its name does not change.
  late final _base = TextEditingController(
    text: _template == null
        ? ''
        : (_template.baseName.isEmpty ? _template.name : _template.baseName),
  );
  late final _variant = TextEditingController(text: _p?.variant);
  late final _brand = TextEditingController(text: _p?.brand);
  late final _unit = TextEditingController(text: _template?.unit);
  late final _packQuantity = TextEditingController(
    text: (_template?.hasPack ?? false)
        ? formatQuantity(_template!.packQuantity)
        : '',
  );
  late final _packPrice = TextEditingController(
    text: (_p?.packSellingPricePaisa ?? 0) > 0
        ? moneyInput(_p!.packSellingPricePaisa)
        : '',
  );
  late UnitConfig _units = _template?.unitConfig ?? const UnitConfig();
  late String _packUnit = (_template?.hasPack ?? false)
      ? _template!.packUnit
      : '';
  late final _purchase = TextEditingController(
    text: _p == null ? '' : moneyInput(_p.purchasePricePaisa),
  );
  late final _selling = TextEditingController(
    text: _p == null ? '' : moneyInput(_p.sellingPricePaisa),
  );
  late final _minimum = TextEditingController(
    text: _p == null ? '' : formatQuantity(_p.minimumStock),
  );
  final _opening = TextEditingController();
  // New product only: closed sacks per size in the opening stock; [_opening] is then the loose part.
  final _openingPacks = <String, TextEditingController>{};
  late String? _supplierId = _template?.supplierId;
  late String? _imageId = _p?.imageId;
  late Uint8List? _photo = _p?.image;
  bool _another = false;
  bool _busy = false;

  late bool _customUnit =
      _template != null &&
      !AppStrings.bn.unitChoices.contains(_template.unit) &&
      !AppStrings.en.unitChoices.contains(_template.unit);

  @override
  void dispose() {
    for (final c in [
      _category,
      _base,
      _variant,
      _brand,
      _unit,
      _packQuantity,
      _packPrice,
      _purchase,
      _selling,
      _minimum,
      _opening,
    ]) {
      c.dispose();
    }
    for (final c in _openingPacks.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = _p != null;
    if (!editing && _unit.text.isEmpty && !_customUnit) {
      _unit.text = s.unitChoices[1 % s.unitChoices.length];
    }
    final active = widget.operations.products.where((p) => p.isActive);
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive || item.id == _supplierId)
        .toList();
    final categories = {for (final p in active) p.category}.toList()..sort();
    final bases = {for (final p in active) p.group}.toList()..sort();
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
                _photoRow(s),
                const SizedBox(height: 16),
                HxLabeled(
                  s.category,
                  child: _field(
                    _category,
                    s.category,
                    required: true,
                    hint: s.categoryHint,
                    suffix: _menu(s.chooseCategory, categories, _category),
                  ),
                ),
                Hx.gap,
                HxLabeled(
                  s.baseProduct,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _field(
                          _base,
                          s.baseProduct,
                          required: true,
                          hint: s.baseProductHint,
                          suffix: _menu(s.baseProduct, bases, _base),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: _sideButton(s.newBaseProduct, () {
                          _base.clear();
                          _variant.clear();
                        }),
                      ),
                    ],
                  ),
                ),
                Hx.gap,
                HxLabeled(
                  s.variantField,
                  child: _field(_variant, s.variantField, hint: s.variantHint),
                ),
                Hx.gap,
                HxPair(
                  HxLabeled(
                    s.brandOptional,
                    child: _field(_brand, s.brandOptional, hint: s.brandHint),
                  ),
                  HxLabeled(s.packSizeOptional, child: _packUnitPicker(s)),
                ),
                if (_packUnit.isNotEmpty) ...[
                  Hx.gap,
                  ListenableBuilder(
                    listenable: _unit,
                    builder: (context, _) => HxLabeled(
                      '$_packUnit: ${s.packHowMany(_unitLabel(s))}',
                      child: _field(
                        _packQuantity,
                        s.packHowMany(_unitLabel(s)),
                        required: true,
                        quantity: true,
                        hint: s.packHowMany(_unitLabel(s)),
                      ),
                    ),
                  ),
                  Hx.gap,
                  HxLabeled(
                    s.packSellingPrice(_packUnit),
                    child: HxField(
                      child: TextFormField(
                        controller: _packPrice,
                        decoration: hxInput(hint: '0.00', money: true),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        // Empty = price per pack is pack size x unit price.
                        validator: (value) =>
                            (value ?? '').trim().isEmpty ||
                                (parseMoneyPaisa(value!) ?? 0) > 0
                            ? null
                            : s.packSellingPrice(_packUnit),
                      ),
                    ),
                  ),
                ],
                Hx.gap,
                UnitConfigEditor(
                  initial: _units,
                  baseUnit: () => _unit.text.trim(),
                  packUnit: () => _packUnit,
                  onChanged: (config) => setState(() => _units = config),
                ),
                Hx.gap,
                if (!editing)
                  for (final (name, label, _) in _packSizes(s)) ...[
                    HxLabeled(
                      s.closedPacksOf(label),
                      child: _field(
                        _openingPacks.putIfAbsent(
                          name,
                          TextEditingController.new,
                        ),
                        s.closedPacksOf(label),
                        quantity: true,
                        hint: '0',
                      ),
                    ),
                    Hx.gap,
                  ],
                HxPair(
                  HxLabeled(
                    _packSizes(s).isEmpty || editing
                        ? s.quantityLabel
                        : s.looseStockLabel,
                    child: editing
                        ? _readOnly('${formatQuantity(_p.stock)} ${_p.unit}')
                        : _field(_opening, s.quantityLabel, hint: '0'),
                  ),
                  HxLabeled(s.unit, child: _unitPicker(s)),
                ),
                if (!editing && _packSizes(s).isNotEmpty)
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      _opening,
                      ..._openingPacks.values,
                    ]),
                    builder: (context, _) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        s.totalStockIs(
                          '${formatQuantity(_openingTotal(s))} ${_unitLabel(s)}',
                        ),
                        style: const TextStyle(color: AppColors.primary),
                      ),
                    ),
                  ),
                if (_customUnit) ...[
                  const SizedBox(height: 10),
                  _field(_unit, s.unit, required: true),
                ],
                Hx.gap,
                ListenableBuilder(
                  listenable: _unit,
                  builder: (context, _) => HxPair(
                    HxLabeled(
                      s.buyPriceSlash(_unitLabel(s)),
                      child: _field(_purchase, s.purchasePrice, money: true),
                    ),
                    HxLabeled(
                      s.sellPriceSlash(_unitLabel(s)),
                      child: _field(_selling, s.sellingPrice, money: true),
                    ),
                  ),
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
                      padding: const EdgeInsets.only(top: 10),
                      child: HxNotice(
                        tone: HxTone.warning,
                        title: s.lossWarning,
                      ),
                    );
                  },
                ),
                if (suppliers.isNotEmpty) ...[
                  Hx.gap,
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
                ],
                Hx.gap,
                HxLabeled(
                  s.minimumStock,
                  child: _field(
                    _minimum,
                    s.minimumStock,
                    hint: '0',
                    quantity: true,
                  ),
                ),
                if (!editing)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _another,
                    title: Text(s.addAnotherVariant, style: Hx.body),
                    onChanged: (value) =>
                        setState(() => _another = value ?? false),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            HxButton(
              kind: HxButtonKind.filled,
              height: 54,
              icon: editing ? Icons.check : Icons.add,
              label: editing ? s.save : s.saveProductAction,
              busy: _busy,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  String _unitLabel(AppStrings s) =>
      _unit.text.trim().isEmpty ? s.unit : _unit.text.trim();

  Widget _photoRow(AppStrings s) => Row(
    children: [
      Stack(
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([_base, _variant]),
            builder: (context, _) => ProductThumb(
              Product(
                name: productNameOf(_base.text, _variant.text),
                category: _category.text,
                unit: '',
                purchasePricePaisa: 0,
                sellingPricePaisa: 0,
                minimumStock: 0,
                image: _photo,
              ),
              size: 128,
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
            Text(s.productPhoto, style: Hx.section.copyWith(fontSize: 17)),
            HxButton(
              height: 48,
              icon: Icons.photo_camera_outlined,
              label: s.takePhoto,
              onPressed: () => _pick(ImageSource.camera),
            ),
            HxButton(
              height: 48,
              icon: Icons.image_outlined,
              label: s.fromGallery,
              onPressed: () => _pick(ImageSource.gallery),
            ),
          ],
        ),
      ),
    ],
  );

  /// Pick-from-list arrow inside a text field; typing a new value still works.
  Widget? _menu(
    String tooltip,
    List<String> values,
    TextEditingController target,
  ) => values.isEmpty
      ? null
      : PopupMenuButton<String>(
          tooltip: tooltip,
          icon: const Icon(Icons.keyboard_arrow_down),
          onSelected: (value) => setState(() => target.text = value),
          itemBuilder: (_) => [
            for (final value in values)
              PopupMenuItem(value: value, child: Text(value)),
          ],
        );

  Widget _sideButton(String label, VoidCallback onTap) => SizedBox(
    height: 52,
    child: HxButton(
      height: 52,
      icon: Icons.add,
      label: label,
      onPressed: onTap,
    ),
  );

  Widget _readOnly(String text) => InputDecorator(
    decoration: hxInput(),
    child: Text(text, style: Hx.body.copyWith(color: AppColors.text)),
  );

  Widget _unitPicker(AppStrings s) => HxField(
    child: DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _customUnit ? '' : _unit.text,
      decoration: hxInput(),
      items: [
        for (final unit in s.unitChoices)
          DropdownMenuItem(value: unit, child: Text(unit)),
        DropdownMenuItem(value: '', child: Text(s.other)),
      ],
      onChanged: (value) => setState(() {
        _customUnit = value == null || value.isEmpty;
        _unit.text = _customUnit ? '' : value!;
      }),
    ),
  );

  Widget _packUnitPicker(AppStrings s) => HxField(
    child: DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: s.packUnitChoices.contains(_packUnit) || _packUnit.isEmpty
          ? _packUnit
          : null,
      decoration: hxInput(),
      items: [
        DropdownMenuItem(value: '', child: Text(s.noPack)),
        for (final pack in s.packUnitChoices)
          DropdownMenuItem(value: pack, child: Text(pack)),
      ],
      onChanged: (value) => setState(() => _packUnit = value ?? ''),
    ),
  );

  /// [error] is shown under the field when its value is missing or wrong.
  Widget _field(
    TextEditingController controller,
    String error, {
    bool required = false,
    bool money = false,
    bool quantity = false,
    String? hint,
    Widget? suffix,
  }) {
    final number = money || quantity || controller == _opening;
    return HxField(
      child: TextFormField(
        controller: controller,
        decoration: hxInput(
          hint: hint ?? (money ? '0.00' : null),
          money: money,
          suffix: suffix,
        ),
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        validator: (value) {
          final text = value?.trim() ?? '';
          if (required && text.isEmpty) return error;
          if (money && parseMoneyPaisa(text) == null) return error;
          if (number && !money && text.isNotEmpty) {
            final parsed = parseQuantity(text);
            if (parsed == null ||
                (controller == _packQuantity && parsed <= 0)) {
              return error;
            }
          }
          return null;
        },
      ),
    );
  }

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

  /// Sack sizes whose closed count is kept: (name, label, size). The pack first, then sealed units.
  List<(String, String, double)> _packSizes(AppStrings s) {
    final pack = parseQuantity(_packQuantity.text) ?? 0;
    return [
      if (_packUnit.isNotEmpty && pack > 0) (_packUnit, _packUnit, pack),
      for (final u in _units.units)
        if (u.sealed && u.active && u.factor > 0)
          (u.name, u.label(s.isBn), u.factor),
    ];
  }

  /// Loose + every closed sack x its size.
  double _openingTotal(AppStrings s) {
    var total = parseQuantity(_opening.text) ?? 0;
    for (final (name, _, size) in _packSizes(s)) {
      total +=
          (parseQuantity(_openingPacks[name]?.text ?? '') ?? 0).floorToDouble() *
          size;
    }
    return total;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);
    setState(() => _busy = true);
    final base = _base.text.trim(), variant = _variant.text.trim();
    final pack = parseQuantity(_packQuantity.text) ?? 0;
    try {
      await widget.operations.saveProduct(
        Product(
          id: _p?.id ?? '',
          name: productNameOf(base, variant),
          category: _category.text.trim(),
          unit: _unit.text.trim(),
          purchasePricePaisa: parseMoneyPaisa(_purchase.text)!,
          sellingPricePaisa: parseMoneyPaisa(_selling.text)!,
          minimumStock: parseQuantity(_minimum.text) ?? 0,
          stock: _p?.stock ?? 0,
          isActive: _p?.isActive ?? true,
          createdAt: _p?.createdAt,
          supplierId: _supplierId,
          imageId: _imageId,
          image: _photo,
          // A product without a variant is its own group: no base is stored for it.
          baseName: variant.isEmpty ? '' : base,
          variant: variant,
          brand: _brand.text.trim(),
          packUnit: pack > 0 ? _packUnit : '',
          packQuantity: _packUnit.isEmpty ? 0 : pack,
          packSellingPricePaisa: _packUnit.isEmpty
              ? 0
              : parseMoneyPaisa(_packPrice.text) ?? 0,
          unitConfig: _units,
        ),
        openingStock: _p == null ? _openingTotal(s) : 0,
        openingPacks: _p == null
            ? {
                for (final (name, _, _) in _packSizes(s))
                  if ((parseQuantity(_openingPacks[name]?.text ?? '') ?? 0)
                      case final n when n > 0)
                    name: n.floorToDouble(),
              }
            : const {},
      );
      if (!mounted) return;
      showHxToast(context, s.saved);
      if (_another) {
        // Same base, category, unit, pack and supplier; a fresh variant with its own photo and prices.
        setState(() {
          for (final c in [
            _variant,
            _brand,
            _opening,
            _purchase,
            _selling,
            ..._openingPacks.values,
          ]) {
            c.clear();
          }
          _photo = null;
          _imageId = null;
        });
        return;
      }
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
