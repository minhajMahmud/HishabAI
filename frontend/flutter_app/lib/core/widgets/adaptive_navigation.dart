import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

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
            bottomNavigationBar: NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelected,
              destinations: [
                for (final d in destinations)
                  NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: d.label,
                    tooltip: d.label,
                  ),
              ],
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
