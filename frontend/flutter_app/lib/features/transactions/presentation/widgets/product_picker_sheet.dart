import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../inventory/presentation/screens/add_product_screen.dart';
import '../../../inventory/presentation/widgets/product_group_card.dart';
import '../../../inventory/presentation/widgets/product_row.dart';
import '../providers/merchant_operations_controller.dart';

/// One product on a bill. Quantity and price are typed in [unit], which is the stock unit or the
/// product's pack (বস্তা); what is saved is always in the stock unit (2 বস্তা × 25 = 50 কেজি).
/// Spoken/typed unit names (Bangla or English) to one code.
const _unitCodes = {
  'কেজি': 'kg',
  'kg': 'kg',
  'গ্রাম': 'g',
  'g': 'g',
  'gram': 'g',
  'লিটার': 'litre',
  'litre': 'litre',
  'liter': 'litre',
  'l': 'litre',
  'মিলি': 'ml',
  'ml': 'ml',
  'পিস': 'piece',
  'piece': 'piece',
  'pcs': 'piece',
  'টি': 'piece',
  'টা': 'piece',
  'ডজন': 'dozen',
  'dozen': 'dozen',
  'হালি': 'hali',
  'hali': 'hali',
  'বস্তা': 'sack',
  'sack': 'sack',
  'বোতল': 'bottle',
  'bottle': 'bottle',
  'প্যাকেট': 'packet',
  'packet': 'packet',
  'বক্স': 'box',
  'box': 'box',
  'ক্যান': 'can',
  'can': 'can',
  'জার': 'jar',
  'jar': 'jar',
};
const bnUnitLabels = {
  'kg': 'কেজি',
  'g': 'গ্রাম',
  'litre': 'লিটার',
  'ml': 'মিলি',
  'piece': 'পিস',
  'dozen': 'ডজন',
  'hali': 'হালি',
  'sack': 'বস্তা',
  'bottle': 'বোতল',
  'packet': 'প্যাকেট',
  'box': 'বক্স',
  'can': 'ক্যান',
  'jar': 'জার',
};
// Units that convert by a fixed rate: (base, how many base units in one).
const _measures = {
  'kg': ('kg', 1.0),
  'g': ('kg', 0.001),
  'litre': ('litre', 1.0),
  'ml': ('litre', 0.001),
  'piece': ('piece', 1.0),
  'dozen': ('piece', 12.0),
  'hali': ('piece', 4.0),
};

String unitCode(String unit) =>
    _unitCodes[unit.trim().toLowerCase()] ?? unit.trim().toLowerCase();

/// How many stock units of [product] one [unit] is (৫০০ গ্রাম of a কেজি product = 0.5);
/// null when they cannot be converted (কেজি of a product counted in বস্তা with no pack size).
double? unitFactor(Product product, String unit) {
  final code = unitCode(unit);
  if (code == unitCode(product.unit)) return 1;
  // The owner's own size wins over a standard one (this shop's ডজন, Rice সাক = 20, Sugar সাক = 50).
  final own = product.unitConfig.unit(unit);
  if (own != null && own.factor > 0) return own.factor;
  if (product.hasPack && code == unitCode(product.packUnit)) {
    return product.packQuantity;
  }
  final from = _measures[code], to = _measures[unitCode(product.unit)];
  if (from == null || to == null || from.$1 != to.$1) return null;
  return from.$2 / to.$2;
}

/// The product's own unit, its pack, the owner's active units (only those for buying or selling
/// when [purchase] is given) and units that convert to it (গ্রাম for কেজি).
List<String> unitChoicesFor(Product product, {bool? purchase}) {
  final bn = RegExp(r'[\u0980-\u09ff]').hasMatch(product.unit);
  final base = _measures[unitCode(product.unit)]?.$1;
  return {
    product.unit,
    if (product.hasPack) product.packUnit,
    for (final u in product.unitConfig.units)
      if (u.active &&
          u.factor > 0 &&
          (purchase == null || (purchase ? u.purchase : u.sale)))
        u.label(bn),
    for (final e in _measures.entries)
      if (base != null && e.value.$1 == base) bn ? bnUnitLabels[e.key]! : e.key,
  }.where((u) => u.isNotEmpty).fold<List<String>>([], (list, u) {
    if (!list.any((x) => unitCode(x) == unitCode(u))) list.add(u);
    return list;
  });
}

