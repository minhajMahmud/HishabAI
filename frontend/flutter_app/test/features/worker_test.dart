import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/app.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/widgets/adaptive_navigation.dart';
import 'package:hishab_ai/core/widgets/hishab_ui.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/features/authentication/data/repositories/mock_auth_repository.dart';
import 'package:hishab_ai/features/authentication/domain/entities/app_user.dart';
import 'package:hishab_ai/features/authentication/presentation/providers/auth_controller.dart';
import 'package:hishab_ai/features/authentication/presentation/screens/accept_invite_screen.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/mock_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop_member.dart';
import 'package:hishab_ai/features/shop_profile/presentation/screens/shop_members_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/transaction_details_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const bn = AppStrings.bn;
const en = AppStrings.en;

/// Server stand-in: the signed-in user's shop with [permissions]; workers kept in memory.
class _ServerShops extends MockShopRepository {
  _ServerShops({this.permissions = const {...ShopPermission.all}});

  final Set<String> permissions;
  final staff = <ShopMember>[];

  @override
  Future<Shop?> findByOwner(String userId) async => Shop(
    id: 'shop-1',
    ownerUserId: 'owner-1',
    shopName: 'Rahim Store',
    permissions: permissions,
  );

  @override
  Future<List<ShopMember>> members() async => List.of(staff);

  @override
  Future<ShopMember> addMember({
    required String mobile,
    String? fullName,
    required Set<String> permissions,
    String? designation,
    String? employeeCode,
  }) async {
    if (mobile != '01811111111') {
      throw const ApiException('ERR-MEMBER-001', 400);
    }
    final member = ShopMember(
      userId: 'm1',
      fullName: fullName ?? '',
      mobile: mobile,
      status: MemberStatus.invited,
      permissions: permissions,
      inviteCode: '12345678',
    );
    staff.add(member);
    return member;
  }

  @override
  Future<ShopMember> updateMember(
    String userId, {
    Set<String>? permissions,
    bool? active,
    String? designation,
    String? employeeCode,
  }) async => throw const ApiException('ERR-MEMBER-006', 400);

  @override
  Future<ShopMember> renewInvite(String userId) async {
    final old = staff.single;
    return ShopMember(
      userId: old.userId,
      fullName: old.fullName,
      mobile: old.mobile,
      status: MemberStatus.invited,
      inviteCode: '87654321',
    );
  }

  @override
  Future<void> removeMember(String userId) async =>
      staff.removeWhere((m) => m.userId == userId);
}

class _InvitedAuth extends MockAuthRepository {
  ({String mobile, String code, String password})? accepted;

  @override
  Future<AppUser> acceptInvitation({
    required String mobile,
    required String code,
    required String password,
  }) async {
    accepted = (mobile: mobile, code: code, password: password);
    return AppUser(
      id: 'w1',
      fullName: 'Selim',
      mobile: mobile,
      role: AppRole.worker,
      phoneVerified: true,
    );
  }
}

