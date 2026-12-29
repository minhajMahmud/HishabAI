import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// One top-level navigation destination.
class NavDestination {
  const NavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.barLabel,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Longer wording for the phone bar ("ভয়েস এন্ট্রি"); defaults to [label].
  final String? barLabel;
}

/// Responsive app shell shared by every role.
/// - compact (< 840 dp, phones): fixed bottom bar with the Voice button raised in the centre
/// - wide (≥ 840 dp, tablet/web): persistent left sidebar with the brand header
/// Each tab has its own Navigator, so pages a tab pushes keep the bar/sidebar visible.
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
    this.onGenerateRoute,
  });

  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Page for [selectedIndex]; give it a key that changes with the selection.
  final Widget body;
  final IconData brandIcon;
  final String? brandLabel;

  /// Named pages (settings, shop profile) open inside the tab, so the bar/sidebar stays.
  final RouteFactory? onGenerateRoute;

  @override
  Widget build(BuildContext context) {
    final content = AnimatedSwitcher(
      duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.medium,
      switchInCurve: AppMotion.standard,
      switchOutCurve: AppMotion.standard,
      child: _TabNavigator(
        key: body.key,
        onGenerateRoute: onGenerateRoute,
        child: body,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < AppBreakpoints.expanded) {
          return Scaffold(
            body: content,
            bottomNavigationBar: AppBottomNav(
              destinations: destinations,
              selectedIndex: selectedIndex,
              onSelected: onSelected,
            ),
          );
        }
        return Scaffold(
          body: Row(
            children: [
              _SideBar(
                brand: _Brand(icon: brandIcon, label: brandLabel),
                destinations: destinations,
                selectedIndex: selectedIndex,
                onSelected: onSelected,
              ),
              const VerticalDivider(width: 1),
              // Own semantics container: a page's BlockSemantics (e.g. under a dialog or the route's
              // scope) must not hide the sidebar from screen readers.
              Expanded(child: Semantics(container: true, child: content)),
            ],
          ),
        );
      },
    );
  }
}

/// A tab's own Navigator: pushed pages stay inside the shell, so the nav never scrolls or disappears.
/// System back pops this stack first; dialogs still use the root navigator.
class _TabNavigator extends StatefulWidget {
  const _TabNavigator({super.key, required this.child, this.onGenerateRoute});

  final Widget child;
  final RouteFactory? onGenerateRoute;

  @override
  State<_TabNavigator> createState() => _TabNavigatorState();
}

class _TabNavigatorState extends State<_TabNavigator> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler<Object?>(
    onPopWithResult: (_) => _navigator.currentState?.maybePop(),
    child: Navigator(
      key: _navigator,
      // Same page type and key on every build, so the root page updates in place and pushed pages stay.
      pages: [MaterialPage<void>(child: widget.child)],
      onDidRemovePage: (_) {},
      onGenerateRoute: widget.onGenerateRoute,
    ),
  );
}

/// Wide-screen navigation: the whole row of the selected page is tinted.
class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.brand,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final Widget brand;
  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    child: SafeArea(
      child: SizedBox(
        width: 240,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            brand,
            for (final (i, d) in destinations.indexed) _item(d, i),
          ],
        ),
      ),
    ),
  );

  Widget _item(NavDestination d, int i) {
    final selected = i == selectedIndex;
    final color = selected ? AppColors.primaryDark : AppColors.textMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.primaryLight : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelected(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  Icon(selected ? d.selectedIcon : d.icon, color: color),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Text(
                      d.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: color,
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
  }
}

/// Phone bottom navigation: rounded white bar, tinted tile on the selected page, raised voice button.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      boxShadow: [
        BoxShadow(
          color: Color(0x1F4A1FC3),
          blurRadius: 16,
          offset: Offset(0, -3),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 72,
        child: Row(
          children: [for (final (i, d) in destinations.indexed) _item(d, i)],
        ),
      ),
    ),
  );

  Widget _item(NavDestination d, int index) {
    final selected = index == selectedIndex;
    final raised = d.icon == Icons.mic_none && !selected;
    final color = selected ? AppColors.primary : AppColors.text;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: _BarTile(
            selected: selected,
            onTap: () => onSelected(index),
            child: Column(
              mainAxisAlignment: raised
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.center,
              children: [
                if (raised)
                  // Taller than its slot on purpose: the button stands out above the bar.
                  const SizedBox(
                    height: 34,
                    child: OverflowBox(
                      minHeight: 62,
                      maxHeight: 62,
                      alignment: Alignment.bottomCenter,
                      child: _MicButton(),
                    ),
                  )
                else
                  Icon(d.icon, color: color, size: 26),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    d.barLabel ?? d.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
                if (raised) const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton();

  @override
  Widget build(BuildContext context) => Container(
    width: 62,
    height: 62,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: AppColors.brandGradient,
      border: Border.all(color: AppColors.surface, width: 5),
    ),
    child: const Icon(Icons.mic, color: Colors.white, size: 28),
  );
}

/// Bar tile that lets the raised mic paint outside its bounds.
class _BarTile extends StatelessWidget {
  const _BarTile({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: selected ? AppColors.primaryLight : null,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand({required this.icon, required this.label});

  final IconData icon;
  final String? label;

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
      child: label != null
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