class BillLine {
  BillLine(
    this.product, {
    double quantity = 1,
    int? pricePaisa,
    String? unit,
    this.isNew = false,
  }) : unit = unit ?? product.unit,
       quantity = TextEditingController(text: formatQuantity(quantity)),
       price = TextEditingController(
         text: pricePaisa == null ? '' : moneyInput(pricePaisa),
       ),
       sell = TextEditingController(
         text: product.sellingPricePaisa > 0
             ? moneyInput(product.sellingPricePaisa)
             : '',
       );

  /// A new line in the owner's default unit for this bill (হালি for a sale, কার্টন for a purchase).
  factory BillLine.start(Product product, {required bool sale}) {
    final config = product.unitConfig;
    final name = sale ? config.defaultSaleUnit : config.defaultPurchaseUnit;
    final line = BillLine(
      product,
      pricePaisa: sale ? product.sellingPricePaisa : product.purchasePricePaisa,
    );
    final unit = unitChoicesFor(product, purchase: !sale).where(
      (u) => name.isNotEmpty && unitCode(u) == unitCode(name) ||
          config.unit(name)?.named(u) == true,
    );
    if (unit.isNotEmpty) line.switchUnit(unit.first, sale: sale);
    return line;
  }

  final Product product;
  final TextEditingController quantity;
  final TextEditingController price;

  /// Purchase only: new selling price per stock unit; starts at the current one.
  final TextEditingController sell;
  String unit;

  /// Created from the bill itself (badge "নতুন ধরন").
  final bool isNew;

  bool get inPacks => product.hasPack && unit == product.packUnit;
  double get _factor => unitFactor(product, unit) ?? 1;

  double? get stockQuantity {
    final q = parseQuantity(quantity.text);
    return q == null ? null : q * _factor;
  }

  int? get stockUnitPrice {
    final p = parseMoneyPaisa(price.text);
    return p == null ? null : (p / _factor).round();
  }

  /// Priced per typed unit, as the server totals it (৳425 a ট্রে stays ৳425, not 30 x ৳14.17).
  int get totalPaisa => converted
      ? ((parseQuantity(quantity.text) ?? 0) * (parseMoneyPaisa(price.text) ?? 0))
            .round()
      : ((stockQuantity ?? 0) * (stockUnitPrice ?? 0)).round();

  /// The owner's own unit on this line (হালি), if any.
  ProductUnit? get ownUnit => product.unitConfig.unit(unit);

  /// Typed amount breaks a whole-number rule (0.5 হালি, half an egg).
  bool get wholeOnlyBroken {
    final typed = parseQuantity(quantity.text);
    if (typed == null) return false;
    bool part(double v) => (v - v.roundToDouble()).abs() > 1e-9;
    final own = ownUnit;
    if (own != null && !own.fractional && part(typed)) return true;
    return product.unitConfig.whole && part(stockQuantity ?? 0);
  }

  /// Price of one [unit] the owner set; null = calculated from the stock unit price.
  int? setPriceFor(String next, {required bool sale}) {
    if (!sale) return null;
    if (product.hasPack &&
        next == product.packUnit &&
        product.packSellingPricePaisa > 0) {
      return product.packSellingPricePaisa;
    }
    final own = product.unitConfig.unit(next);
    return own != null && own.pricePaisa > 0 ? own.pricePaisa : null;
  }

  /// Typed in another unit than the product's stock unit (বস্তা, গ্রাম ...).
  bool get converted => unitCode(unit) != unitCode(product.unit);

  /// Switches between stock unit and pack; the typed price follows (per kg ↔ per বস্তা).
  /// On a sale a pack with its own price ([Product.packSellingPricePaisa]) uses that price.
  void switchUnit(String next, {bool sale = false}) {
    if (next == unit) return;
    final perStock = stockUnitPrice;
    unit = next;
    final set = setPriceFor(next, sale: sale);
    if (set != null) {
      price.text = moneyInput(set);
    } else if (perStock != null) {
      price.text = moneyInput((perStock * _factor).round());
    }
  }

