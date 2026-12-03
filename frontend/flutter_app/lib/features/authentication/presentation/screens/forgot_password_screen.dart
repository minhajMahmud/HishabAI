import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../providers/auth_controller.dart';

/// SCR-AUTH-03 Forgot password — FR-AUTH-03 (delivery channel open: AMB-03).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    _identifier.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.auth.requestPasswordReset(_identifier.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pushReplacementNamed(context, AppRoutes.resetPassword);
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
      appBar: AppBar(title: Text(s.recoverPassword)),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.recoverIntro),
              const SizedBox(height: AppSpacing.xl),
              AppTextField(
                label: s.mobileOrEmail,
                controller: _identifier,
                keyboardType: TextInputType.emailAddress,
                validator: Validators.identifier,
              ),
              FormError(_errorId),
              AppButton(label: s.sendCode, busy: _busy, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
