import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';

/// Inline message for a failed submit (server-side error ID). Renders nothing when [errorId] is null.
class FormError extends StatelessWidget {
  const FormError(this.errorId, {super.key});

  final String? errorId;

  @override
  Widget build(BuildContext context) {
    if (errorId == null) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppStrings.of(context).error(errorId!),
              style: TextStyle(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
