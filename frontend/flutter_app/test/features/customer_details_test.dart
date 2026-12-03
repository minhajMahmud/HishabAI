import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/customers/presentation/screens/customer_details_screen.dart';
import 'package:hishab_ai/features/customers/presentation/screens/customer_list_screen.dart';
import 'package:hishab_ai/features/payments/presentation/screens/record_payment_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

Future<void> pumpDetails(WidgetTester tester, Customer customer) async {
  final repository = FakeMerchantOperationsRepository(customers: [customer])
    ..ledgerEntries.addAll([
      LedgerEntry(
        id: 'l1',
        description: 'Sale: Rice',
        deltaPaisa: 90000,
        balancePaisa: 90000,
        occurredAt: DateTime(2026, 11, 30, 10),
        syncStatus: 'SYNCED',
      ),
      LedgerEntry(
        id: 'l2',
        description: 'Payment received',
        deltaPaisa: -40000,
        balancePaisa: 50000,
        occurredAt: DateTime(2026, 12, 1, 9),
        syncStatus: 'PENDING',
      ),
    ]);
  final operations = MerchantOperationsController(repository);
  await operations.load('shop-1');
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      home: CustomerDetailsScreen(
        customer: customer,
        operations: operations,
        onReauthenticate: (_) async => null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    // Small Android phone: the khata columns must not overflow.
    view.physicalSize = const Size(720, 1280);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets('khata shows due, newest entry first, gave/got columns', (
    tester,
  ) async {
    await pumpDetails(
      tester,
      const Customer(
        id: 'c1',
        name: 'Nadia',
        phone: '01811111111',
        duePaisa: 50000,
      ),
    );

    expect(find.text('৳500.00'), findsOneWidget);
    expect(find.text(en.gaveColumn), findsOneWidget);
    expect(find.text(en.gotColumn), findsOneWidget);
    final payment = tester.getTopLeft(find.text('Payment received'));
    final sale = tester.getTopLeft(find.text('Sale: Rice'));
    expect(payment.dy, lessThan(sale.dy));
    // Received money sits in the right-hand "got" column, given money in "gave".
    expect(
      tester.getCenter(find.text('৳400.00')).dx,
      greaterThan(tester.getCenter(find.text('৳900.00')).dx),
    );

    await tester.tap(find.text(en.gotPayment));
    await tester.pumpAndSettle();
    expect(find.byType(RecordPaymentScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(RecordPaymentScreen))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text(en.gaveOnCredit));
    await tester.pumpAndSettle();
    final screen = tester.widget<ManualTransactionScreen>(
      find.byType(ManualTransactionScreen),
    );
    expect(screen.initialKind, TransactionKind.sale);
    expect(screen.initialCustomerId, 'c1');
  });

  testWidgets('inactive customer cannot take new credit', (tester) async {
    await pumpDetails(
      tester,
      const Customer(id: 'c1', name: 'Nadia', isActive: false),
    );
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text(en.gaveOnCredit),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'khata list sorts by due by default, by name on request, and filters to dues',
    (tester) async {
      final operations = MerchantOperationsController(
        FakeMerchantOperationsRepository(
          customers: const [
            Customer(id: 'a', name: 'Anis', duePaisa: 100),
            Customer(id: 'b', name: 'Bina', duePaisa: 900),
            Customer(id: 'c', name: 'Chand'),
          ],
        ),
      );
      await operations.load('shop-1');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: CustomerListScreen(
            operations: operations,
            onReauthenticate: (_) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('Bina'), lessThan(y('Anis')));
      expect(y('Anis'), lessThan(y('Chand')));

      await tester.tap(find.byTooltip(en.sortBy));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.sortByName));
      await tester.pumpAndSettle();
      expect(y('Anis'), lessThan(y('Bina')));

      await tester.tap(find.text(en.withDueOnly));
      await tester.pumpAndSettle();
      expect(find.text('Chand'), findsNothing);
      expect(find.text('Anis'), findsOneWidget);
    },
  );
}
