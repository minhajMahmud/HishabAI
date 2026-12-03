import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../authentication/presentation/providers/auth_controller.dart';

/// Customer portal gate: the account's mobile number must be verified before any shop records show,
/// because records are matched by that number.
class PhoneVerificationScreen extends StatefulWidget {
  const PhoneVerificationScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<PhoneVerificationScreen> createState() =>
      _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<PhoneVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _errorId = null;
    });
    final error = await widget.auth.requestPhoneVerification();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _errorId = error;
      _sent = error == null || _sent;
    });
    if (error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.of(context).codeSent)));
    }
  }

  Future<void> _verify() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorId = null;
    });
    // On success the gate rebuilds into the customer portal.
    final error = await widget.auth.confirmPhoneVerification(_code.text.trim());
    if (mounted) {
      setState(() {
        _busy = false;
        _errorId = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final user = widget.auth.user!;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.verifyPhoneTitle),
        actions: [
          TextButton(
            onPressed: widget.auth.logout,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(s.logout),
          ),
        ],
      ),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.phonelink_lock_outlined,
                size: AppIconSize.xl,
                color: AppColors.primary,
              ),
              const SizedBox(height: AppSpacing.l),
              Text(
                s.verifyPhoneWhy(user.mobile),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.xl),
              if (_sent) ...[
                AppTextField(
                  label: s.verificationCode,
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  validator: (v) =>
                      RegExp(r'^\d{6}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'ERR-PHONE-002',
                ),
                FormError(_errorId),
                AppButton(label: s.verify, busy: _busy, onPressed: _verify),
                TextButton(
                  onPressed: _busy ? null : _send,
                  child: Text(s.resendCode),
                ),
              ] else ...[
                FormError(_errorId),
                AppButton(label: s.sendCode, busy: _busy, onPressed: _send),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
