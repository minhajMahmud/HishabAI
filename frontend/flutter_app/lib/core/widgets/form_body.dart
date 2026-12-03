import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Scrollable, centred, width-limited body for form screens (phone and tablet).
class FormBody extends StatelessWidget {
  const FormBody({super.key, required this.child, this.maxWidth = 480});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        ),
      ),
    );
  }
}
