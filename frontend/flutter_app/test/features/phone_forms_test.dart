import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/add_product_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_adjustment_screen.dart';
import 'package:hishab_ai/features/payments/presentation/screens/record_payment_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

class _SavingRepository extends FakeMerchantOperationsRepository {
  _SavingRepository({super.customers, super.suppliers, super.products});

  final saved = <Product>[];

  @override
  Future<Product> saveProduct(
    String shopId,
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  }) async {
    saved.add(product);
    return product;
  }

  final adjusted = <(double, String)>[];

  @override
  Future<void> adjustStock(
    String shopId,
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  }) async => adjusted.add((actualStock, reason));
}

Future<void> _pump(
  WidgetTester tester,
  FakeMerchantOperationsRepository repository,
  Widget Function(MerchantOperationsController operations) page,
) async {
  // Small Android phone, tall enough to show a whole form.
  tester.view.physicalSize = const Size(360, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final operations = MerchantOperationsController(repository);
  await operations.load('shop-1');
  await tester.pumpWidget(
    MaterialApp(locale: const Locale('en'), home: page(operations)),
  );
  await tester.pumpAndSettle();
}

void main() {
  final png = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, //
  ]);

  test('only small JPG, PNG and WEBP photos are accepted', () {
    expect(isProductPhoto(png), isTrue);
    expect(
      isProductPhoto(Uint8List.fromList('RIFF0000WEBP'.codeUnits)),
      isTrue,
    );
    expect(isProductPhoto(Uint8List.fromList('GIF89a'.codeUnits)), isFalse);
    expect(isProductPhoto(Uint8List(0)), isFalse);
    expect(isProductPhoto(Uint8List(300 * 1024 + 1)..setAll(0, png)), isFalse);
  });

  testWidgets('product is saved with its photo and supplier', (tester) async {
    final repository = _SavingRepository(
      suppliers: const [Supplier(id: 's1', name: 'রহমান ট্রেডার্স')],
    );
    var bytes = Uint8List.fromList('GIF89a'.codeUnits);
    await _pump(
      tester,
      repository,
      (operations) => AddProductScreen(
        operations: operations,
        pickImage: (_) async => XFile.fromData(bytes),
      ),
    );

    Future<void> pick() async {
      await tester.runAsync(() async {
        await tester.tap(find.text(en.fromGallery));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    }

    await pick();
    expect(find.text(en.error('ERR-INV-017')), findsOneWidget);
    expect(find.byTooltip(en.removePhoto), findsNothing);
    bytes = png;
    await pick();
    expect(find.byTooltip(en.removePhoto), findsOneWidget);

    // Category, base, variant, brand, opening quantity, buy, sell, minimum.
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'মুদি');
    await tester.enterText(fields.at(1), 'চাল');
    await tester.enterText(fields.at(2), 'মিনিকেট');
    await tester.enterText(fields.at(5), '65');
    await tester.enterText(fields.at(6), '75');
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>).last);
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('রহমান ট্রেডার্স').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(en.saveProductAction));
    await tester.tap(find.text(en.saveProductAction));
    await tester.pump();

    final product = repository.saved.single;
    expect(
      (product.name, product.baseName, product.variant),
      ('মিনিকেট চাল', 'চাল', 'মিনিকেট'),
    );
    expect(product.supplierId, 's1');
    expect(product.image, png);
    expect(product.imageId, isNotEmpty);
    expect(product.minimumStock, 0);
    expect(
      (product.purchasePricePaisa, product.sellingPricePaisa),
      (6500, 7500),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('full amount fills the due and leaves nothing after payment', (
    tester,
  ) async {
    await _pump(
      tester,
      _SavingRepository(
        customers: const [Customer(id: 'c1', name: 'Karim', duePaisa: 45050)],
      ),
      (operations) => RecordPaymentScreen(
        operations: operations,
        direction: PaymentDirection.customerReceipt,
        initialPartyId: 'c1',
      ),
    );
    expect(find.text('৳ 450.50'), findsNWidgets(2)); // due now and after
    await tester.enterText(find.byType(TextFormField).first, '50');
    await tester.pump();
    expect(find.text('৳ 400.50'), findsOneWidget);
    await tester.tap(find.text(en.fullAmount));
    await tester.pump();
    expect(find.text('450.50'), findsOneWidget);
    expect(find.text('৳ 0'), findsOneWidget);
  });

  testWidgets('quantity buttons change the total and stop above zero', (
    tester,
  ) async {
    await _pump(
      tester,
      _SavingRepository(
        products: const [
          Product(
            id: 'p1',
            name: 'Rice',
            category: 'Grocery',
            unit: 'কেজি',
            purchasePricePaisa: 6000,
            sellingPricePaisa: 7200,
            minimumStock: 0,
            stock: 5,
          ),
        ],
      ),
      (operations) => ManualTransactionScreen(
        operations: operations,
        initialProductId: 'p1',
        initialUnitPricePaisa: 7200,
      ),
    );
    await tester.tap(find.byTooltip(en.increase));
    await tester.pump();
    expect(find.text('৳ 144'), findsNWidgets(3)); // line, total and due
    await tester.tap(find.byTooltip(en.decrease));
    await tester.tap(find.byTooltip(en.decrease));
    await tester.pump();
    expect(find.text('৳ 72'), findsNWidgets(3));
  });

  testWidgets('add stock adds the arrived quantity to the current stock', (
    tester,
  ) async {
    const rice = Product(
      id: 'p1',
      name: 'Rice',
      category: 'Grocery',
      unit: 'কেজি',
      purchasePricePaisa: 6000,
      sellingPricePaisa: 7200,
      minimumStock: 10,
      stock: 5,
    );
    final repository = _SavingRepository(products: const [rice]);
    await _pump(
      tester,
      repository,
      (operations) => StockAdjustmentScreen(
        product: rice,
        operations: operations,
        restock: true,
      ),
    );
    expect(find.text(en.restockReason), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '10');
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.save).last); // confirm dialog
    await tester.pumpAndSettle();
    expect(repository.adjusted, [(15.0, 'restock')]);
  });
}
