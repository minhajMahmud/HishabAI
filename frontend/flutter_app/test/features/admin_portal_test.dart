import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/widgets/adaptive_navigation.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/features/admin/data/admin_repository.dart';
import 'package:hishab_ai/features/admin/presentation/admin_shell.dart';
import 'package:hishab_ai/features/authentication/domain/entities/app_user.dart';
import 'package:material_ui/material_ui.dart';

const en = AppStrings.en;

class _FakeAdmin implements AdminRepository {
  final statusCalls = <(String, bool, String)>[];
  final userQueries = <AdminQuery>[];
  final shopQueries = <AdminQuery>[];
  var _active = true;

  @override
  Future<AdminSummary> summary() async => const AdminSummary(
    usersTotal: 7,
    usersActive: 6,
    usersInactive: 1,
    owners: 3,
    workers: 2,
    customers: 2,
    shopsTotal: 3,
    shopsActive: 3,
    shopsSuspended: 0,
    newOwners30d: 1,
    shopsByMonth: [('2026-11', 2), ('2026-12', 1)],
  );

  @override
  Future<List<AdminUser>> users([AdminQuery query = const AdminQuery()]) async {
    userQueries.add(query);
    return _users();
  }

  List<AdminUser> _users() => [
    AdminUser(
      id: 'u1',
      fullName: 'Rahim',
      mobile: '01712345678',
      role: 'owner',
      isActive: _active,
      createdAt: DateTime(2026, 11, 1),
      shopName: 'Rahim Store',
      shopRole: 'owner',
    ),
  ];

  @override
  Future<List<AdminAuditEntry>> userActivity(String userId) async => [
    AdminAuditEntry(createdAt: DateTime(2026, 11, 1), action: 'register'),
  ];

  @override
  Future<AdminUser> setUserActive(
    String userId,
    bool active,
    String reason,
  ) async {
    statusCalls.add((userId, active, reason));
    _active = active;
    return _users().single;
  }

  @override
  Future<List<AdminShop>> shops([AdminQuery query = const AdminQuery()]) async {
    shopQueries.add(query);
    return const [];
  }

  @override
  Future<List<AdminAuditEntry>> shopActivity(String shopId) async => const [];

  @override
  Future<AdminShop> setShopActive(String shopId, bool active, String reason) =>
      throw UnimplementedError();

  @override
  Future<List<AdminAuditEntry>> auditLog({int offset = 0}) async => const [];

  @override
  Future<PlatformHealth> health() async => PlatformHealth(
    checkedAt: DateTime(2026, 12, 3, 10),
    services: const [
      ServiceHealth(name: 'database', status: 'ok', detail: '2 ms'),
      ServiceHealth(name: 'ocr', status: 'unavailable', detail: 'tesseract'),
    ],
  );
}

Widget _shell(AdminRepository repository) => MaterialApp(
  locale: const Locale('en'),
  home: AdminShell(
    user: const AppUser(
      id: 'a1',
      fullName: 'Admin',
      mobile: '01999999999',
      role: AppRole.admin,
      phoneVerified: true,
    ),
    repository: repository,
    locale: ValueNotifier(const Locale('en')),
    onLogout: () async {},
  ),
);

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(780, 1600);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets('overview shows server figures and its own navigation', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(_FakeAdmin()));
    await tester.pumpAndSettle();
    expect(find.text(en.totalUsers), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(en.adminNoFinanceNote),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(en.adminNoFinanceNote), findsOneWidget);
    final nav = find.byType(AppBottomNav);
    for (final label in [
      en.overview,
      en.users,
      en.shops,
      en.auditLog,
      en.system,
    ]) {
      expect(
        find.descendant(of: nav, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.text(en.khata), findsNothing);
  });

  testWidgets('suspending a user requires a reason and sends it', (
    tester,
  ) async {
    final repo = _FakeAdmin();
    await tester.pumpWidget(_shell(repo));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNav),
        matching: find.text(en.users),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rahim'));
    await tester.pumpAndSettle();
    expect(find.text('register'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, en.suspend));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, en.suspend).last);
    await tester.pumpAndSettle();
    expect(find.text(en.reasonRequired), findsOneWidget);
    expect(repo.statusCalls, isEmpty);

    await tester.enterText(find.byType(TextFormField), 'fraud report');
    await tester.tap(find.widgetWithText(FilledButton, en.suspend).last);
    await tester.pumpAndSettle();
    expect(repo.statusCalls, [('u1', false, 'fraud report')]);
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text(en.statusSuspended),
      ),
      findsOneWidget,
    );
  });

  testWidgets('without a backend the portal shows an error, not numbers', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(const UnavailableAdminRepository()));
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-SYNC-002')), findsOneWidget);
    expect(find.text(en.totalUsers), findsNothing);
  });

  Future<void> openSection(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNav),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('status filter is sent to the server and resets paging', (
    tester,
  ) async {
    final repo = _FakeAdmin();
    await tester.pumpWidget(_shell(repo));
    await tester.pumpAndSettle();
    await openSection(tester, en.users);
    final chip = find.widgetWithText(ChoiceChip, en.statusSuspended);
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(repo.userQueries.last.active, isFalse);
    expect(repo.userQueries.last.offset, 0);
    // One short page: no pager.
    expect(find.text(en.previousPage), findsNothing);
  });

  testWidgets('each overview figure opens its filtered list', (tester) async {
    final repo = _FakeAdmin();
    await tester.pumpWidget(_shell(repo));
    await tester.pumpAndSettle();
    final grid = find.byType(GridView);
    Future<void> tapCard(String label) async {
      final card = find.descendant(of: grid, matching: find.text(label));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
    }

    for (final (label, kind, active) in <(String, String?, bool?)>[
      (en.totalUsers, null, null),
      (en.activeUsers, null, true),
      (en.suspendedUsers, null, false),
      (en.shopOwners, 'owner', null),
      (en.workers, 'worker', null),
      (en.customersLabel, 'customer', null),
      (en.newMerchants30d, 'owner', null),
    ]) {
      await tapCard(label);
      final q = repo.userQueries.last;
      expect((q.kind, q.active), (kind, active), reason: label);
      expect(q.from != null, label == en.newMerchants30d, reason: label);
      await openSection(tester, en.overview);
    }
    for (final (label, active) in [
      (en.totalShops, null),
      (en.suspendedShops, false),
    ]) {
      await tapCard(label);
      expect(repo.shopQueries.last.active, active, reason: label);
      await openSection(tester, en.overview);
    }

    // The navigation itself opens the list without the card's filter.
    await openSection(tester, en.shops);
    expect(repo.shopQueries.last.active, isNull);
  });

  testWidgets('system section shows live checks, including failures', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(_FakeAdmin()));
    await tester.pumpAndSettle();
    await openSection(tester, en.system);
    expect(find.text(en.serviceName('database')), findsOneWidget);
    expect(find.text('${en.healthStatus('ok')} · 2 ms'), findsOneWidget);
    expect(
      find.text('${en.healthStatus('unavailable')} · tesseract'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
