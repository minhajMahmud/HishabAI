import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/routing/home_shell.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop_member.dart';
import 'package:hishab_ai/core/theme/app_theme.dart';
import 'package:hishab_ai/core/widgets/adaptive_navigation.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

Future<void> pumpShell(
  WidgetTester tester,
  AppRole role,
  Size size, {
  Set<String> permissions = const {...ShopPermission.all},
  RouteFactory? onGenerateRoute,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      locale: const Locale('en'),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: HomeShell(
        shopId: 'shop-1',
        shopName: 'Rahim Store',
        openingCashPaisa: 0,
        operations: MerchantOperationsController(
          FakeMerchantOperationsRepository(),
        )..permissions = permissions,
        onReauthenticate: (_) async => null,
        role: role,
        onGenerateRoute: onGenerateRoute,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('role configuration follows the approved portal mapping', () {
    // Figma BottomNav order: Home, Khata, Voice (centre), Stock, More.
    expect(RoleNavigation.sectionsFor(AppRole.shopOwner), [
      AppSection.dashboard,
      AppSection.khata,
      AppSection.voice,
      AppSection.inventory,
      AppSection.more,
    ]);
    // Moved off the bar, still reachable from More.
    expect(
      RoleNavigation.canOpen(AppRole.shopOwner, MenuEntry.transactions),
      isTrue,
    );
    expect(
      RoleNavigation.canOpen(AppRole.shopOwner, MenuEntry.scanInvoice),
      isTrue,
    );
    final worker = RoleNavigation.sectionsFor(AppRole.worker);
    // Same bar as the owner, with the worker's own home.
    expect(worker, [
      AppSection.workerHome,
      AppSection.khata,
      AppSection.voice,
      AppSection.inventory,
      AppSection.more,
    ]);
    // Like the owner, every worker reaches these.
    for (final entry in [MenuEntry.transactions, MenuEntry.notifications]) {
      expect(RoleNavigation.canOpen(AppRole.worker, entry), isTrue);
    }
    const everything = {...ShopPermission.all};
    // Owner-only even when a worker holds every permission.
    for (final ownerOnly in [
      MenuEntry.finance,
      MenuEntry.insights,
      MenuEntry.cashFlowForecast,
      MenuEntry.shopProfile,
      MenuEntry.dataAndBackup,
      MenuEntry.workers,
      MenuEntry.scanInvoice,
    ]) {
      expect(
        RoleNavigation.canOpen(AppRole.worker, ownerOnly, everything),
        isFalse,
        reason: '$ownerOnly',
      );
      expect(RoleNavigation.canOpen(AppRole.shopOwner, ownerOnly), isTrue);
    }
    // Granted per worker.
    for (final (entry, needs) in [
      (MenuEntry.reports, {ShopPermission.reports}),
    ]) {
      expect(RoleNavigation.canOpen(AppRole.worker, entry), isFalse);
      expect(RoleNavigation.canOpen(AppRole.worker, entry, needs), isTrue);
    }
    expect(RoleNavigation.sectionsFor(AppRole.admin), isEmpty);
    expect(RoleNavigation.sectionsFor(AppRole.customer), [
      AppSection.customerHome,
      AppSection.purchases,
      AppSection.customerLedger,
      AppSection.profile,
    ]);
    expect(RoleNavigation.menuFor(AppRole.customer), isEmpty);
  });

  testWidgets('phone: owner bottom bar stays visible on pushed pages', (
    tester,
  ) async {
    await pumpShell(tester, AppRole.shopOwner, const Size(390, 844));
    expect(find.byType(AppBottomNav), findsOneWidget);
    for (final label in [en.home, en.khata, en.voiceEntry, 'Stock', en.more]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    await tester.tap(find.text(en.more).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.sectionBusiness));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.transactions));
    await tester.pumpAndSettle();
    // Transaction list was pushed, yet the bar is still there.
    expect(find.text('Stock'), findsOneWidget);
  });

  testWidgets('tablet and desktop: always an extended left sidebar', (
    tester,
  ) async {
    await pumpShell(tester, AppRole.shopOwner, const Size(1000, 800));
    expect(find.byType(AppBottomNav), findsNothing);
    expect(find.text(en.voice), findsOneWidget);

    await pumpShell(tester, AppRole.shopOwner, const Size(1400, 900));
    expect(find.byType(AppBottomNav), findsNothing);
    expect(find.text(en.voice), findsOneWidget);
    expect(
      find.text('Rahim Store'),
      findsWidgets,
    ); // brand header in the sidebar
  });

  testWidgets('worker portal hides owner-only and ungranted areas', (
    tester,
  ) async {
    await pumpShell(
      tester,
      AppRole.worker,
      const Size(390, 844),
      permissions: {...ShopPermission.defaults},
    );
    // Owner's bar (voice in the centre); no owner dashboard figures.
    expect(find.text(en.finance), findsNothing);
    expect(find.text(en.voiceEntry), findsOneWidget);
    await tester.tap(find.text(en.more).last);
    await tester.pumpAndSettle();
    expect(find.text(en.sectionShop), findsNothing);
    await tester.tap(find.text(en.sectionBusiness));
    await tester.tap(find.text(en.sectionAccount));
    await tester.pumpAndSettle();
    expect(find.text(en.suppliers), findsOneWidget);
    expect(find.text(en.settings), findsOneWidget);
    for (final hidden in [
      en.finance,
      en.reports,
      en.insights,
      en.shopProfile,
      en.scanInvoice,
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
  });

  testWidgets('owner shell never renders the customer portal', (tester) async {
    await pumpShell(tester, AppRole.customer, const Size(390, 844));
    expect(find.text(en.portalNotAvailable), findsOneWidget);
    expect(find.text(en.more), findsNothing);
  });

  testWidgets('desktop: sidebar works from inner pages and settings', (
    tester,
  ) async {
    await pumpShell(
      tester,
      AppRole.shopOwner,
      const Size(1400, 900),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: Text('page ${settings.name}')),
      ),
    );
    await tester.tap(find.text(en.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.sectionAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.settings));
    await tester.pumpAndSettle();
    // Settings opened inside the tab: the sidebar is still there.
    expect(find.textContaining('page '), findsOneWidget);
    expect(find.text(en.home), findsOneWidget);

    // Tapping the open tab again goes back to its first page.
    await tester.tap(find.text(en.more));
    await tester.pumpAndSettle();
    expect(find.textContaining('page '), findsNothing);
    expect(find.text(en.sectionAccount), findsOneWidget);

    await tester.tap(find.text(en.home));
    await tester.pumpAndSettle();
    expect(find.text(en.sectionAccount), findsNothing);
  });
}
