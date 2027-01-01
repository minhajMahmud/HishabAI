import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/inventory_dashboard_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

Product _product(String name, double stock, {int ageDays = 1}) => Product(
  id: name,
  name: name,
  category: name, // one group each
  unit: 'kg',
  purchasePricePaisa: 100,
  sellingPricePaisa: 120,
  minimumStock: 5,
  stock: stock,
  createdAt: DateTime.now().subtract(Duration(days: ageDays)),
);

void main() {
  testWidgets('stock rows are tagged low, out of stock and dead, and the filter shows them', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    repository.savedProducts.addAll([
      _product('Rice', 2),
      _product('Salt', 0),
      _product('Oil', 50, ageDays: 30),
      _product('Sugar', 50),
    ]);
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InventoryDashboardScreen(operations: operations),
      ),
    );
    await tester.pumpAndSettle();

    // Low-stock filter: every low product in view, each with its red tag.
    await tester.tap(find.text('${en.lowStock} 2'));
    await tester.pumpAndSettle();
    expect(find.text(en.lowStock), findsOneWidget); // Rice
    expect(find.text(en.stockOut), findsOneWidget); // Salt
    expect(find.text(en.deadStock), findsNothing);

    await tester.tap(find.text('${en.unsold} 1'));
    await tester.pumpAndSettle();
    expect(find.text(en.deadStock), findsOneWidget); // Oil
    expect(tester.takeException(), isNull);
  });

  testWidgets('category menu: pick one group, then All products shows every group again', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    repository.savedProducts.addAll([_product('Rice', 50), _product('Sugar', 50)]);
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InventoryDashboardScreen(operations: operations),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('${en.category} ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Rice (').last);
    await tester.pumpAndSettle();
    expect(find.text('Rice ▾'), findsOneWidget);

    await tester.tap(find.text('Rice ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.allProducts).last);
    await tester.pumpAndSettle();
    expect(find.text('${en.category} ▾'), findsOneWidget);
  });
}
