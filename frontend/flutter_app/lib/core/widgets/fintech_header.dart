import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'money_text.dart';
import 'motion.dart';

/// Rounded-bottom FinTech gradient header with optional overlapping hero summary card.
/// Inspired by Digital Khata & Material 3 elevated hero patterns using HishabAI's crimson palette.
class FintechHeader extends StatelessWidget {
  const FintechHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.badgeIcon = Icons.store_outlined,
    this.badgeLabel,
    this.statusLabel,
    this.statusColor,
    this.onStatusTap,
    this.actions = const [],
    this.headline,
    this.dateLabel,
    this.summaryCard,
  });

  final String title;
  final String? subtitle;
  final IconData badgeIcon;
  final String? badgeLabel;
  final String? statusLabel;
  final Color? statusColor;
  final VoidCallback? onStatusTap;
  final List<Widget> actions;
  final String? headline;
  final String? dateLabel;
  final Widget? summaryCard;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasSummary = summaryCard != null;
    final headerContent = Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppRadius.header),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            AppColors.primaryDark,
            AppColors.primaryDeep,
          ],
          stops: [0.0, 0.6, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            left: -20,
            bottom: -36,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.l,
                AppSpacing.m,
                AppSpacing.l,
                hasSummary ? 56.0 : AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.m),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.20),
                          ),
                        ),
                        child: Icon(badgeIcon, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (badgeLabel != null)
                              Text(
                                badgeLabel!,
                                style: text.labelSmall?.copyWith(
                                  color: Colors.white70,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            Text(
                              title,
                              style: text.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (statusLabel != null) ...[
                        _HeaderStatusPill(
                          label: statusLabel!,
                          dotColor: statusColor ?? const Color(0xFF6EE7B7),
                          onTap: onStatusTap,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      ...actions,
                    ],
                  ),
                  if (headline != null || subtitle != null) ...[
                    const SizedBox(height: AppSpacing.l),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (subtitle != null)
                                Text(
                                  subtitle!,
                                  style: text.bodyMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.80),
                                  ),
                                ),
                              if (headline != null)
                                Text(
                                  headline!,
                                  style: text.headlineSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (dateLabel != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  dateLabel!,
                                  style: text.labelSmall?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.m),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppRadius.l),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Icon(
                            badgeIcon,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (!hasSummary) return headerContent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        headerContent,
        Transform.translate(
          offset: const Offset(0, -36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            child: summaryCard,
          ),
        ),
      ],
    );
  }
}

class _HeaderStatusPill extends StatelessWidget {
  const _HeaderStatusPill({
    required this.label,
    required this.dotColor,
    this.onTap,
  });

  final String label;
  final Color dotColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? pill
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: pill,
          );
  }
}

/// Elevated FinTech split summary card: Receivable (left) vs Payable (right) + primary bottom metric.
class ReceivablePayableCard extends StatelessWidget {
  const ReceivablePayableCard({
    super.key,
    required this.leftLabel,
    required this.leftSubtitle,
    required this.leftPaisa,
    required this.rightLabel,
    required this.rightSubtitle,
    required this.rightPaisa,
    this.bottomLabel,
    this.bottomPaisa,
    this.bottomActionLabel,
    this.onBottomAction,
  });

  final String leftLabel;
  final String leftSubtitle;
  final int leftPaisa;
  final String rightLabel;
  final String rightSubtitle;
  final int rightPaisa;
  final String? bottomLabel;
  final int? bottomPaisa;
  final String? bottomActionLabel;
  final VoidCallback? onBottomAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.outline),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _HalfMetric(
                    dotColor: AppColors.success,
                    label: leftLabel,
                    subtitle: leftSubtitle,
                    paisa: leftPaisa,
                    amountColor: AppColors.success,
                  ),
                ),
                const VerticalDivider(width: AppSpacing.xl),
                Expanded(
                  child: _HalfMetric(
                    dotColor: AppColors.due,
                    label: rightLabel,
                    subtitle: rightSubtitle,
                    paisa: rightPaisa,
                    amountColor: AppColors.due,
                  ),
                ),
              ],
            ),
          ),
          if (bottomLabel != null && bottomPaisa != null) ...[
            const Divider(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bottomLabel!,
                        style: text.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedNumberText(
                        value: bottomPaisa!,
                        format: formatMoney,
                        style: AppTypography.money(text.titleLarge)
                            ?.copyWith(color: AppColors.text),
                      ),
                    ],
                  ),
                ),
                if (bottomActionLabel != null && onBottomAction != null)
                  TextButton.icon(
                    onPressed: onBottomAction,
                    icon: const Icon(Icons.north_east, size: 16),
                    label: Text(bottomActionLabel!),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HalfMetric extends StatelessWidget {
  const _HalfMetric({
    required this.dotColor,
    required this.label,
    required this.subtitle,
    required this.paisa,
    required this.amountColor,
  });

  final Color dotColor;
  final String label;
  final String subtitle;
  final int paisa;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: text.labelMedium?.copyWith(color: AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedNumberText(
            value: paisa,
            format: formatMoney,
            style: AppTypography.money(text.titleLarge)
                ?.copyWith(color: amountColor),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: text.labelSmall?.copyWith(color: AppColors.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