  TransactionItemDraft toDraft({bool purchase = false}) => TransactionItemDraft(
    productId: product.id,
    quantity: stockQuantity!,
    unitPricePaisa: stockUnitPrice!,
    // Kept as typed so history shows "১ বস্তা", not only "২৫ কেজি".
    enteredQuantity: converted ? parseQuantity(quantity.text) : null,
    enteredUnit: converted ? unit : '',
    unitFactor: converted ? _factor : null,
    enteredPricePaisa: converted ? parseMoneyPaisa(price.text) : null,
    sellingPricePaisa: purchase ? _positive(parseMoneyPaisa(sell.text)) : null,
  );

  static int? _positive(int? v) => v != null && v > 0 ? v : null;

  void dispose() {
    quantity.dispose();
    price.dispose();
    sell.dispose();
  }
}

/// − [quantity] + ; never goes below zero.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.controller,
    required this.onChanged,
    this.validator,
    this.label,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final FormFieldValidator<String>? validator;

  /// Floating label inside the box, for forms without a label above each field.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    Widget step(IconData icon, String tooltip, int by) => Padding(
      padding: const EdgeInsets.all(5),
      child: IconButton(
        tooltip: tooltip,
        color: AppColors.primary,
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.primaryLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: () {
          final next = (parseQuantity(controller.text) ?? 0) + by;
          if (next > 0) {
            controller.text = formatQuantity(next);
            onChanged();
          }
        },
        icon: Icon(icon, size: 20),
      ),
    );
    return TextFormField(
      controller: controller,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
      decoration: InputDecoration(
        labelText: label,
        errorMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        prefixIcon: step(Icons.remove, s.decrease, -1),
        suffixIcon: step(Icons.add, s.increase, 1),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => onChanged(),
      validator:
          validator ??
          (value) {
            final q = parseQuantity(value ?? '');
            return q == null || q <= 0 ? s.quantity : null;
          },
    );
  }
}

/// Stock unit and, when the product has one, its pack.
Widget unitDropdown(
  Product product,
  String value,
  ValueChanged<String> onChanged, {
  bool? purchase,
}) => DropdownButtonFormField<String>(
  isExpanded: true,
  initialValue: value,
  decoration: hxInput(),
  items: [
    for (final unit in {...unitChoicesFor(product, purchase: purchase), value})
      DropdownMenuItem(value: unit, child: Text(unit)),
  ],
  onChanged: (next) => onChanged(next ?? product.unit),
);

/// Opens the picker; returns the lines to add (owned by the caller) or nothing.
Future<List<BillLine>?> pickBillProducts(
  BuildContext context, {
  required MerchantOperationsController operations,
  required TransactionKind kind,
}) => showModalBottomSheet<List<BillLine>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  builder: (_) => FractionallySizedBox(
    heightFactor: 0.92,
    child: _PickerSheet(operations: operations, kind: kind),
  ),
);

