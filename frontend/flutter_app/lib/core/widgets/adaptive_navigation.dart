import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'hover_card.dart';

/// One top-level navigation destination.
class NavDestination {
  const NavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Responsive app shell shared by every role.
/// - compact (< 840 dp): bottom NavigationBar
/// - medium/expanded (840–1199 dp): NavigationRail with labels
/// - large (≥ 1200 dp): persistent extended sidebar with the brand header
/// Each destination's page keeps its own AppBar (the top application bar). Switching cross-fades.
class AdaptiveNavigationScaffold extends StatelessWidget {
  const AdaptiveNavigationScaffold({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.body,
    this.brandIcon = Icons.menu_book_rounded,
    this.brandLabel,
  });

  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Page for [selectedIndex]; give it a key that changes with the selection.
  final Widget body;
  final IconData brandIcon;
  final String? brandLabel;

  @override
  Widget build(BuildContext context) {
    final content = AnimatedSwitcher(
      duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.medium,
      switchInCurve: AppMotion.standard,
      switchOutCurve: AppMotion.standard,
      child: body,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < AppBreakpoints.expanded) {
          return Scaffold(
            body: content,
            bottomNavigationBar: _FigmaBottomNav(
              destinations: destinations,
              selectedIndex: selectedIndex,
              onSelected: onSelected,
            ),
          );
        }
        final extended = constraints.maxWidth >= AppBreakpoints.large;
        return Scaffold(
          body: Row(
            children: [
              SafeArea(
                child: NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onSelected,
                  extended: extended,
                  minExtendedWidth: 232,
                  labelType: extended
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: _Brand(
                    icon: brandIcon,
                    label: brandLabel,
                    extended: extended,
                  ),
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Tooltip(message: d.label, child: Icon(d.icon)),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          ),
        );
      },
    );
  }
}

class _FigmaBottomNav extends StatelessWidget {
  const _FigmaBottomNav({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 76,
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                _buildItem(context, destinations[i], i),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItem(BuildContext context, NavDestination d, int index) {
    final selected = index == selectedIndex;
    final isElevated =
        d.icon == Icons.mic_none ||
        d.icon == Icons.mic ||
        d.icon == Icons.document_scanner_outlined ||
        d.icon == Icons.document_scanner;
    final color = selected ? AppColors.primary : AppColors.textMuted;

    return Expanded(
      child: HoverLift(
        scale: isElevated ? 1.08 : 1.04,
        child: InkWell(
          onTap: () => onSelected(index),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isElevated)
                Transform.translate(
                  offset: const Offset(0, -10),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: selected
                            ? const [AppColors.primaryDark, AppColors.primaryDeep]
                            : const [AppColors.primary, AppColors.primaryDark],
                      ),
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(
                            alpha: selected ? 0.38 : 0.24,
                          ),
                          blurRadius: selected ? 14 : 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      selected ? d.selectedIcon : d.icon,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primaryLight
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    selected ? d.selectedIcon : d.icon,
                    color: color,
                    size: 22,
                  ),
                ),
              if (!isElevated) const SizedBox(height: 2),
              Transform.translate(
                offset: isElevated ? const Offset(0, -6) : Offset.zero,
                child: Text(
                  d.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isElevated ? AppColors.primary : color,
                    fontWeight: selected || isElevated
                        ? FontWeight.w600
                        : FontWeight.w500,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({
    required this.icon,
    required this.label,
    required this.extended,
  });

  final IconData icon;
  final String? label;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final mark = Icon(
      icon,
      color: AppColors.primary,
      size: AppIconSize.l,
      semanticLabel: label,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: extended && label != null
          ? SizedBox(
              width: 200,
              child: Row(
                children: [
                  mark,
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Text(
                      label!,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            )
          : mark,
    );
  }
}
