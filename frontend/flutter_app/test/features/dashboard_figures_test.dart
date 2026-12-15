import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:hishab_ai/features/dashboard/presentation/screens/worker_home_screen.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop_member.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

TransactionRecord _tx(
  String name, {
  TransactionKind kind = TransactionKind.sale,
  int paid = 0,
  int due = 0,
  String method = 'CASH',
  bool cancelled = false,
  DateTime? at,
}) => TransactionRecord(
  id: name,
  kind: kind,
  totalPaisa: paid + due,
  paidPaisa: paid,
  duePaisa: due,
  occurredAt: at ?? DateTime.now(),
  syncStatus: 'SYNCED',
  items: const [],
  paymentMethod: method,
  partyName: name,
  isCancelled: cancelled,
);

PaymentRecord _payment(
  String name, {
  PaymentDirection direction = PaymentDirection.customerReceipt,
  String method = 'CASH',
}) => PaymentRecord(
  id: name,
  direction: direction,
  partyId: name,
  partyName: name,
  amountPaisa: 700,
  method: method,
  occurredAt: DateTime.now(),
  syncStatus: 'SYNCED',
);

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(locale: const Locale('en'), home: home));
  await tester.pumpAndSettle();
}

Future<void> _ownerDashboard(
  WidgetTester tester, {
  List<TransactionRecord> transactions = const [],
  List<PaymentRecord> payments = const [],
}) async {
  final operations = MerchantOperationsController(
    FakeMerchantOperationsRepository(
      transactions: transactions,
      payments: payments,
    ),
  );
  await operations.load('shop-1');
  await _pump(
    tester,
    DashboardScreen(
      shopName: 'Shop',
      operations: operations,
      openingCashPaisa: 0,
      onCustomers: () {},
      onInventory: () {},
      onNotifications: () {},
      onInsights: () {},
    ),
  );
}

void main() {
  final yesterday = DateTime.now().subtract(const Duration(days: 1));
  final records = [
    _tx('Part paid', paid: 500, due: 300),
    _tx('Mobile money', paid: 900, method: 'BKASH'),
    _tx('Cancelled', paid: 100, due: 100, cancelled: true),
    _tx('Yesterday', paid: 100, due: 100, at: yesterday),
    _tx('Stock bought', kind: TransactionKind.purchase, paid: 50, due: 50),
  ];

  testWidgets('cash received opens the cash entries that make up the figure', (
    tester,
  ) async {
    await _ownerDashboard(
      tester,
      transactions: records,
      payments: [
        _payment('Receipt'),
        _payment('Bank receipt', method: 'BANK'),
        _payment('To supplier', direction: PaymentDirection.supplierPayment),
      ],
    );
    expect(find.text('৳ 12'), findsOneWidget); // 5 cash sale + 7 receipt
    await tester.tap(find.text(en.cashReceived));
    await tester.pumpAndSettle();
    expect(find.text('৳ 12'), findsOneWidget);
    expect(find.text('Part paid'), findsOneWidget);
    expect(find.text('Receipt'), findsOneWidget);
    for (final other in [
      'Mobile money',
      'Cancelled',
      'Yesterday',
      'Stock bought',
      'Bank receipt',
      'To supplier',
    ]) {
      expect(find.text(other), findsNothing, reason: other);
    }
  });

  testWidgets('credit sales opens only today\'s sales with a due', (
    tester,
  ) async {
    await _ownerDashboard(tester, transactions: records);
    await tester.tap(find.text(en.creditSales));
    await tester.pumpAndSettle();
    expect(find.text('৳ 3'), findsNWidgets(2)); // total and the one row
    expect(find.text('Part paid'), findsOneWidget);
    expect(find.text('Yesterday'), findsNothing);
    expect(find.text('Cancelled'), findsNothing);
  });

  testWidgets('empty shop and unknown payment method', (tester) async {
    await _ownerDashboard(tester);
    await tester.tap(find.text(en.cashReceived));
    await tester.pumpAndSettle();
    expect(find.text(en.noTransactions), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _ownerDashboard(
      tester,
      transactions: [_tx('Old record', paid: 500, method: 'UNKNOWN')],
    );
    await tester.tap(find.text(en.cashReceived));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    expect(find.text(en.cashHistoryIncomplete), findsOneWidget);
  });

  testWidgets('worker figures open the matching screens', (tester) async {
    final operations =
        MerchantOperationsController(
            FakeMerchantOperationsRepository(transactions: records),
          )
          ..permissions = {
            ShopPermission.purchases,
            ShopPermission.inventory,
            ShopPermission.reports,
          };
    await operations.load('shop-1');
    final opened = <String>[];
    await _pump(
      tester,
      WorkerHomeScreen(
        shopName: 'Shop',
        operations: operations,
        onTransactions: () {},
        onCustomers: () => opened.add('customers'),
        onInventory: () => opened.add('inventory'),
        onRefresh: () async {},
        onSyncStatus: () {},
      ),
    );
    await tester.tap(find.text(en.customerDues));
    await tester.tap(find.text(en.lowStock));
    expect(opened, ['customers', 'inventory']);

    await tester.tap(find.text(en.todayPurchases));
    await tester.pumpAndSettle();
    expect(find.text('Stock bought'), findsOneWidget);
    expect(find.text('Part paid'), findsNothing);
  });
}
