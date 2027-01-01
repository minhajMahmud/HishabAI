import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/product_details_screen.dart';
import 'package:hishab_ai/features/transactions/data/datasources/voice_transaction_data_source.dart';
import 'package:hishab_ai/features/transactions/data/models/voice_transaction_response.dart';
import 'package:hishab_ai/features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/voice_review_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

const _dal = Product(
  id: 'dal',
  name: 'Dal',
  category: 'Grocery',
  unit: 'kg',
  purchasePricePaisa: 9000,
  sellingPricePaisa: 11000,
  minimumStock: 1,
  stock: 5,
  isActive: false,
);

Future<void> _review(WidgetTester tester, MerchantOperationsController ops, TransactionKind kind) async {
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      home: VoiceReviewScreen(
        operations: ops,
        dataSource: const DemoVoiceTransactionDataSource(),
        response: VoiceTransactionResponse(
          transcript: 'dal',
          audioClear: true,
          confidence: 1,
          kind: kind,
          rawKind: kind.name,
          productName: 'Dal',
          quantity: 2,
          unitPricePaisa: 11000,
          paidPaisa: 22000,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('voice: an off-sale product is found, a sale is held, a purchase says it turns on', (tester) async {
    final repository = FakeMerchantOperationsRepository()..savedProducts.add(_dal);
    final ops = MerchantOperationsController(repository);
    await ops.load('shop-1');

    await _review(tester, ops, TransactionKind.sale);
    expect(find.text(en.productOffForSale), findsOneWidget);
    expect(find.text(en.productNotFound), findsNothing); // the same Dal, not a new product
    await tester.tap(find.text(en.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(en.saveTransaction), findsNothing); // held on the review

    await tester.pumpWidget(const SizedBox()); // fresh review screen
    await _review(tester, ops, TransactionKind.purchase);
    expect(find.text(en.turnsOnWhenBought), findsOneWidget);
    expect(find.text(en.productOffForSale), findsNothing);
  });

  testWidgets('product details turns a product off after a confirm, and back on', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    final ops = MerchantOperationsController(repository);
    await ops.load('shop-1');
    final on = _dal.withActive(true);
    await tester.pumpWidget(
      MaterialApp(locale: const Locale('en'), home: ProductDetailsScreen(product: on, operations: ops)),
    );
    await tester.tap(find.text(en.turnOffProduct));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.turnOffProduct).last); // confirm dialog
    await tester.pumpAndSettle();
    expect(repository.savedProducts.last.isActive, isFalse);
    expect(repository.savedProducts.last.stock, 5); // stock and history stay
  });

  group('offline store', () {
    const shop = 'shop-1';
    // Own folder: other test files delete the shared hishab_ai.db while running in parallel.
    setUpAll(() async {
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('on_off').path,
      );
    });

    test('an off product cannot be sold; buying it turns it on and adds the stock', () async {
      await deleteDatabase('${await getDatabasesPath()}/hishab_ai.db');
      final repo = SqfliteMerchantOperationsRepository();
      final stored = await repo.saveProduct(shop, _dal.withActive(true), openingStock: 5);
      await repo.saveProduct(shop, stored.withActive(false));
      final supplier = await repo.saveSupplier(shop, const Supplier(name: 'Dhaka Traders'));
      TransactionDraft draft(TransactionKind kind) => TransactionDraft(
        kind: kind,
        paidPaisa: 18000,
        supplierId: kind == TransactionKind.purchase ? supplier.id : null,
        items: [TransactionItemDraft(productId: stored.id, quantity: 2, unitPricePaisa: 9000)],
      );

      await expectLater(repo.createTransaction(shop, draft(TransactionKind.sale)), throwsStateError);
      await repo.createTransaction(shop, draft(TransactionKind.purchase));
      final after = (await repo.products(shop)).firstWhere((p) => p.id == stored.id);
      expect((after.isActive, after.stock), (true, 7.0));
    });
  });
}