Future<void> _signInWorker(WidgetTester tester, Set<String> permissions) async {
  final auth = MockAuthRepository();
  await auth.register(
    fullName: 'Selim',
    mobile: '01811111111',
    password: 'Selim@123',
    role: AppRole.worker,
  );
  await auth.logout();
  await tester.pumpWidget(
    HishabApp(
      authRepository: auth,
      shopRepository: _ServerShops(permissions: permissions),
      merchantOperationsRepository: FakeMerchantOperationsRepository(
        customers: const [Customer(id: 'c1', name: 'Karim', duePaisa: 500)],
        transactions: [
          TransactionRecord(
            id: 't1',
            kind: TransactionKind.sale,
            totalPaisa: 500,
            paidPaisa: 0,
            duePaisa: 500,
            occurredAt: DateTime(2026, 12, 1),
            syncStatus: 'SYNCED',
            items: const [],
            paymentMethod: 'CASH',
            partyId: 'c1',
            partyName: 'Karim',
          ),
        ],
      ),
    ),
  );
  await tester.enterText(find.byType(TextFormField).at(0), '01811111111');
  await tester.enterText(find.byType(TextFormField).at(1), 'Selim@123');
  await tester.tap(find.text(bn.signIn));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(720, 1600);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets('worker portal shows only what the owner allowed', (
    tester,
  ) async {
    await _signInWorker(tester, {
      ShopPermission.sales,
      ShopPermission.customers,
    });
    final nav = find.byType(AppBottomNav);
    // Owner's bar: voice in the centre, transactions in More.
    for (final label in [bn.home, bn.khata, bn.voiceEntry, bn.inventory]) {
      expect(
        find.descendant(of: nav, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
    }

    // Home: only granted shortcuts; no money figures without `reports`, no stock alert without `inventory`.
    expect(find.textContaining('Selim'), findsOneWidget); // worker name
    expect(find.text(bn.addSale), findsOneWidget);
    expect(find.text(bn.addCustomer), findsOneWidget);
    for (final hidden in [
      bn.addPurchase,
      bn.addExpense,
      bn.receivePayment,
      bn.addProduct,
      bn.voice,
      bn.todaySales,
      bn.customerDues,
      bn.lowStock,
      bn.cashBalance,
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    // Like the owner, the bell on every worker's header; invoice scan only with its grant.
    expect(find.byTooltip(bn.notifications), findsWidgets);
    expect(find.text(bn.scanInvoice), findsNothing);

    // Transaction details: no cancel for workers.
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionDetailsScreen), findsOneWidget);
    expect(find.text(bn.confirmCancelTransaction), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();

    // Khata: may edit customers and give credit; payment needs `payments`; no due adjustment.
    await tester.tap(find.descendant(of: nav, matching: find.text(bn.khata)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karim'));
    await tester.pumpAndSettle();
    final gotPayment = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(bn.takePayment),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(gotPayment.onPressed, isNull);
    await tester.tap(find.byTooltip(bn.moreActions));
    await tester.pumpAndSettle();
    expect(find.text(bn.editCustomer), findsOneWidget);
    expect(find.text(bn.adjustDue), findsNothing);
  });

  testWidgets('without inventory permission the add-product action is hidden', (
    tester,
  ) async {
    await _signInWorker(tester, {ShopPermission.sales});
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNav),
        matching: find.text(bn.inventory),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  test(
    'saving a transaction the worker may not record is refused locally',
    () async {
      final operations = MerchantOperationsController(
        FakeMerchantOperationsRepository(),
      );
      await operations.load('shop-1');
      operations.permissions = {ShopPermission.sales};
      await expectLater(
        operations.createTransaction(
          const TransactionDraft(
            kind: TransactionKind.expense,
            items: [],
            paidPaisa: 100,
            expenseCategory: 'Rent',
            expenseAmountPaisa: 100,
          ),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.errorId,
            'errorId',
            'ERR-SEC-002',
          ),
        ),
      );
    },
  );

  testWidgets(
    'owner invites a worker, sees the one-time code, and removes them',
    (tester) async {
      tester.view.devicePixelRatio = 1; // whole form and list on screen
      final repo = _ServerShops();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: ShopMembersScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.workerList));
      await tester.pumpAndSettle();
      expect(find.text(en.noWorkers), findsOneWidget);
      await tester.tap(find.widgetWithText(HxButton, en.addWorker));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Selim');
      await tester.enterText(fields.at(1), '01922222222');
      await tester.tap(find.widgetWithText(HxButton, en.addWorker));
      await tester.pumpAndSettle();
      expect(find.text(en.error('ERR-MEMBER-001')), findsOneWidget);

      // Least-privilege defaults, plus inventory turned on; voice and invoices are not toggles.
      expect(
        find.widgetWithText(FilterChip, en.permissionLabel('voice')),
        findsNothing,
      );
      await tester.tap(
        find.widgetWithText(FilterChip, en.permissionLabel('inventory')),
      );
      await tester.enterText(fields.at(1), '01811111111');
      await tester.tap(find.widgetWithText(HxButton, en.addWorker));
      await tester.pumpAndSettle();
      expect(find.text('12345678'), findsOneWidget);
      expect(repo.staff.single.permissions, {
        ...ShopPermission.defaults,
        ShopPermission.inventory,
      });
      await tester.tap(find.text(en.done));
      await tester.pumpAndSettle();
      expect(find.text(en.invitedStatus), findsAtLeastNWidgets(1));

      // A server refusal is reported, not shown as success.
      await tester.tap(find.byTooltip(en.moreActions));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.newInviteCode));
      await tester.pumpAndSettle();
      expect(find.text('87654321'), findsOneWidget);
      await tester.tap(find.text(en.done));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip(en.moreActions));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.remove));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(HxButton, en.remove));
      await tester.pumpAndSettle();
      expect(repo.staff, isEmpty);
      expect(find.text(en.noWorkers), findsOneWidget);
    },
  );

  testWidgets('a failed worker update shows its error ID', (tester) async {
    tester.view.devicePixelRatio = 1; // whole form and list on screen
    final repo = _ServerShops();
    repo.staff.add(
      const ShopMember(userId: 'm1', fullName: 'Selim', mobile: '01811111111'),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ShopMembersScreen(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(en.moreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.turnOffAccess));
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-MEMBER-006')), findsOneWidget);
    expect(find.text(en.workerUpdated), findsNothing);
  });

  testWidgets('worker joins with mobile, invitation code and own password', (
    tester,
  ) async {
    final repo = _InvitedAuth();
    final auth = AuthController(repo);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: AcceptInviteScreen(auth: auth),
      ),
    );
    final fields = find.byType(TextFormField);
    await tester.tap(find.widgetWithText(HxButton, en.joinShop));
    await tester.pumpAndSettle();
    expect(find.text(en.codeRequired), findsOneWidget);
    expect(repo.accepted, isNull);

    await tester.enterText(fields.at(0), '01811111111');
    await tester.enterText(fields.at(1), '12345678');
    await tester.enterText(fields.at(2), 'Selim@123');
    await tester.enterText(fields.at(3), 'Selim@123');
    await tester.tap(find.widgetWithText(HxButton, en.joinShop));
    // pump, not pumpAndSettle: in the app this screen is popped; here it is the root and its button stays busy.
    await tester.pump();
    expect(repo.accepted?.code, '12345678');
    expect(auth.user?.role, AppRole.worker);
  });

  testWidgets('registration: one account-type list; shop keeper and merchant register as owner', (tester) async {
    final repo = MockAuthRepository();
    await tester.pumpWidget(HishabApp(authRepository: repo));
    await tester.tap(find.text(bn.noAccountCreate));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-type')));
    await tester.pumpAndSettle();
    for (final label in [bn.customerRole, bn.shopKeeperRole, bn.merchantRole]) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text(bn.employeeRole), findsNothing); // workers join by invitation only
  });
}
