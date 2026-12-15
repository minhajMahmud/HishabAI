import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'hover_card.dart';
import 'money_text.dart';
import 'motion.dart';

/// Labelled figure card used on dashboards and summaries.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.paisa,
    this.icon,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;

  /// When set, the amount is shown (and animated) instead of [value].
  final int? paisa;
  final IconData? icon;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = AppTypography.money(theme.textTheme.titleLarge)
        ?.copyWith(color: valueColor ?? AppColors.text);
    return HoverLift(
      scale: 1.02,
      highlightBorder: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: (valueColor ?? AppColors.primary).withValues(
                            alpha: 0.10,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.s),
                        ),
                        child: Icon(
                          icon,
                          size: AppIconSize.s - 2,
                          color: valueColor ?? AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: paisa == null
                      ? Text(value, style: style)
                      : AnimatedNumberText(
                          value: paisa!,
                          format: formatMoney,
                          style: style,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
