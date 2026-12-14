import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/app.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/features/authentication/data/repositories/mock_auth_repository.dart';
import 'package:hishab_ai/features/customer_portal/data/repositories/customer_portal_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_customer_portal_repository.dart';
import 'support/fake_merchant_operations_repository.dart';

const bn = AppStrings.bn;

Future<void> registerCustomer(WidgetTester tester) async {
  await tester.tap(find.text(bn.createAccount));
  await tester.pumpAndSettle();
  await tester.tap(find.text(bn.customerRole));
  await tester.pumpAndSettle();
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), 'Karim');
  await tester.enterText(fields.at(1), '01811111111');
  await tester.enterText(fields.at(3), 'Karim@123');
  await tester.enterText(fields.at(4), 'Karim@123');
  await tester.ensureVisible(find.byType(Checkbox));
  await tester.tap(find.byType(Checkbox));
  await tester.ensureVisible(find.text(bn.signupAsCustomer));
  await tester.tap(find.text(bn.signupAsCustomer));
  await tester.pumpAndSettle();
}

Future<void> verifyPhone(WidgetTester tester) async {
  await tester.tap(find.text(bn.sendCode));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField),
    MockAuthRepository.resetCode,
  );
  await tester.tap(find.text(bn.verify));
  await tester.pumpAndSettle();
}

Widget app({CustomerPortalRepository? portal}) => HishabApp(
  merchantOperationsRepository: FakeMerchantOperationsRepository(),
  customerPortalRepository: portal ?? sampleCustomerPortal(),
);

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(720, 1600);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets(
    'customer registers, must verify phone, then sees own shop data',
    (tester) async {
      await tester.pumpWidget(app());
      await registerCustomer(tester);

      // Nothing is shown before the number is verified.
      expect(find.text(bn.verifyPhoneTitle), findsOneWidget);
      expect(find.text('Rahim Store'), findsNothing);
      await tester.tap(find.text(bn.sendCode));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '000000');
      await tester.tap(find.text(bn.verify));
      await tester.pumpAndSettle();
      expect(find.text(bn.error('ERR-PHONE-002')), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        MockAuthRepository.resetCode,
      );
      await tester.tap(find.text(bn.verify));
      await tester.pumpAndSettle();

      // Home: greeting, amount owed, actions, recent purchase.
      expect(find.text(bn.greeting('Karim')), findsOneWidget);
      expect(find.text(bn.yourDue), findsOneWidget);
      expect(find.text('৳ 500'), findsWidgets);
      expect(find.text('Soybean oil'), findsOneWidget);
      // Online payment is visible but disabled.
      await tester.tap(find.text(bn.payOnline));
      await tester.pumpAndSettle();
      expect(find.text(bn.greeting('Karim')), findsOneWidget);

      // Switch shop from the app bar.
      await tester.tap(find.byTooltip(bn.chooseShop));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maa Pharmacy'));
      await tester.pumpAndSettle();
      expect(find.text(bn.nothingDue), findsOneWidget);
      expect(find.text(bn.noPurchasesYet), findsOneWidget);
    },
  );

  testWidgets('worker role does not fall through to shop-owner setup', (
    tester,
  ) async {
    final auth = MockAuthRepository();
    await auth.register(
      fullName: 'Shop staff',
      mobile: '01822222222',
      password: 'Staff@123',
      role: AppRole.worker,
    );
    await tester.pumpWidget(
      HishabApp(
        authRepository: auth,
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(0), '01822222222');
    await tester.enterText(find.byType(TextFormField).at(1), 'Staff@123');
    await tester.tap(find.text(bn.loginAsOwner));
    await tester.pumpAndSettle();

    // Not yet added by an owner: told who to ask, never offered shop setup.
    expect(find.text(bn.waitingForOwner('01822222222')), findsOneWidget);
    expect(find.text(bn.shopSetupTitle), findsNothing);
  });

  testWidgets(
    'purchases, ledger and profile destinations work; logout returns to login',
    (tester) async {
      final portal = sampleCustomerPortal();
      await tester.pumpWidget(app(portal: portal));
      await registerCustomer(tester);
      await verifyPhone(tester);

      await tester.tap(find.text(bn.purchases).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Soybean oil'));
      await tester.pumpAndSettle();
      expect(find.text(bn.purchaseDetails), findsOneWidget);
      expect(find.text('5 litre × ৳ 180'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text(bn.myLedger).last);
      await tester.pumpAndSettle();
      expect(find.text(bn.ledgerKindLabel('payment')), findsOneWidget);
      // Pull-to-refresh reloads the shop (total due) as well as the rows.
      final callsBefore = portal.shopCalls;
      await tester.fling(
        find.text(bn.ledgerKindLabel('payment')),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(portal.shopCalls, callsBefore + 1);
      expect(find.text(bn.ledgerKindLabel('payment')), findsOneWidget);
      await tester.tap(find.text(bn.paymentHistory));
      await tester.pumpAndSettle();
      expect(find.text(bn.paymentMethodLabel('CASH')), findsOneWidget);

      await tester.tap(find.text(bn.profile).last);
      await tester.pumpAndSettle();
      expect(find.text(bn.verifiedNumber), findsOneWidget);
      await tester.tap(find.text(bn.logout));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, bn.logout));
      await tester.pumpAndSettle();
      expect(find.text(bn.loginAsOwner), findsWidgets);
    },
  );

  testWidgets('no linked shop and server errors explain what to do', (
    tester,
  ) async {
    await tester.pumpWidget(app(portal: FakeCustomerPortalRepository()));
    await registerCustomer(tester);
    await verifyPhone(tester);
    expect(find.text(bn.noLinkedShops('01811111111')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(portal: FakeCustomerPortalRepository(failWith: 'ERR-SYNC-002')),
    );
    await registerCustomer(tester);
    await verifyPhone(tester);
    expect(find.text(bn.error('ERR-SYNC-002')), findsOneWidget);
    expect(find.text(bn.retry), findsOneWidget);
  });
}
