import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../domain/entities/shop.dart';
import '../providers/shop_controller.dart';
import '../widgets/shop_form.dart';

/// SCR-SHOP-01 Shop setup wizard (FR-SHOP-01, AR-REG-01): details, then business settings, then review.
/// The registering merchant becomes the owner only when the server confirms `POST /shop`; the gate then
/// shows the welcome screen. Entered data is kept while moving between steps.
class ShopSetupScreen extends StatefulWidget {
  const ShopSetupScreen({
    super.key,
    required this.shops,
    required this.userId,
    required this.ownerName,
    required this.mobile,
    required this.onLogout,
    this.email,
    this.locale,
  });

  final ShopController shops;
  final String userId;
  final String ownerName;
  final String mobile;
  final String? email;
  final Future<void> Function() onLogout;

  /// App language; the business settings step can change it.
  final ValueNotifier<Locale>? locale;

  @override
  State<ShopSetupScreen> createState() => _ShopSetupScreenState();
}

class _ShopSetupScreenState extends State<ShopSetupScreen> {
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>()];
  late final _name = TextEditingController();
  late final _owner = TextEditingController(text: widget.ownerName);
  late final _mobile = TextEditingController(text: widget.mobile);
  late final _email = TextEditingController(text: widget.email);
  final _address = TextEditingController();
  final _district = TextEditingController();
  final _area = TextEditingController();
  final _openingCash = TextEditingController();
  final _description = TextEditingController();
  String? _businessType;
  TimeOfDay? _open = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay? _close = const TimeOfDay(hour: 22, minute: 0);
  int _step = 0;
  bool _busy = false;
  String? _errorId;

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
      _openingCash,
      _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _blankToNull(String v) => v.trim().isEmpty ? null : v.trim();

  Shop _shop() => Shop(
    ownerUserId: widget.userId,
    shopName: _name.text.trim(),
    ownerName: _owner.text.trim(),
    mobile: _mobile.text.trim(),
    email: _blankToNull(_email.text)?.toLowerCase(),
    address: _address.text.trim(),
    district: _blankToNull(_district.text),
    area: _blankToNull(_area.text),
    businessType: _businessType,
    openingTime: formatShopTime(_open!),
    closingTime: formatShopTime(_close!),
    description: _blankToNull(_description.text),
    openingCashPaisa: parseMoneyPaisa(_openingCash.text.trim()) ?? 0,
  );

  void _next() {
    if (_forms[_step].currentState!.validate()) setState(() => _step++);
  }

  void _goTo(int step) => setState(() {
    _step = step;
    _errorId = null;
  });

  Future<void> _create() async {
    if (_busy) return; // a second tap never sends a second create
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.shops.save(_shop());
    // On success the gate replaces this screen; on failure stay on Review with the reason.
    if (mounted) {
      setState(() {
        _busy = false;
        _errorId = error;
      });
    }
  }

  Future<void> _leave() async {
    final s = AppStrings.of(context);
    final ok = await showConfirmDialog(
      context,
      message: '${s.leaveSetupTitle}. ${s.leaveSetupMessage}',
      confirmLabel: s.logout,
    );
    if (ok) await widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _goTo(_step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.shopSetupTitle),
          leading: _step == 0
              ? null
              : BackButton(onPressed: _busy ? null : () => _goTo(_step - 1)),
          actions: [
            IconButton(
              tooltip: s.logout,
              onPressed: _busy ? null : _leave,
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: FormBody(
          maxWidth: 600,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepHeader(
                current: _step,
                labels: [s.stepShopDetails, s.stepBusinessSetup, s.stepReview],
              ),
              const SizedBox(height: AppSpacing.xl),
              switch (_step) {
                0 => _detailsStep(s),
                1 => _settingsStep(s),
                _ => _reviewStep(s),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailsStep(AppStrings s) => Form(
    key: _forms[0],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: s.shopName,
          controller: _name,
          validator: Validators.shopName,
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
        AppTextField(
          label: s.ownerName,
          controller: _owner,
          validator: Validators.ownerName,
        ),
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
        AppButton(label: s.next, onPressed: _next),
      ],
    ),
  );

  Widget _settingsStep(AppStrings s) {
    final locale = widget.locale;
    return Form(
      key: _forms[1],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments_outlined),
            title: Text(s.currencyBdt),
          ),
          if (locale != null) ...[
            Text(s.language, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: AppSpacing.s),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'bn', label: Text('বাংলা')),
                ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {locale.value.languageCode},
              onSelectionChanged: (v) =>
                  setState(() => locale.value = Locale(v.single)),
            ),
            const SizedBox(height: AppSpacing.l),
          ],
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
          const SizedBox(height: AppSpacing.l),
          TextFormField(
            controller: _openingCash,
            decoration: InputDecoration(
              labelText: s.openingCash,
              helperText: s.openingCashDescription,
              helperMaxLines: 3,
              prefixText: '৳ ',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) {
              final text = value?.trim() ?? '';
              return text.isEmpty || parseMoneyPaisa(text) != null
                  ? null
                  : s.openingCash;
            },
          ),
          const SizedBox(height: AppSpacing.l),
          AppTextField(
            label: s.descriptionOptional,
            controller: _description,
            maxLines: 3,
            validator: Validators.shopDescription,
          ),
          AppButton(label: s.next, onPressed: _next),
        ],
      ),
    );
  }

  Widget _reviewStep(AppStrings s) {
    final shop = _shop();
    final location = [shop.address, ?shop.area, ?shop.district].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.reviewHelp, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.l),
        _ReviewCard(
          title: s.yourAccount,
          rows: [(s.fullName, widget.ownerName), (s.mobile, widget.mobile)],
        ),
        _ReviewCard(
          title: s.stepShopDetails,
          onEdit: _busy ? null : () => _goTo(0),
          editLabel: s.edit,
          rows: [
            (s.shopName, shop.shopName),
            (s.businessType, s.businessTypeLabel(shop.businessType!)),
            (s.ownerName, shop.ownerName),
            (s.mobile, shop.mobile),
            if (shop.email != null) (s.emailOptional, shop.email!),
            (s.shopAddress, location),
          ],
        ),
        _ReviewCard(
          title: s.stepBusinessSetup,
          onEdit: _busy ? null : () => _goTo(1),
          editLabel: s.edit,
          rows: [
            (s.currencyBdt, ''),
            (s.sectionHours, '${shop.openingTime} – ${shop.closingTime}'),
            (s.openingCash, '৳ ${formatPaisaInput(shop.openingCashPaisa)}'),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        FormError(_errorId),
        AppButton(label: s.createShop, busy: _busy, onPressed: _create),
      ],
    );
  }
}

/// Numbered step indicator; the current step is announced to screen readers.
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.current, required this.labels});

  final int current;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final (i, label) in labels.indexed) ...[
          if (i > 0)
            Expanded(
              child: Divider(
                color: i <= current ? AppColors.primary : null,
                thickness: 2,
              ),
            ),
          Flexible(
            flex: 2,
            child: Semantics(
              selected: i == current,
              label: '${i + 1}/${labels.length} $label',
              excludeSemantics: true,
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: i <= current
                        ? AppColors.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    foregroundColor: i <= current
                        ? Colors.white
                        : theme.colorScheme.onSurfaceVariant,
                    child: i < current
                        ? const Icon(Icons.check, size: 16)
                        : Text('${i + 1}'),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: i == current ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.title,
    required this.rows,
    this.onEdit,
    this.editLabel,
  });

  final String title;
  final List<(String, String)> rows;
  final VoidCallback? onEdit;
  final String? editLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                if (editLabel != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(editLabel!),
                  ),
              ],
            ),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s),
                child: value.isEmpty
                    ? Text(label, style: theme.textTheme.bodyMedium)
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              value,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
