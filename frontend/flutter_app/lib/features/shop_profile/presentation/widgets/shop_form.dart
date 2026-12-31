import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/shop.dart';

/// Shop profile form shared by setup (SCR-SHOP-01) and edit (SCR-SHOP-02).
class ShopForm extends StatefulWidget {
  const ShopForm({
    super.key,
    required this.initial,
    required this.submitLabel,
    required this.onSubmit,
  });

  final Shop initial;
  final String submitLabel;

  /// Returns an SRS error ID on failure, null on success.
  final Future<String?> Function(Shop shop) onSubmit;

  @override
  State<ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<ShopForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial.shopName);
  late final _owner = TextEditingController(text: widget.initial.ownerName);
  late final _mobile = TextEditingController(text: widget.initial.mobile);
  late final _email = TextEditingController(text: widget.initial.email);
  late final _address = TextEditingController(text: widget.initial.address);
  late final _district = TextEditingController(text: widget.initial.district);
  late final _area = TextEditingController(text: widget.initial.area);
  late final _description = TextEditingController(
    text: widget.initial.description,
  );
  late DateTime? _closedUntil = widget.initial.booksClosedUntil;
  late final _openingCash = TextEditingController(
    text: _formatPaisa(widget.initial.openingCashPaisa),
  );
  late String? _businessType = widget.initial.businessType;
  late TimeOfDay? _open = _parse(widget.initial.openingTime);
  late TimeOfDay? _close = _parse(widget.initial.closingTime);
  bool _busy = false;
  String? _errorId;

  static TimeOfDay? _parse(String hhmm) => parseShopTime(hhmm);
  static String _format(TimeOfDay t) => formatShopTime(t);
  static String _formatPaisa(int paisa) => formatPaisaInput(paisa);

  static String? _nullIfBlank(String v) => v.trim().isEmpty ? null : v.trim();

  @override
  void dispose() {
    for (final c in [
      _name,
      _owner,
      _mobile,
      _email,
      _address,
      _district,
      _area,
      _description,
      _openingCash,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Every saved field, to tell whether the owner changed anything.
  static String _fields(Shop s) => [
    s.shopName, s.ownerName, s.mobile, s.email, s.address, s.district, s.area,
    s.businessType, s.openingTime, s.closingTime, s.description,
    s.openingCashPaisa, s.booksClosedUntil,
  ].join('|');

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final draft = _draft();
    if (widget.initial.id.isNotEmpty && _fields(draft) == _fields(widget.initial)) {
      showHxToast(context, AppStrings.of(context).noChanges);
      return; // nothing to save: no "saved" for an untouched form
    }
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.onSubmit(draft);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _errorId = error;
    });
  }

  Shop _draft() => Shop(
        id: widget.initial.id,
        ownerUserId: widget.initial.ownerUserId,
        shopName: _name.text.trim(),
        ownerName: _owner.text.trim(),
        mobile: _mobile.text.trim(),
        email: _nullIfBlank(_email.text)?.toLowerCase(),
        address: _address.text.trim(),
        district: _nullIfBlank(_district.text),
        area: _nullIfBlank(_area.text),
        businessType: _businessType,
        openingTime: _format(_open!),
        closingTime: _format(_close!),
        description: _nullIfBlank(_description.text),
        openingCashPaisa: parseMoneyPaisa(_openingCash.text.trim()) ?? 0,
        booksClosedUntil: _closedUntil,
        currency: widget.initial.currency,
      );

  Future<void> _pickClosedUntil() async {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _closedUntil ?? DateTime(now.year, now.month, 0), // end of last month
      firstDate: DateTime(2000),
      lastDate: yesterday, // closing today would block today's sales (ERR-BOOK-002)
    );
    if (picked != null) setState(() => _closedUntil = picked);
  }

  /// One titled white card per form section (design: r16, 14 px inset).
  Widget _section(String title, List<Widget> fields) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HxSection(title),
        HxCard(
          divided: false,
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
          children: fields,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _section(s.sectionBasic, [
            AppTextField(
              label: s.shopName,
              controller: _name,
              validator: Validators.shopName,
            ),
            AppTextField(
              label: s.ownerName,
              controller: _owner,
              validator: Validators.ownerName,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.l),
              child: DropdownButtonFormField<String>(
                initialValue: _businessType,
                decoration: InputDecoration(labelText: s.businessType),
                items: [
                  for (final key in Shop.businessTypes)
                    DropdownMenuItem(
                      value: key,
                      child: Text(s.businessTypeLabel(key)),
                    ),
                ],
                onChanged: (v) => setState(() => _businessType = v),
                validator: (v) => s.errorOrNull(Validators.businessType(v)),
              ),
            ),
          ]),
          _section(s.sectionContact, [
            AppTextField(
              label: s.mobile,
              controller: _mobile,
              keyboardType: TextInputType.phone,
              validator: Validators.shopMobile,
            ),
            AppTextField(
              label: s.emailOptional,
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              validator: Validators.shopEmail,
            ),
            AppTextField(
              label: s.shopAddress,
              controller: _address,
              maxLines: 2,
              validator: Validators.shopAddress,
            ),
            AppTextField(
              label: s.districtOptional,
              controller: _district,
              validator: Validators.shopLocation,
            ),
            AppTextField(
              label: s.areaOptional,
              controller: _area,
              validator: Validators.shopLocation,
            ),
          ]),
          _section(s.sectionHours, [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ShopTimeField(
                    label: s.openingTime,
                    value: _open,
                    onPicked: (t) => setState(() => _open = t),
                    validator: Validators.openingTime,
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: ShopTimeField(
                    label: s.closingTime,
                    value: _close,
                    onPicked: (t) => setState(() => _close = t),
                    validator: (t) => Validators.closingTime(_open, t),
                  ),
                ),
              ],
            ),
            TextFormField(
              controller: _openingCash,
              decoration: InputDecoration(
                labelText: s.openingCash,
                helperText: s.openingCashDescription,
                prefixText: '৳ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                return text.isEmpty || parseMoneyPaisa(text) != null
                    ? null
                    : s.openingCash;
              },
            ),
            if (widget.initial.id.isNotEmpty)
              ListTile(
                key: const ValueKey('books-closed-until'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_clock_outlined),
                title: Text(s.booksClosedUntil),
                subtitle: Text(
                  _closedUntil == null
                      ? s.booksOpen
                      : '${formatDate(_closedUntil!)} · ${s.booksClosedHelp}',
                ),
                trailing: Wrap(
                  children: [
                    if (_closedUntil != null)
                      IconButton(
                        tooltip: s.reopenBooks,
                        icon: const Icon(Icons.lock_open_outlined),
                        onPressed: () => setState(() => _closedUntil = null),
                      ),
                    IconButton(
                      tooltip: s.booksClosedUntil,
                      icon: const Icon(Icons.edit_calendar_outlined),
                      onPressed: _pickClosedUntil,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.l),
            AppTextField(
              label: s.descriptionOptional,
              controller: _description,
              maxLines: 3,
              validator: Validators.shopDescription,
            ),
          ]),
          FormError(_errorId),
          HxButton(
            kind: HxButtonKind.filled,
            icon: Icons.check,
            label: widget.submitLabel,
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

TimeOfDay? parseShopTime(String hhmm) {
  final p = hhmm.split(':');
  return p.length == 2
      ? TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]))
      : null;
}

String formatShopTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String formatPaisaInput(int paisa) =>
    '${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';

/// Tap-to-pick 24-hour time field; [validator] returns an SRS error ID. Shared by the profile form and setup wizard.
class ShopTimeField extends StatelessWidget {
  const ShopTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onPicked,
    required this.validator,
  });

  final String label;
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay> onPicked;
  final String? Function(TimeOfDay?) validator;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return FormField<TimeOfDay>(
      initialValue: value,
      validator: (t) => s.errorOrNull(validator(t)),
      builder: (field) => InkWell(
        onTap: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: field.value ?? const TimeOfDay(hour: 8, minute: 0),
          );
          if (picked == null) return;
          field.didChange(picked);
          onPicked(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: field.errorText,
            errorMaxLines: 3,
            suffixIcon: const Icon(Icons.schedule),
          ),
          child: Text(
            field.value == null ? '--:--' : formatShopTime(field.value!),
          ),
        ),
      ),
    );
  }
}
