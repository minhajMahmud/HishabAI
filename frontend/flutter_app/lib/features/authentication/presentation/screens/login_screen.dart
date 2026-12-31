import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../providers/auth_controller.dart';

/// SCR-AUTH-01 Login — FR-AUTH-02, NFR-04.1.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.auth.login(_identifier.text, _password.text);
    if (!mounted) return;
    if (error == null) {
      // Also covers the guard case where login was pushed over another route.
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
    // One login for every account type; the server's answer decides which portal opens.
    return Scaffold(
      body: FormBody(
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HxBrandHeader(title: s.welcomeBack, subtitle: s.signInSubtitle),
                AppTextField(
                  label: s.mobileOrEmail,
                  controller: _identifier,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.telephoneNumber,
                    AutofillHints.email,
                  ],
                  validator: Validators.identifier,
                ),
                AppTextField(
                  label: s.password,
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  validator: Validators.loginPassword,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pushNamed(context, AppRoutes.forgotPassword),
                    child: Text(s.forgotReset, style: Hx.body),
                  ),
                ),
                if (widget.auth.sessionExpired && _errorId == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.m),
                    child: Text(s.sessionExpired, textAlign: TextAlign.center),
                  ),
                FormError(_errorId),
                HxButton(
                  kind: HxButtonKind.filled,
                  label: s.signIn,
                  busy: _busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, AppRoutes.register),
                  child: Text(s.noAccountCreate, textAlign: TextAlign.center),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.pushNamed(context, AppRoutes.acceptInvite),
                  icon: const Icon(Icons.badge_outlined),
                  label: Text(s.haveInviteCode),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
