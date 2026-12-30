import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import 'product_row.dart';

/// "Units & packaging" on the product form: the owner's own units (হালি = 4 পিস, ট্রে = 30 পিস,
/// কার্টন = 12 ট্রে), each with its own price, plus which unit is shown and used by default.
/// Collapsed by default so a simple product stays simple.
class UnitConfigEditor extends StatefulWidget {
  const UnitConfigEditor({
    super.key,
    required this.initial,
    required this.baseUnit,
    required this.packUnit,
    required this.onChanged,
  });

  final UnitConfig initial;
  final String Function() baseUnit;
  final String Function() packUnit;
  final ValueChanged<UnitConfig> onChanged;

  @override
  State<UnitConfigEditor> createState() => _UnitConfigEditorState();
}

class _UnitConfigEditorState extends State<UnitConfigEditor> {
  late List<ProductUnit> _units = [...widget.initial.units];
  late bool _whole = widget.initial.whole;
  late String _display = widget.initial.displayUnit;
  late String _sale = widget.initial.defaultSaleUnit;
  late String _buy = widget.initial.defaultPurchaseUnit;

  void _changed() {
    // A default that names a removed unit is dropped, as the server would refuse it.
    String keep(String name) => _units.any((u) => u.named(name)) ? name : '';
    _display = keep(_display);
    _sale = keep(_sale);
    _buy = keep(_buy);
    widget.onChanged(
      UnitConfig(
        units: _units,
        whole: _whole,
        displayUnit: _display,
        defaultSaleUnit: _sale,
        defaultPurchaseUnit: _buy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final base = widget.baseUnit();
    Widget pick(String label, String value, ValueChanged<String> set) =>
        HxLabeled(
          label,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: value,
            decoration: hxInput(),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(base.isEmpty ? '-' : base),
              ),
              for (final u in _units.where((u) => u.active))
                DropdownMenuItem(value: u.name, child: Text(u.label(s.isBn))),
            ],
            onChanged: (next) => setState(() {
              set(next ?? '');
              _changed();
            }),
          ),
        );
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: widget.initial.units.isNotEmpty,
      title: Text(s.unitsAndPackaging, style: Hx.section),
      subtitle: Text(s.unitsAndPackagingHint),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _whole,
          title: Text(s.wholeOnlyLabel(base)),
          onChanged: (v) => setState(() {
            _whole = v;
            _changed();
          }),
        ),
        for (final (i, u) in _units.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '1 ${u.label(s.isBn)} = ${formatQuantity(u.factor)} $base'
              '${u.of.isEmpty ? '' : ' (${u.of})'}',
            ),
            subtitle: Text(
              [
                u.pricePaisa > 0 ? formatMoney(u.pricePaisa) : s.calculated,
                if (u.fractional) s.fractionAllowed,
                if (!u.purchase) s.notForPurchase,
                if (!u.sale) s.notForSale,
                if (!u.active) s.unitOff,
                if (u.sealed) s.inPacksOnly,
              ].join(' · '),
            ),
            onTap: () => _edit(s, i),
            trailing: IconButton(
              tooltip: s.removeItem,
              color: AppColors.due,
              icon: const Icon(Icons.delete_outline),
              // History keeps the name and size each bill used, so removing a unit loses nothing.
              onPressed: () => setState(() {
                _units = [..._units]..removeAt(i);
                _changed();
              }),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: base.isEmpty ? null : () => _edit(s, null),
            icon: const Icon(Icons.add),
            label: Text(s.addUnit),
          ),
        ),
        if (_units.isNotEmpty) ...[
          pick(s.displayAs, _display, (v) => _display = v),
          Hx.gap,
          HxPair(
            pick(s.defaultSaleUnit, _sale, (v) => _sale = v),
            pick(s.defaultPurchaseUnit, _buy, (v) => _buy = v),
          ),
        ],
      ],
    );
  }

  /// Add ([index] null) or change one unit. Size is "how many of" the stock unit or another unit.
  Future<void> _edit(AppStrings s, int? index) async {
    final old = index == null ? null : _units[index];
    final base = widget.baseUnit();
    final others = [
      for (final (i, u) in _units.indexed)
        if (i != index) u,
    ];
    final name = TextEditingController(text: old?.name);
    final nameBn = TextEditingController(text: old?.nameBn);
    final ofUnit = others.where((u) => u.name == old?.of).firstOrNull;
    var of = ofUnit?.name ?? '';
    final count = TextEditingController(
      text: old == null
          ? ''
          : formatQuantity(old.factor / (ofUnit?.factor ?? 1)),
    );
    final price = TextEditingController(
      text: (old?.pricePaisa ?? 0) > 0 ? moneyInput(old!.pricePaisa) : '',
    );
    var fractional = old?.fractional ?? false;
    var purchase = old?.purchase ?? true;
    var sale = old?.sale ?? true;
    var active = old?.active ?? true;
    var sealed = old?.sealed ?? false;
    final form = GlobalKey<FormState>();
    final taken = {
      base.toLowerCase(),
      widget.packUnit().toLowerCase(),
      for (final u in others) ...[u.name.toLowerCase(), u.nameBn.toLowerCase()],
    }..remove('');
    String? unique(String? v) {
      final t = (v ?? '').trim().toLowerCase();
      return t.isNotEmpty && taken.contains(t) ? s.unitNameTaken : null;
    }

    final saved = await showDialog<ProductUnit>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final n = parseQuantity(count.text);
          final perOf = others.where((u) => u.name == of).firstOrNull?.factor;
          final factor = n == null ? null : n * (perOf ?? 1);
          return AlertDialog(
            title: Text(old == null ? s.addUnit : s.editUnit),
            content: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    TextFormField(
                      controller: name,
                      maxLength: 20,
                      decoration: hxInput(hint: s.unitNameHint),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? s.unitNameHint : unique(v),
                    ),
                    TextFormField(
                      controller: nameBn,
                      maxLength: 20,
                      decoration: hxInput(hint: s.unitNameBnHint),
                      validator: unique,
                    ),
                    Row(
                      spacing: 8,
                      children: [
                        const Text('1 ='),
                        Expanded(
                          child: TextFormField(
                            controller: count,
                            decoration: hxInput(hint: '4'),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            validator: (v) => (parseQuantity(v ?? '') ?? 0) > 0
                                ? null
                                : s.quantity,
                          ),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: of,
                            decoration: hxInput(),
                            items: [
                              DropdownMenuItem(value: '', child: Text(base)),
                              for (final u in others)
                                DropdownMenuItem(
                                  value: u.name,
                                  child: Text(u.label(s.isBn)),
                                ),
                            ],
                            onChanged: (v) => setState(() => of = v ?? ''),
                          ),
                        ),
                      ],
                    ),
                    if (factor != null && of.isNotEmpty)
                      Text(
                        '= ${formatQuantity(factor)} $base',
                        style: const TextStyle(color: AppColors.primary),
                      ),
                    TextFormField(
                      controller: price,
                      decoration: hxInput(hint: s.unitPriceHint, money: true),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ||
                              (parseMoneyPaisa(v!) ?? 0) > 0
                          ? null
                          : s.unitPriceHint,
                    ),
                    for (final (label, value, set) in [
                      (
                        s.fractionAllowed,
                        fractional,
                        (bool v) => fractional = v,
                      ),
                      (s.forPurchase, purchase, (bool v) => purchase = v),
                      (s.forSale, sale, (bool v) => sale = v),
                      (s.unitActive, active, (bool v) => active = v),
                      (s.sealedPackLabel, sealed, (bool v) => sealed = v),
                    ])
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(label),
                        value: value,
                        onChanged: (v) => setState(() => set(v)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: () {
                  if (!form.currentState!.validate() || factor == null) return;
                  Navigator.pop(
                    context,
                    ProductUnit(
                      name: name.text.trim(),
                      nameBn: nameBn.text.trim(),
                      factor: factor,
                      of: of,
                      pricePaisa: parseMoneyPaisa(price.text) ?? 0,
                      fractional: fractional,
                      purchase: purchase,
                      sale: sale,
                      active: active,
                      sealed: sealed,
                    ),
                  );
                },
                child: Text(s.saved),
              ),
            ],
          );
        },
      ),
    );
    for (final c in [name, nameBn, count, price]) {
      c.dispose();
    }
    if (saved == null || !mounted) return;
    setState(() {
      _units = [..._units];
      index == null ? _units.add(saved) : _units[index] = saved;
      _changed();
    });
  }
}
