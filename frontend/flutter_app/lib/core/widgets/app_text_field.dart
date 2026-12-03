import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';

/// Text field whose [validator] returns an SRS error ID; the message is shown under the field (NFR-18.3).
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.validator,
    this.keyboardType,
    this.obscureText = false,
    this.helperText,
    this.maxLines = 1,
    this.autofillHints,
  });

  final String label;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscureText;
  final String? helperText;
  final int maxLines;
  final Iterable<String>? autofillHints;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscureText = widget.obscureText;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: widget.controller,
        keyboardType: widget.keyboardType,
        obscureText: _obscureText,
        maxLines: widget.maxLines,
        autofillHints: widget.autofillHints,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helperText,
          helperMaxLines: 3,
          errorMaxLines: 3,
          suffixIcon: widget.obscureText
              ? IconButton(
                  tooltip: _obscureText
                      ? strings.showPassword
                      : strings.hidePassword,
                  onPressed: () => setState(() => _obscureText = !_obscureText),
                  icon: Icon(
                    _obscureText ? Icons.visibility : Icons.visibility_off,
                  ),
                )
              : null,
        ),
        validator: widget.validator == null
            ? null
            : (v) => strings.errorOrNull(widget.validator!(v)),
      ),
    );
  }
}
