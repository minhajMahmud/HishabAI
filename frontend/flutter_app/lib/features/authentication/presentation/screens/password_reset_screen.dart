import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../providers/auth_controller.dart';

/// SCR-AUTH-04 Password reset — FR-AUTH-03.
class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    for (final c in [_code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.auth.resetPassword(_code.text, _password.text);
    if (!mounted) return;
    if (error == null) {
      final done = AppStrings.of(context).passwordResetDone;
      showHxToast(context, done);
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
      appBar: AppBar(title: Text(s.newPassword)),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HxFormHeader(
                icon: Icons.password,
                caption: s.codeSentTo(widget.auth.resetIdentifier ?? ''),
              ),
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.verificationCode),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.codeRequired : null,
              ),
              const SizedBox(height: AppSpacing.l),
              AppTextField(
                label: s.newPassword,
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
              FormError(_errorId),
              HxButton(
                kind: HxButtonKind.filled,
                label: s.resetPassword,
                busy: _busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