enum _Tab { list, variant, product }

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.operations, required this.kind});

  final MerchantOperationsController operations;
  final TransactionKind kind;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _selected = <String, BillLine>{};
  String _query = '';
  String? _group;
  _Tab _tab = _Tab.list;
  bool _handedOver = false;

  bool get _purchase => widget.kind == TransactionKind.purchase;

  @override
  void dispose() {
    if (!_handedOver) {
      for (final line in _selected.values) {
        line.dispose();
      }
    }
    super.dispose();
  }

  void _finish(List<BillLine> lines) {
    _handedOver = true;
    for (final line in _selected.values) {
      if (!lines.contains(line)) line.dispose();
    }
    Navigator.pop(context, lines);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _purchase ? s.addProductToBill : s.pickProductsTitle,
                  style: Hx.section.copyWith(fontSize: 22),
                ),
              ),
              IconButton(
                tooltip: s.cancel,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (_purchase) ...[
            const SizedBox(height: 8),
            HxSegments<_Tab>(
              options: [
                (_Tab.list, s.inListTab),
                (_Tab.variant, s.newVariant),
                (_Tab.product, s.newProductTab),
              ],
              selected: _tab,
              onSelected: (tab) => setState(() => _tab = tab),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: switch (_tab) {
              _Tab.list => _list(s),
              _Tab.variant => _NewProductForm(
                key: const ValueKey('variant'),
                operations: widget.operations,
                variantOnly: true,
                onAdd: (line) => _finish([line]),
              ),
              _Tab.product => _NewProductForm(
                key: const ValueKey('product'),
                operations: widget.operations,
                variantOnly: false,
                onAdd: (line) => _finish([line]),
              ),
            },
          ),
        ],
      ),
    );
  }

  Widget _list(AppStrings s) {
    final query = _query.toLowerCase();
    // A purchase may restock a product that is off for sale; buying it turns it back on.
    final products = widget.operations.products.where(
      (p) => p.isActive || _purchase,
    );
    final groups = groupProducts(products).map((g) => g.$1).toList();
    final shown = products
        .where(
          (p) =>
              (_group == null || p.group == _group) &&
              [
                p.name,
                p.baseName,
                p.variant,
                p.brand,
              ].any((text) => text.toLowerCase().contains(query)),
        )
        .toList();
    final total = _selected.values.fold(0, (sum, l) => sum + l.totalPaisa);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          label: s.searchProductOrVariant,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 10),
        if (groups.length > 1)
          HxChipBar(
            chips: [
              HxChip(
                label: s.all,
                selected: _group == null,
                onTap: () => setState(() => _group = null),
              ),
              for (final g in groups)
                HxChip(
                  label: g,
                  color: AppColors.primaryLight,
                  selected: _group == g,
                  onTap: () => setState(() => _group = g),
                ),
            ],
          ),
        const SizedBox(height: 10),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(s.noProducts, style: Hx.body))
              : ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _row(s, shown[i]),
                ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(child: Text(s.total, style: Hx.section)),
              Text(
                formatMoney(total),
                style: Hx.amount.copyWith(color: AppColors.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HxButton(
          kind: HxButtonKind.filled,
          height: 54,
          label: s.addNProducts(_selected.length),
          onPressed: _selected.isEmpty
              ? null
              : () => _finish(_selected.values.toList()),
        ),
      ],
    );
  }

  Widget _row(AppStrings s, Product p) {
    final line = _selected[p.id];
    final price = _purchase ? p.purchasePricePaisa : p.sellingPricePaisa;
    return Material(
      color: line == null ? AppColors.surface : AppColors.primaryLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          final removed = _selected.remove(p.id);
          if (removed != null) {
            removed.dispose();
          } else {
            _selected[p.id] = BillLine.start(p, sale: !_purchase);
          }
        }),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: line != null,
                onChanged: (_) => setState(() {
                  final removed = _selected.remove(p.id);
                  if (removed != null) {
                    removed.dispose();
                  } else {
                    _selected[p.id] = BillLine.start(p, sale: !_purchase);
                  }
                }),
              ),
              ProductThumb(p, size: 56),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hx.section.copyWith(fontSize: 16),
                    ),
                    Text(
                      '${formatMoney(price)} / ${p.unit}'
                      '${_purchase ? '' : '  ·  ${s.stockLeft('${formatQuantity(p.stock)} ${p.unit}')}'}',
                      style: Hx.body.copyWith(
                        fontSize: 14,
                        color: AppColors.primary,
                      ),
                    ),
                    if (line != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: QuantityStepper(
                              controller: line.quantity,
                              onChanged: () => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: unitDropdown(
                              p,
                              line.unit,
                              (unit) => setState(
                                () => line.switchUnit(unit, sale: !_purchase),
                              ),
                              purchase: _purchase,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "নতুন ধরন" (variant of an existing base) or "নতুন পণ্য": saved as a product, then put on the bill.
class _NewProductForm extends StatefulWidget {
  const _NewProductForm({
    super.key,
    required this.operations,
    required this.variantOnly,
    required this.onAdd,
  });

  final MerchantOperationsController operations;
  final bool variantOnly;
  final ValueChanged<BillLine> onAdd;

  @override
  State<_NewProductForm> createState() => _NewProductFormState();
}

class _NewProductFormState extends State<_NewProductForm> {
  final _formKey = GlobalKey<FormState>();
  final _base = TextEditingController();
  final _category = TextEditingController();
  final _variant = TextEditingController();
  final _brand = TextEditingController();
  final _packQuantity = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _buy = TextEditingController();
  final _sell = TextEditingController();
  String? _baseChoice;
  String _packUnit = '';
  String _unit = '';
  bool _buyInPacks = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _base,
      _category,
      _variant,
      _brand,
      _packQuantity,
      _quantity,
      _buy,
      _sell,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Product> get _active =>
      widget.operations.products.where((p) => p.isActive).toList();

  /// The product this name already belongs to, if any (then it is added instead of duplicated).
  Product? get _existing {
    final name = productNameOf(
      widget.variantOnly ? _baseChoice ?? '' : _base.text,
      _variant.text,
    ).toLowerCase();
    if (name.isEmpty) return null;
    return _active.where((p) => p.name.toLowerCase() == name).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (_unit.isEmpty) _unit = s.unitChoices[1 % s.unitChoices.length];
    final groups = groupProducts(_active);
    final existing = _existing;
    final unit = _unit;
    final pack = parseQuantity(_packQuantity.text) ?? 0;
    final hasPack = _packUnit.isNotEmpty && pack > 0;
    return Form(
      key: _formKey,
      child: ListView(
        children: [
          if (widget.variantOnly)
            HxLabeled(
              s.baseProduct,
              child: HxField(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _baseChoice,
                  decoration: hxInput(hint: s.baseProduct),
                  items: [
                    for (final (name, _) in groups)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  validator: (value) => value == null ? s.baseProduct : null,
                  onChanged: (value) => setState(() {
                    _baseChoice = value;
                    // Same category, unit, pack and prices as its siblings, until changed.
                    final sibling = groups
                        .where((g) => g.$1 == value)
                        .firstOrNull
                        ?.$2
                        .first;
                    if (sibling != null) {
                      _category.text = sibling.category;
                      _unit = sibling.unit;
                      _packUnit = sibling.hasPack ? sibling.packUnit : '';
                      _packQuantity.text = sibling.hasPack
                          ? formatQuantity(sibling.packQuantity)
                          : '';
                      _buy.text = moneyInput(sibling.purchasePricePaisa);
                      _sell.text = moneyInput(sibling.sellingPricePaisa);
                    }
                  }),
                ),
              ),
            )
          else ...[
            HxLabeled(
              s.baseProduct,
              child: _text(_base, s.baseProduct, hint: s.baseProductHint),
            ),
            Hx.gap,
            HxLabeled(
              s.category,
              child: _text(_category, s.category, hint: s.categoryHint),
            ),
          ],
          Hx.gap,
          HxLabeled(
            widget.variantOnly ? s.newVariantName : s.variantField,
            child: _text(
              _variant,
              s.newVariantName,
              required: widget.variantOnly,
              hint: s.variantHint,
            ),
          ),
          Hx.gap,
          HxPair(
            HxLabeled(
              s.brandOptional,
              child: _text(_brand, s.brandOptional, required: false),
            ),
            HxLabeled(
              s.packSizeOptional,
              child: HxField(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('pack-$_packUnit'),
                  isExpanded: true,
                  initialValue: _packUnit,
                  decoration: hxInput(),
                  items: [
                    DropdownMenuItem(value: '', child: Text(s.noPack)),
                    for (final p in {
                      ...s.packUnitChoices,
                      _packUnit,
                    }..remove(''))
                      DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: (value) => setState(() {
                    _packUnit = value ?? '';
                    if (_packUnit.isEmpty) _buyInPacks = false;
                  }),
                ),
              ),
            ),
          ),
          if (_packUnit.isNotEmpty) ...[
            Hx.gap,
            HxLabeled(
              '$_packUnit: ${s.packHowMany(unit)}',
              child: _number(
                _packQuantity,
                s.packHowMany(unit),
                required: true,
              ),
            ),
          ],
          Hx.gap,
          HxPair(
            HxLabeled(
              s.quantity,
              merge: false,
              child: QuantityStepper(
                controller: _quantity,
                onChanged: () => setState(() {}),
              ),
            ),
            HxLabeled(
              s.buyUnit,
              child: HxField(
                child: DropdownButtonFormField<bool>(
                  key: ValueKey('buy-$hasPack-$unit-$_packUnit'),
                  isExpanded: true,
                  initialValue: hasPack && _buyInPacks,
                  decoration: hxInput(),
                  items: [
                    DropdownMenuItem(value: false, child: Text(unit)),
                    if (hasPack)
                      DropdownMenuItem(value: true, child: Text(_packUnit)),
                  ],
                  onChanged: (value) =>
                      setState(() => _buyInPacks = value ?? false),
                ),
              ),
            ),
          ),
          Hx.gap,
          HxPair(
            HxLabeled(
              s.stockUnit,
              child: HxField(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('unit-$unit'),
                  isExpanded: true,
                  initialValue: unit,
                  decoration: hxInput(),
                  items: [
                    for (final u in {...s.unitChoices, unit})
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (value) => setState(() => _unit = value ?? _unit),
                ),
              ),
            ),
            const SizedBox(),
          ),
          Hx.gap,
          HxPair(
            HxLabeled(
              s.buyPriceSlash(unit),
              child: _money(_buy, s.purchasePrice),
            ),
            HxLabeled(
              s.sellPriceSlash(unit),
              child: _money(_sell, s.sellingPrice),
            ),
          ),
          if (_variant.text.trim().isNotEmpty ||
              (!widget.variantOnly && _base.text.trim().isNotEmpty)) ...[
            Hx.gap,
            HxNotice(
              tone: existing == null ? HxTone.success : HxTone.info,
              icon: existing == null ? Icons.check_circle : Icons.info_outline,
              title: existing == null ? s.variantIsNew : s.variantExists,
            ),
          ],
          const SizedBox(height: 16),
          HxButton(
            kind: HxButtonKind.filled,
            height: 54,
            label: s.addToBill,
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Widget _text(
    TextEditingController c,
    String error, {
    bool required = true,
    String? hint,
  }) => HxField(
    child: TextFormField(
      controller: c,
      decoration: hxInput(hint: hint),
      onChanged: (_) => setState(() {}),
      validator: (value) =>
          required && (value?.trim().isEmpty ?? true) ? error : null,
    ),
  );

  Widget _number(
    TextEditingController c,
    String error, {
    bool required = false,
  }) => HxField(
    child: TextFormField(
      controller: c,
      decoration: hxInput(hint: '0'),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
      validator: (value) {
        final q = parseQuantity(value ?? '');
        return required && (q == null || q <= 0) ? error : null;
      },
    ),
  );

  Widget _money(TextEditingController c, String error) => HxField(
    child: TextFormField(
      controller: c,
      decoration: hxInput(hint: '0.00', money: true),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) => parseMoneyPaisa(value ?? '') == null ? error : null,
    ),
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final quantity = parseQuantity(_quantity.text)!;
    final buy = parseMoneyPaisa(_buy.text)!;
    try {
      var product = _existing;
      final isNew = product == null;
      if (product == null) {
        final base = (widget.variantOnly ? _baseChoice! : _base.text).trim();
        final variant = _variant.text.trim();
        final pack = parseQuantity(_packQuantity.text) ?? 0;
        final sibling = _active.where((p) => p.group == base).firstOrNull;
        product = await widget.operations.saveProduct(
          Product(
            name: productNameOf(base, variant),
            category: _category.text.trim().isEmpty
                ? base
                : _category.text.trim(),
            unit: _unit,
            purchasePricePaisa: buy,
            sellingPricePaisa: parseMoneyPaisa(_sell.text)!,
            minimumStock: 0,
            supplierId: sibling?.supplierId,
            baseName: variant.isEmpty ? '' : base,
            variant: variant,
            brand: _brand.text.trim(),
            packUnit: _packUnit.isNotEmpty && pack > 0 ? _packUnit : '',
            packQuantity: _packUnit.isNotEmpty ? pack : 0,
          ),
        );
      }
      final inPacks = _buyInPacks && product.hasPack;
      widget.onAdd(
        BillLine(
          product,
          quantity: quantity,
          pricePaisa: inPacks ? (buy * product.packQuantity).round() : buy,
          unit: inPacks ? product.packUnit : product.unit,
          isNew: isNew,
        ),
      );
    } on ArgumentError catch (error) {
      _error(error.message.toString());
    } on StateError catch (error) {
      _error(error.message.toString());
    } on Exception catch (error) {
      _error(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _error(String message) => showHxToast(context, message, error: true);
}
