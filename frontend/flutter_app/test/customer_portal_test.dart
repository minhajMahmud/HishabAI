import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/app.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/core/widgets/hishab_ui.dart';
import 'package:hishab_ai/features/authentication/data/repositories/mock_auth_repository.dart';
import 'package:hishab_ai/features/customer_portal/data/repositories/customer_portal_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_customer_portal_repository.dart';
import 'support/fake_merchant_operations_repository.dart';
import 'support/registration.dart';
import 'package:hishab_ai/features/customer_portal/data/models/portal_models.dart';

const bn = AppStrings.bn;

Future<void> registerCustomer(WidgetTester tester) async {
  await tester.tap(find.text(bn.noAccountCreate));
  await tester.pumpAndSettle();
  await pickAccountType(tester, bn.customerRole);
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), 'Karim');
  await tester.enterText(fields.at(1), '01811111111');
  await tester.enterText(fields.at(3), 'Karim@123');
  await tester.enterText(fields.at(4), 'Karim@123');
  await tester.ensureVisible(find.byType(Checkbox));
  await tester.tap(find.byType(Checkbox));
  await tester.ensureVisible(find.text(bn.createAccount));
  await tester.tap(find.text(bn.createAccount));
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
    // Phone verification gate is off until SMS delivery exists (app_router.dart shortcut).
    'customer registers, then sees own shop data',
    (tester) async {
      await tester.pumpWidget(app());
      await registerCustomer(tester);

      expect(find.text(bn.verifyPhoneTitle), findsNothing);

      // Home: greeting, amount owed, actions, recent purchase.
      expect(find.text(bn.greeting('Karim')), findsOneWidget);
      // The headline is the total across every linked shop, not one shop's due.
      expect(find.text(bn.myTotalDue), findsOneWidget);
      expect(find.text('৳ 500'), findsWidgets);
      expect(find.text(bn.totalCreditPurchases), findsOneWidget);
      expect(find.text(bn.activeShops), findsOneWidget);
      // Every shop has its own card, the one with nothing owed too.
      expect(find.text('Rahim Store'), findsWidgets);
      await tester.dragUntilVisible(
        find.text('Maa Pharmacy'),
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      expect(find.text('Maa Pharmacy'), findsWidgets);
      await tester.dragUntilVisible(
        find.text('Soybean oil'),
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      expect(find.text('Soybean oil'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      // Pay now opens the bKash/Nagad screen; this shop has set no number yet.
      await tester.dragUntilVisible(
        find.text(bn.payNow).first,
        find.byType(ListView).first,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(bn.payNow).first);
      await tester.pumpAndSettle();
      expect(find.text(bn.noPaymentMethod), findsOneWidget);
      Navigator.of(tester.element(find.text(bn.noPaymentMethod))).pop();
      await tester.pumpAndSettle();

      // One shop's purchases: only that shop's bills (Maa Pharmacy has none).
      await tester.dragUntilVisible(
        find.text(bn.purchases).at(1),
        find.byType(ListView).first,
        const Offset(0, -150),
      );
      await tester.tap(find.text(bn.purchases).at(1)); // Maa Pharmacy's card
      await tester.pumpAndSettle();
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
    await tester.tap(find.text(bn.signIn));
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

      await tester.tap(find.text(bn.purchases).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Soybean oil'));
      await tester.pumpAndSettle();
      expect(find.text(bn.purchaseDetails), findsOneWidget);
      expect(find.text('5 litre × ৳ 180'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.text(bn.myLedger).last);
      await tester.pumpAndSettle();
      // Combined khata by default: each shop's line, named.
      final paidAtRahim = find.text(
        '${bn.ledgerKindLabel('payment')} · Rahim Store',
      );
      expect(paidAtRahim, findsOneWidget);
      expect(
        find.text('${bn.ledgerKindLabel('payment')} · Maa Pharmacy'),
        findsOneWidget,
      );
      // Pull-to-refresh reloads the shop (total due) as well as the rows.
      final callsBefore = portal.shopCalls;
      await tester.fling(
        find.descendant(
          of: find.byType(RefreshIndicator),
          matching: find.byType(ListView),
        ),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(portal.shopCalls, callsBefore + 1);
      expect(paidAtRahim, findsOneWidget);
      await tester.tap(find.text(bn.paymentHistory));
      await tester.pumpAndSettle();
      // Payments from both shops.
      expect(find.text(bn.paymentMethodLabel('CASH')), findsNWidgets(2));

      await tester.tap(find.text(bn.profile).last);
      await tester.pumpAndSettle();
      expect(find.text(bn.verifiedNumber), findsOneWidget);
      await tester.tap(find.text(bn.logout));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(HxButton, bn.logout).last);
      await tester.pumpAndSettle();
      expect(find.text(bn.signIn), findsWidgets);
    },
  );

  testWidgets('no linked shop and server errors explain what to do', (
    tester,
  ) async {
    await tester.pumpWidget(app(portal: FakeCustomerPortalRepository()));
    await registerCustomer(tester);
    expect(find.text(bn.noLinkedShops('01811111111')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(portal: FakeCustomerPortalRepository(failWith: 'ERR-SYNC-002')),
    );
    await registerCustomer(tester);
    expect(find.text(bn.error('ERR-SYNC-002')), findsOneWidget);
    expect(find.text(bn.retry), findsOneWidget);
  });

  testWidgets('merchant registers and sees the customer-style portal for the shops that buy from them', (
    tester,
  ) async {
    await tester.pumpWidget(
      HishabApp(
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
        merchantPortalRepository: sampleCustomerPortal(),
      ),
    );
    await tester.tap(find.text(bn.noAccountCreate));
    await tester.pumpAndSettle();
    await pickAccountType(tester, bn.merchantRole);
    expect(find.widgetWithText(TextFormField, bn.shopName), findsNothing);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Jamal');
    await tester.enterText(fields.at(1), '01933333333');
    await tester.enterText(fields.at(3), 'Jamal@123');
    await tester.enterText(fields.at(4), 'Jamal@123');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.ensureVisible(find.text(bn.createAccount));
    await tester.tap(find.text(bn.createAccount));
    await tester.pumpAndSettle();

    // Read-only portal: no shop setup, the balance is what the shop owes the merchant, no online payment.
    expect(find.text(bn.shopSetupTitle), findsNothing);
    // The account's own name, not the name the shop saved ("Karim").
    expect(find.text(bn.greeting('Jamal')), findsOneWidget);
    expect(find.text(bn.shopOwesYou), findsOneWidget);
    expect(find.text(bn.yourDue), findsNothing);
    expect(find.text(bn.payOnline), findsNothing);
  });

  testWidgets('a shop suspended by the admin is marked in the customer portal', (tester) async {
    await tester.pumpWidget(
      app(
        portal: FakeCustomerPortalRepository(
          linked: const [
            LinkedShop(
              shopId: 'shop-1',
              shopName: 'Rahim Store',
              shopAddress: 'Maijdee',
              shopMobile: '01712345678',
              customerName: 'Karim',
              duePaisa: 50000,
              shopStatus: 'suspended',
            ),
          ],
        ),
      ),
    );
    await registerCustomer(tester);
    expect(find.text(bn.shopSuspendedNotice), findsOneWidget);
    expect(find.text('৳ 500'), findsWidgets); // past due still shown
  });

  testWidgets('a due reminder from the shop shows in the portal and is marked read on tap', (tester) async {
    final portal = FakeCustomerPortalRepository(
      linked: const [
        LinkedShop(
          shopId: 'shop-1',
          shopName: 'Rahim Store',
          shopAddress: 'Maijdee',
          shopMobile: '01712345678',
          customerName: 'Karim',
          duePaisa: 50000,
        ),
      ],
      sentReminders: [
        PortalReminder(
          id: 'r1',
          shopId: 'shop-1',
          shopName: 'Rahim Store',
          amountPaisa: 50000,
          createdAt: DateTime(2026, 12, 30, 10),
        ),
      ],
    );
    await tester.pumpWidget(app(portal: portal));
    await registerCustomer(tester);
    expect(find.text(bn.reminderFrom('Rahim Store')), findsOneWidget);
    await tester.tap(find.text(bn.reminderFrom('Rahim Store')));
    await tester.pumpAndSettle();
    expect(portal.readReminders, ['r1']);
    expect(find.text(bn.reminderFrom('Rahim Store')), findsNothing);
  });
}
