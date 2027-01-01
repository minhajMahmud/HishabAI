import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/customers/presentation/screens/customer_details_screen.dart';
import 'package:hishab_ai/features/suppliers/presentation/screens/supplier_ledger_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const bn = AppStrings.bn;

TransactionRecord _tx(
  TransactionKind kind,
  int paid,
  int due, {
  bool cancelled = false,
}) => TransactionRecord(
  id: '$kind$paid$due',
  kind: kind,
  totalPaisa: paid + due,
  paidPaisa: paid,
  duePaisa: due,
  occurredAt: DateTime(2026, 12, 15),
  syncStatus: 'SYNCED',
  items: const [],
  partyId: 'p1',
  isCancelled: cancelled,
);

Future<void> _pump(
  WidgetTester tester,
  FakeMerchantOperationsRepository repository,
  Map<String, int> ledger,
  Widget Function(MerchantOperationsController) screen,
) async {
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  repository.ledgerEntries.addAll([
    for (final MapEntry(:key, :value) in ledger.entries)
      LedgerEntry(
        id: key,
        description: key,
        deltaPaisa: value,
        balancePaisa: value,
        occurredAt: DateTime(2026, 12, 15),
        syncStatus: 'SYNCED',
      ),
  ]);
  final operations = MerchantOperationsController(repository);
  await operations.load('shop-1');
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('bn'),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: screen(operations),
    ),
  );
  await tester.pumpAndSettle();
}

PaymentRecord _payment(PaymentDirection direction, int amount) => PaymentRecord(
  id: 'pay',
  direction: direction,
  partyId: 'p1',
  partyName: 'P',
  amountPaisa: amount,
  method: 'CASH',
  occurredAt: DateTime(2026, 12, 15),
  syncStatus: 'SYNCED',
);

void main() {
  testWidgets('customer: total − paid = due, rows in Bangla', (tester) async {
    const customer = Customer(id: 'p1', name: 'P', duePaisa: 45000);
    await _pump(
      tester,
      FakeMerchantOperationsRepository(
        customers: const [customer],
        transactions: [
          _tx(TransactionKind.sale, 4000, 10000),
          _tx(TransactionKind.sale, 7200, 0),
          _tx(TransactionKind.sale, 900, 100, cancelled: true),
        ],
        payments: [_payment(PaymentDirection.customerReceipt, 20000)],
      ),
      const {
        'Opening due': 50000,
        'sale': 10000,
        'customerReceipt': -20000,
        'Adjustment: Test data': 5000,
        'Transaction cancellation: ভুল': -100,
      },
      (operations) => CustomerDetailsScreen(
        customer: customer,
        operations: operations,
        onReauthenticate: (_) async => null,
      ),
    );
    expect(find.text(bn.totalTransacted), findsOneWidget);
    expect(find.text('৳ 762'), findsOneWidget);
    expect(find.text(bn.totalPaid), findsOneWidget);
    expect(find.text('৳ 312'), findsOneWidget);
    for (final label in [
      'প্রারম্ভিক বাকি',
      'বাকিতে বিক্রি',
      'পেমেন্ট পেয়েছি',
      'সমন্বয়: Test data',
      'লেনদেন বাতিল: ভুল',
      // The ৳72 sale paid in full has no khata entry but is still listed.
      'নগদ বিক্রি',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('supplier: cash part of a purchase is counted', (tester) async {
    const supplier = Supplier(id: 'p1', name: 'P', outstandingPaisa: 15000);
    await _pump(
      tester,
      FakeMerchantOperationsRepository(
        suppliers: const [supplier],
        transactions: [_tx(TransactionKind.purchase, 10000, 20000)],
        payments: [_payment(PaymentDirection.supplierPayment, 5000)],
      ),
      const {'purchase': 20000, 'supplierPayment': -5000},
      (operations) =>
          SupplierLedgerScreen(supplier: supplier, operations: operations),
    );
    expect(find.text('৳ 300'), findsOneWidget);
    expect(find.text('৳ 150'), findsWidgets); // paid and outstanding
    expect(find.text('বাকিতে কেনা'), findsOneWidget);
    expect(find.text('পেমেন্ট দিয়েছি'), findsOneWidget);
  });

  testWidgets('owner sets an old supplier outstanding with a reason', (
    tester,
  ) async {
    const supplier = Supplier(id: 'p1', name: 'Rahim Traders');
    final repository = FakeMerchantOperationsRepository(
      suppliers: const [supplier],
    );
    await _pump(
      tester,
      repository,
      const {},
      (operations) => SupplierLedgerScreen(
        supplier: supplier,
        operations: operations,
        onReauthenticate: (_) async => null,
      ),
    );
    await tester.tap(find.byTooltip(bn.adjustDue));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '1500');
    await tester.enterText(fields.at(1), 'আগের বাকি');
    await tester.enterText(fields.at(2), 'Owner@123');
    await tester.tap(find.text(bn.save).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(bn.save).last); // confirm dialog
    await tester.pumpAndSettle();
    expect(repository.adjustedDues, [('supplier', 'p1', 150000)]);
  });

  testWidgets('a worker sees no supplier due adjustment', (tester) async {
    const supplier = Supplier(id: 'p1', name: 'Rahim Traders');
    await _pump(
      tester,
      FakeMerchantOperationsRepository(suppliers: const [supplier]),
      const {},
      (operations) =>
          SupplierLedgerScreen(supplier: supplier, operations: operations),
    );
    expect(find.byTooltip(bn.adjustDue), findsNothing);
  });
}
