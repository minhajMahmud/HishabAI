import 'package:material_ui/material_ui.dart';

import '../../features/shop_profile/domain/entities/shop_member.dart';
import '../localization/app_strings.dart';

// Open book and box from cupertino_icons; Material has no such outlines.
const _book = IconData(
  0xf3e7,
  fontFamily: 'CupertinoIcons',
  fontPackage: 'cupertino_icons',
);
const _bookFill = IconData(
  0xf3e8,
  fontFamily: 'CupertinoIcons',
  fontPackage: 'cupertino_icons',
);
const _box = IconData(
  0xf61b,
  fontFamily: 'CupertinoIcons',
  fontPackage: 'cupertino_icons',
);
const _boxFill = IconData(
  0xf61c,
  fontFamily: 'CupertinoIcons',
  fontPackage: 'cupertino_icons',
);

/// Portals (docs/requirements/srs_amendment_roles.md). Public registration creates a shopOwner (shop keeper,
/// who creates a shop), a customer, or a merchant (a supplier; read-only portal like the customer's); workers join
/// by an owner's invitation; admins are provisioned server-side. A worker's permissions come from the shop.
enum AppRole { shopOwner, worker, customer, merchant, admin }

/// Top-level navigation destinations.
enum AppSection {
  dashboard,
  workerHome,
  transactions,
  voice,
  invoices,
  khata,
  inventory,
  more,
  // Customer portal
  customerHome,
  purchases,
  customerLedger,
  profile,
}

/// Entries of the "More" menu, grouped by [MenuGroup].
enum MenuEntry {
  transactions,
  scanInvoice,
  inventory,
  suppliers,
  paymentHistory,
  paymentRequests,
  paymentMethods,
  finance,
  reports,
  insights,
  cashFlowForecast,
  notifications,
  dataAndBackup,
  shopProfile,
  workers,
  settings,
}

enum MenuGroup { shop, business, analysis, account }

/// Single source of truth for what each role may navigate to. Screens not listed for a role are not
/// reachable from its shell; server-side shop ownership checks still apply (ADR-009).
abstract final class RoleNavigation {
  static List<AppSection> sectionsFor(AppRole role) => switch (role) {
    // Figma BottomNav: হোম, খাতা, ভয়েস (centre), স্টক, আরও. Transactions and invoice scan live in More.
    AppRole.shopOwner => const [
      AppSection.dashboard,
      AppSection.khata,
      AppSection.voice,
      AppSection.inventory,
      AppSection.more,
    ],
    // AR-WORK-06: daily operations first; no owner dashboard, finance or worker administration.
    // Same bar as the owner; transactions live in More.
    AppRole.worker => const [
      AppSection.workerHome,
      AppSection.khata,
      AppSection.voice,
      AppSection.inventory,
      AppSection.more,
    ],
    // Linking by verified mobile number (decided 2026-12-02); online payment is shown as "coming soon".
    // Merchant: the same read-only portal, fed from the shops' supplier records.
    AppRole.customer || AppRole.merchant => const [
      AppSection.customerHome,
      AppSection.purchases,
      AppSection.customerLedger,
      AppSection.profile,
    ],
    // The Admin Portal has its own shell (AdminShell); shop navigation never applies.
    AppRole.admin => const [],
  };

  /// [permissions] matter only for workers: menu entries they cannot use are not shown.
  static Map<MenuGroup, List<MenuEntry>> menuFor(
    AppRole role, [
    Set<String> permissions = const {},
  ]) => switch (role) {
    AppRole.shopOwner => const {
      MenuGroup.shop: [MenuEntry.shopProfile, MenuEntry.paymentMethods, MenuEntry.workers],
      MenuGroup.business: [
        MenuEntry.transactions,
        MenuEntry.scanInvoice,
        MenuEntry.suppliers,
        MenuEntry.paymentHistory,
        MenuEntry.paymentRequests,
      ],
      MenuGroup.analysis: [
        MenuEntry.finance,
        MenuEntry.reports,
        MenuEntry.insights,
        MenuEntry.cashFlowForecast,
        MenuEntry.notifications,
      ],
      MenuGroup.account: [MenuEntry.dataAndBackup, MenuEntry.settings],
    },
    // Logout (FR-AUTH-04) sits at the foot of the More page.
    AppRole.worker => {
      MenuGroup.business: [
        MenuEntry.transactions,
        if (permissions.contains(ShopPermission.invoices))
          MenuEntry.scanInvoice,
        MenuEntry.suppliers,
        MenuEntry.paymentHistory,
        if (permissions.contains(ShopPermission.payments))
          MenuEntry.paymentRequests,
      ],
      MenuGroup.analysis: [
        if (permissions.contains(ShopPermission.reports)) MenuEntry.reports,
        MenuEntry.notifications,
      ],
      MenuGroup.account: [MenuEntry.settings],
    }..removeWhere((_, entries) => entries.isEmpty),
    AppRole.customer || AppRole.merchant || AppRole.admin => const {},
  };

  static bool canOpen(
    AppRole role,
    MenuEntry entry, [
    Set<String> permissions = const {},
  ]) => menuFor(
    role,
    permissions,
  ).values.any((entries) => entries.contains(entry));

  static (IconData, IconData, String) destination(
    AppSection section,
    AppStrings s,
  ) => switch (section) {
    AppSection.dashboard => (Icons.home_outlined, Icons.home, s.home),
    AppSection.workerHome => (Icons.home_outlined, Icons.home, s.home),
    AppSection.transactions => (
      Icons.receipt_long_outlined,
      Icons.receipt_long,
      s.transactions,
    ),
    AppSection.voice => (Icons.mic_none, Icons.mic, s.voice),
    AppSection.invoices => (
      Icons.document_scanner_outlined,
      Icons.document_scanner,
      s.isBn ? 'চালান' : 'Invoice',
    ),
    AppSection.khata => (_book, _bookFill, s.khata),
    AppSection.inventory => (_box, _boxFill, s.isBn ? 'স্টক' : 'Stock'),
    AppSection.more => (Icons.more_horiz, Icons.more_horiz, s.more),
    AppSection.customerHome => (Icons.home_outlined, Icons.home, s.home),
    AppSection.purchases => (
      Icons.shopping_bag_outlined,
      Icons.shopping_bag,
      s.purchases,
    ),
    AppSection.customerLedger => (
      Icons.menu_book_outlined,
      Icons.menu_book,
      s.myLedger,
    ),
    AppSection.profile => (Icons.person_outline, Icons.person, s.profile),
  };
}
