import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'hover_card.dart';
import 'motion.dart';

/// Tinted rounded-square quick-action tile used across Owner, Worker, and Customer home screens.
class QuickActionTile extends StatelessWidget {
  const QuickActionTile({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
    this.tint = AppColors.primary,
    this.tooltip,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color tint;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final effectiveColor = enabled ? tint : AppColors.textMuted;
    final tile = HoverLift(
      enabled: enabled,
      scale: 1.05,
      child: PressFeedback(
        enabled: enabled,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.l),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: effectiveColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      border: Border.all(
                        color: effectiveColor.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Icon(icon, color: effectiveColor, size: 20),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: enabled ? AppColors.text : AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (enabled || tooltip == null) return tile;
    return Tooltip(
      message: tooltip!,
      triggerMode: TooltipTriggerMode.tap,
      child: Semantics(
        enabled: false,
        button: true,
        hint: tooltip,
        child: tile,
      ),
    );
  }
}
