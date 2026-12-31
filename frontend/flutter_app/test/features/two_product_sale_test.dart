import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

Product _p(String id, String name, int price, [double stock = 10]) => Product(
  id: id,
  name: name,
  category: 'Grocery',
  unit: 'kg',
  purchasePricePaisa: price,
  sellingPricePaisa: price,
  minimumStock: 1,
  stock: stock,
);

void main() {
  testWidgets('credit sale from the customer page takes two products', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository(
      customers: const [Customer(id: 'c1', name: 'Sania', phone: '01700000000')],
      products: [_p('p1', 'Rice', 6000), _p('p2', 'Sugar', 12000)],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ManualTransactionScreen(
          operations: operations,
          initialKind: TransactionKind.sale,
          initialCustomerId: 'c1',
          saleOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.addProductToBill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rice').last);
    await tester.pump();
    await tester.tap(find.text('Sugar').last);
    await tester.pump();
    await tester.tap(find.text(en.addNProducts(2)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(en.verifyAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.verifyAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.saveTransaction));
    await tester.pumpAndSettle();
    expect(repository.transactionWrites, 1);
  });

  testWidgets('an out-of-stock product names itself instead of a silent Review', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository(
      customers: const [Customer(id: 'c1', name: 'Sania')],
      products: [_p('p1', 'Rice', 6000), _p('p2', 'Sugar', 12000, 0)],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ManualTransactionScreen(
          operations: operations,
          initialKind: TransactionKind.sale,
          initialCustomerId: 'c1',
          saleOnly: true,
        ),
      ),
    );
    await tester.tap(find.text(en.addProductToBill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rice').last);
    await tester.pump();
    await tester.tap(find.text('Sugar').last);
    await tester.pump();
    await tester.tap(find.text(en.addNProducts(2)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(en.verifyAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.verifyAction));
    await tester.pump();
    expect(find.text('Sugar: ${en.inStockNow('0 kg')}'), findsOneWidget);
    expect(repository.transactionWrites, 0);
  });
}
