import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Full-width primary (filled) or secondary (outlined) button with a busy state.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);
    final action = busy ? null : onPressed;
    return PressFeedback(
      enabled: action != null,
      child: SizedBox(
        width: double.infinity,
        child: outlined
            ? OutlinedButton(onPressed: action, child: child)
            : FilledButton(onPressed: action, child: child),
      ),
    );
  }
}
