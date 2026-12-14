import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/form_error.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../providers/auth_controller.dart';

/// Shop worker joins (AR-WORK-02): mobile + the owner's one-time invitation code + a password they choose.
/// The owner never sees this password. Success signs the worker in to the shop that invited them.
class AcceptInviteScreen extends StatefulWidget {
  const AcceptInviteScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends State<AcceptInviteScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _errorId;

  @override
  void dispose() {
    for (final c in [_mobile, _code, _password, _confirm]) {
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
    final error = await widget.auth.acceptInvitation(
      mobile: _mobile.text,
      code: _code.text,
      password: _password.text,
    );
    if (!mounted) return;
    if (error == null) {
      // Signed in: the gate under this route now shows the worker's shop.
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
      appBar: AppBar(title: Text(s.joinShop)),
      body: FormBody(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HxFormHeader(
                icon: Icons.storefront_outlined,
                caption: s.joinShopHelp,
              ),
              AppTextField(
                label: s.mobile,
                controller: _mobile,
                keyboardType: TextInputType.phone,
                validator: Validators.mobile,
              ),
              AppTextField(
                label: s.inviteCode,
                controller: _code,
                keyboardType: TextInputType.number,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.codeRequired : null,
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
              FormError(_errorId),
              HxButton(
                kind: HxButtonKind.filled,
                label: s.joinShop,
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
