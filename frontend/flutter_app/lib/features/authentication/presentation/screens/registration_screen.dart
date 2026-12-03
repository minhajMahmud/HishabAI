import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/routing/role_navigation.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../providers/auth_controller.dart';

/// SCR-AUTH-02 Registration — FR-AUTH-01, NFR-04.3 (hashing server-side).
class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key, required this.auth});

  final AuthController auth;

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
  AppRole _role = AppRole.shopOwner;
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    for (final c in [_name, _mobile, _email, _password, _confirm]) {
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
    final error = await widget.auth.register(
      fullName: _name.text,
      mobile: _mobile.text,
      email: _email.text,
      password: _password.text,
      role: _role,
    );
    if (!mounted) return;
    if (error == null) {
      // The root gate routes according to the account role and verification state.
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
    return Scaffold(
      appBar: AppBar(title: Text(s.createAccount)),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.menu_book_rounded,
                size: 48,
                color: AppColors.primary,
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                s.appTagline,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.l),
              Text(
                s.accountType,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.s),
              SegmentedButton<AppRole>(
                segments: [
                  ButtonSegment(
                    value: AppRole.shopOwner,
                    icon: const Icon(Icons.storefront_outlined),
                    label: Text(s.iRunAShop),
                  ),
                  ButtonSegment(
                    value: AppRole.customer,
                    icon: const Icon(Icons.person_outline),
                    label: Text(s.iAmACustomer),
                  ),
                ],
                selected: {_role},
                onSelectionChanged: (v) => setState(() => _role = v.single),
              ),
              const SizedBox(height: AppSpacing.l),
              AppTextField(
                label: s.fullName,
                controller: _name,
                validator: Validators.fullName,
              ),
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
                      Text(
                        field.errorText!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              FormError(_errorId),
              AppButton(label: s.register, busy: _busy, onPressed: _submit),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.haveAccount),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
