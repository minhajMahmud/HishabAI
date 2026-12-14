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
      appBar: AppBar(),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HxBrandHeader(title: s.openNewAccount, subtitle: s.signupTagline),
              HxSegments<AppRole>(
                options: [
                  (AppRole.shopOwner, s.ownerRole),
                  (AppRole.customer, s.customerRole),
                ],
                selected: _role,
                onSelected: (value) => setState(() => _role = value),
              ),
              const SizedBox(height: 10),
              HxNotice(
                tone: HxTone.info,
                title: _role == AppRole.shopOwner
                    ? s.ownerRoleNote
                    : s.customerRoleNote,
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.acceptInvite),
                child: Text(s.employeeJoinNote, textAlign: TextAlign.center),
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
              HxButton(
                kind: HxButtonKind.filled,
                label: _role == AppRole.shopOwner
                    ? s.signupAsOwner
                    : s.signupAsCustomer,
                busy: _busy,
                onPressed: _submit,
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.alreadyHaveAccount),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
