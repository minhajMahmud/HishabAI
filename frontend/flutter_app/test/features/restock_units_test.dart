import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_adjustment_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

void main() {
  testWidgets('restock asks the unit: 2 sacks of a 50 kg sack add 100 kg', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const rice = Product(
      id: 'rice',
      name: 'Rice',
      category: 'Grocery',
      unit: 'kg',
      purchasePricePaisa: 6000,
      sellingPricePaisa: 7000,
      minimumStock: 10,
      packUnit: 'sack',
      packQuantity: 50,
    );
    final repository = FakeMerchantOperationsRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: StockAdjustmentScreen(product: rice, operations: operations, restock: true),
      ),
    );
    expect(find.textContaining('${en.currentStock}: 0 kg'), findsOneWidget);

    await tester.tap(find.text('kg').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('sack').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.pump();
    expect(find.textContaining(en.stockAfterAdding('100 kg')), findsOneWidget);

    await tester.tap(find.text(en.save).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.save).last); // confirm dialog
    await tester.pumpAndSettle();
    expect(repository.adjustedStock['rice'], 100);
  });
  testWidgets('stock count shows the change and refuses an unchanged total', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const soap = Product(
      id: 'soap',
      name: 'Soap',
      category: 'Grocery',
      unit: 'pcs',
      purchasePricePaisa: 3000,
      sellingPricePaisa: 4000,
      minimumStock: 2,
      stock: 10,
    );
    final repository = FakeMerchantOperationsRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: StockAdjustmentScreen(product: soap, operations: operations),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, '20');
    await tester.pump();
    expect(find.text(en.stockChangeBy('+10 pcs')), findsOneWidget);

    // Typing the current total (10) changes nothing: blocked with a hint to use "Add stock".
    await tester.enterText(find.byType(TextFormField).first, '10');
    await tester.tap(find.text(en.save).last);
    await tester.pumpAndSettle();
    expect(find.text(en.stockUnchanged), findsOneWidget);
    expect(repository.adjustedStock['soap'], isNull);
  });
}
