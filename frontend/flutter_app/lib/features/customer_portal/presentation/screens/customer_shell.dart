import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/routing/role_navigation.dart';
import '../../../../core/widgets/adaptive_navigation.dart';
import '../../../authentication/domain/entities/app_user.dart';
import '../providers/customer_portal_controller.dart';
import 'customer_home_screen.dart';
import 'customer_ledger_screen.dart';
import 'customer_profile_screen.dart';
import 'customer_purchases_screen.dart';

/// Customer portal shell: destinations from [RoleNavigation] for [AppRole.customer].
class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.user,
    required this.controller,
    required this.locale,
    required this.onLogout,
  });

  final AppUser user;
  final CustomerPortalController controller;
  final ValueNotifier<Locale> locale;
  final Future<void> Function() onLogout;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;
  final _sections = RoleNavigation.sectionsFor(AppRole.customer);

  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  void _open(AppSection section) =>
      setState(() => _index = _sections.indexOf(section));

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final section = _sections[_index];
    return AdaptiveNavigationScaffold(
      selectedIndex: _index,
      onSelected: (i) => setState(() => _index = i),
      brandIcon: Icons.storefront_rounded,
      brandLabel: s.appTitle,
      destinations: [
        for (final item in _sections)
          switch (RoleNavigation.destination(item, s)) {
            (final icon, final selected, final label) => NavDestination(
              icon: icon,
              selectedIcon: selected,
              label: label,
            ),
          },
      ],
      body: KeyedSubtree(
        key: ValueKey(section),
        child: switch (section) {
          AppSection.purchases => CustomerPurchasesScreen(
            controller: widget.controller,
            customerMobile: widget.user.mobile,
          ),
          AppSection.customerLedger => CustomerLedgerScreen(
            controller: widget.controller,
            customerMobile: widget.user.mobile,
          ),
          AppSection.profile => CustomerProfileScreen(
            user: widget.user,
            controller: widget.controller,
            locale: widget.locale,
            onLogout: widget.onLogout,
          ),
          _ => CustomerHomeScreen(
            controller: widget.controller,
            customerMobile: widget.user.mobile,
            customerName: widget.user.fullName,
            onOpenPurchases: () => _open(AppSection.purchases),
            onOpenLedger: () => _open(AppSection.customerLedger),
          ),
        },
      ),
    );
  }
}
