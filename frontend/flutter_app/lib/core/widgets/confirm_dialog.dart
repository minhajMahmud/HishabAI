import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import 'hishab_ui.dart';

/// Asks before an irreversible or sensitive action (NFR-18.2). Resolves true on confirm.
/// Figma popup: tinted warning circle, 20/700 title, muted body, stacked confirm + cancel.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String message,
  required String confirmLabel,
  String? title,
  bool danger = false,
}) async {
  final strings = AppStrings.of(context);
  final result = await showDialog<bool>(
    context: context,
    barrierColor: AppColors.primaryDeep.withValues(alpha: 0.7),
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: danger ? Hx.dueTint : Hx.warnTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 28,
                  color: danger ? AppColors.due : AppColors.warning,
                ),
              ),
              const SizedBox(height: 20),
              if (title != null) ...[
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: title == null ? 16 : 14,
                  color: title == null ? AppColors.text : AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              HxButton(
                label: confirmLabel,
                height: 44,
                kind: danger ? HxButtonKind.danger : HxButtonKind.filled,
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              HxButton(
                label: strings.cancel,
                height: 44,
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}
