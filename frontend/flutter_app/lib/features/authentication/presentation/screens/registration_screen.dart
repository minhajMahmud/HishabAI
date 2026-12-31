import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/routing/role_navigation.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../shop_profile/domain/entities/shop.dart';
import '../../../shop_profile/presentation/providers/shop_controller.dart';
import '../providers/auth_controller.dart';

/// What the user picks on the form: customer, shop keeper (role `owner`, creates a shop) or merchant (a supplier;
/// read-only portal of the shops that buy from them). The server validates the role it receives.
enum AccountType { customer, shopKeeper, merchant }

/// SCR-AUTH-02 Registration — FR-AUTH-01, NFR-04.3 (hashing server-side).
class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key, required this.auth, this.shops});

  final AuthController auth;

  /// Receives the shop details of a shop keeper or merchant; null leaves them to the setup wizard.
  final ShopController? shops;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _shopName = TextEditingController();
  final _shopAddress = TextEditingController();
  AccountType? _type;
  String? _category;
  bool _busy = false;
  String? _errorId;

  bool get _hasShop => _type == AccountType.shopKeeper;

  @override
  void dispose() {
    for (final c in [_name, _mobile, _email, _password, _confirm, _shopName, _shopAddress]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final shops = widget.shops;
    if (_hasShop && shops != null) {
      final email = _email.text.trim().toLowerCase();
      final shop = (shopName: _shopName.text.trim(), address: _shopAddress.text.trim(), type: _category);
      shops.pendingShop = (ownerUserId) => Shop(
        ownerUserId: ownerUserId,
        shopName: shop.shopName,
        ownerName: _name.text.trim(),
        mobile: _mobile.text.trim(),
        email: email.isEmpty ? null : email,
        address: shop.address,
        businessType: shop.type,
      );
    }
    final error = await widget.auth.register(
      fullName: _name.text,
      mobile: _mobile.text,
      email: _email.text,
      password: _password.text,
      role: switch (_type!) {
        AccountType.customer => AppRole.customer,
        AccountType.shopKeeper => AppRole.shopOwner,
        AccountType.merchant => AppRole.merchant,
      },
    );
    if (error != null) shops?.pendingShop = null; // never create it for a later login
    if (!mounted) return;
    if (error == null) {
      // The root gate routes according to the account role.
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    }
    setState(() {
      _busy = false;
      _errorId = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final types = [
      (AccountType.customer, Icons.person_outline, s.customerRole, s.customerRoleDesc),
      (AccountType.shopKeeper, Icons.storefront_outlined, s.shopKeeperRole, s.shopKeeperRoleDesc),
      (AccountType.merchant, Icons.business_center_outlined, s.merchantRole, s.merchantRoleDesc),
    ];
    return Scaffold(
      appBar: AppBar(),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HxBrandHeader(title: s.createAccountTitle, subtitle: s.createAccountSubtitle),
              DropdownButtonFormField<AccountType>(
                key: const ValueKey('account-type'),
                initialValue: _type,
                isExpanded: true,
                itemHeight: null,
                decoration: InputDecoration(labelText: s.accountType, hintText: s.selectAccountType),
                selectedItemBuilder: (context) => [
                  for (final (_, icon, label, _) in types)
                    Row(children: [Icon(icon, size: 20), const SizedBox(width: 10), Flexible(child: Text(label, overflow: TextOverflow.ellipsis))]),
                ],
                items: [
                  for (final (type, icon, label, description) in types)
                    DropdownMenuItem(
                      value: type,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(icon),
                        title: Text(label),
                        subtitle: Text(description),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _type = v), // typed fields stay when switching
                validator: (v) => v == null ? s.chooseAccountType : null,
              ),
              const SizedBox(height: AppSpacing.m),
              if (_type != null) ...[
                AppTextField(label: s.fullName, controller: _name, validator: Validators.fullName),
                AppTextField(
                  label: s.mobile,
                  controller: _mobile,
                  keyboardType: TextInputType.phone,
                  validator: Validators.mobile,
                ),
                AppTextField(
                  label: s.emailOptional,
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.optionalEmail,
                ),
                AppTextField(
                  label: s.password,
                  controller: _password,
                  obscureText: true,
                  helperText: s.passwordHint,
                  validator: Validators.password,
                ),
                AppTextField(
                  label: s.confirmPassword,
                  controller: _confirm,
                  obscureText: true,
                  validator: (v) => Validators.confirmPassword(v, _password.text),
                ),
                if (_hasShop) ...[
                  AppTextField(
                    label: s.shopName,
                    controller: _shopName,
                    validator: Validators.shopName,
                  ),
                  AppTextField(
                    label: s.address,
                    controller: _shopAddress,
                    validator: Validators.shopAddress,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.m),
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: InputDecoration(labelText: s.businessType),
                      items: [
                        for (final key in Shop.businessTypes)
                          DropdownMenuItem(value: key, child: Text(s.businessTypeLabel(key))),
                      ],
                      onChanged: (v) => setState(() => _category = v),
                      validator: (v) => s.errorOrNull(Validators.businessType(v)),
                    ),
                  ),
                ],
                // shortcut: consent is required in the UI only; record it server-side once the terms text exists.
                FormField<bool>(
                  initialValue: false,
                  validator: (v) => v == true ? null : s.termsRequired,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CheckboxListTile(
                        value: field.value,
                        onChanged: field.didChange,
                        title: Text(s.acceptTerms),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                      ),
                      if (field.hasError)
                        Text(field.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                FormError(_errorId),
                HxButton(kind: HxButtonKind.filled, label: s.createAccount, busy: _busy, onPressed: _submit),
              ],
              TextButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.acceptInvite),
                child: Text(s.employeeJoinNote, textAlign: TextAlign.center),
              ),
              TextButton(onPressed: () => Navigator.pop(context), child: Text(s.alreadyHaveAccount)),
            ],
          ),
        ),
      ),
    );
  }
}
