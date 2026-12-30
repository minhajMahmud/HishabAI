import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/core/widgets/money_text.dart';
import 'package:hishab_ai/features/transactions/domain/usecases/transaction_calculator.dart';
import 'package:hishab_ai/features/invoices/data/datasources/api_invoice_ocr_data_source.dart';
import 'package:hishab_ai/features/invoices/data/datasources/invoice_ocr_data_source.dart';
import 'package:hishab_ai/features/invoices/data/models/invoice_extraction.dart';
import 'package:hishab_ai/features/invoices/presentation/screens/invoice_verification_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

class _LiveSource implements InvoiceOcrDataSource {
  final confirmed = <Map<String, dynamic>>[];
  ApiException? refuse;

  @override
  bool get isDemonstration => false;

  @override
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
    Uint8List? imageBytes,
    String? filename,
  }) => throw UnimplementedError();

  @override
  Future<InvoiceExtraction> explain(
    InvoiceExtraction extraction, {
    String? text,
    String? audioPath,
  }) => throw UnimplementedError();

  @override
  Future<void> confirm(String invoiceId, Map<String, dynamic> body) async {
    if (refuse != null) throw refuse!;
    confirmed.add({'id': invoiceId, ...body});
  }
}

void main() {
  test('server invoice JSON keeps unknown amounts null and regions', () {
    final e = invoiceFromJson({
      'id': 'inv-1',
      'supplier_name': 'Rahman Traders',
      'invoice_number': 'INV-9',
      'invoice_date': '2026-12-01',
      'lines': [],
      'confidence': 0.8,
      'total_paisa': 330000,
      'paid_paisa': null,
      'document_type': 'QUOTATION',
      'document_type_candidates': ['QUOTATION', 'INVOICE'],
      'regions': {
        'total_paisa': {
          'line': 5,
          'text': 'Total 3300',
          'page': 1,
          'box': [1, 2, 3, 4],
        },
      },
      'voice': {'conflicts': []},
    });
    expect(e.id, 'inv-1');
    expect(e.paidPaisa, isNull);
    expect(e.totalPaisa, 330000);
    expect(e.documentType, 'QUOTATION');
    expect((e.regions['total_paisa'] as Map)['box'], [1, 2, 3, 4]);
    expect(e.voice, isNotNull);
  });

  Future<(MerchantOperationsController, List<Future<void> Function()?>)> pump(
    WidgetTester tester,
    _LiveSource source,
    InvoiceExtraction extraction,
  ) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(
        suppliers: const [Supplier(id: 'supplier', name: 'Supply Co')],
        products: const [
          Product(
            id: 'rice',
            name: 'Rice',
            category: 'Grocery',
            unit: 'kg',
            purchasePricePaisa: 10000,
            sellingPricePaisa: 13000,
            minimumStock: 1,
            stock: 5,
          ),
        ],
      ),
    );
    await operations.load('shop-1');
    final hooks = <Future<void> Function()?>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InvoiceVerificationScreen(
          operations: operations,
          extraction: extraction,
          dataSource: source,
          onConfirmDraft: (_, beforeSave) => hooks.add(beforeSave),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(4), '140');
    await tester.pumpAndSettle();
    return (operations, hooks);
  }

  InvoiceExtraction invoice(String type) => InvoiceExtraction(
    id: 'inv-1',
    supplierName: 'Supply Co',
    invoiceNumber: 'INV-42',
    invoiceDate: DateTime(2026, 12, 1),
    documentType: type,
    paidPaisa: 5000,
    lines: const [
      InvoiceExtractionLine(
        productName: 'Rice',
        quantity: 2,
        purchasePricePaisa: 12000,
      ),
    ],
  );

  Future<void> tapConfirm(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text(en.confirmToStock),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(en.confirmToStock));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.confirmToStock));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a quotation is blocked until the merchant says it is a purchase',
    (tester) async {
      final source = _LiveSource();
      final (_, hooks) = await pump(tester, source, invoice('QUOTATION'));
      // Printed paid amount is prefilled, not 0.
      expect(find.text('50.00'), findsOneWidget);
      expect(find.text(en.error('ERR-OCR-016')), findsOneWidget);
      await tapConfirm(tester);
      expect(hooks, isEmpty);

      await tester.ensureVisible(find.text(en.documentTypeName('QUOTATION')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.documentTypeName('QUOTATION')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.documentTypeName('PURCHASE_INVOICE')).last);
      await tester.pumpAndSettle();
      await tapConfirm(tester);
      expect(hooks.single, isNotNull);

      await hooks.single!();
      final body = source.confirmed.single;
      expect(body['id'], 'inv-1');
      expect(body['document_type'], 'PURCHASE_INVOICE');
      expect((body['transaction'] as Map)['paid_paisa'], 5000);
      expect((body['transaction'] as Map)['supplier_id'], 'supplier');
    },
  );

  testWidgets('server refusal stops the save; being offline does not', (
    tester,
  ) async {
    final source = _LiveSource();
    final (_, hooks) = await pump(tester, source, invoice('PURCHASE_INVOICE'));
    await tapConfirm(tester);
    source.refuse = const ApiException('ERR-OCR-013', 409);
    await expectLater(hooks.single!(), throwsA(isA<ApiException>()));
    source.refuse = const ApiException('ERR-SYNC-002', 0);
    await hooks.single!();
  });

  testWidgets('discount, VAT and charges from the memo set the posted total', (
    tester,
  ) async {
    final source = _LiveSource();
    final memo = InvoiceExtraction(
      id: 'inv-2',
      supplierName: 'Supply Co',
      invoiceNumber: 'INV-43',
      invoiceDate: DateTime(2026, 12, 1),
      paidPaisa: 5000,
      totalPaisa: 23500,
      discountPaisa: 2000,
      taxPaisa: 1000,
      chargesPaisa: 500,
      lines: const [
        InvoiceExtractionLine(
          productName: 'Rice',
          quantity: 2,
          purchasePricePaisa: 12000,
        ),
      ],
    );
    final (_, hooks) = await pump(tester, source, memo);
    // 240 - 20 + 10 + 5 = 235, the memo's grand total: no mismatch notice.
    expect(find.text(formatMoney(23500)), findsWidgets);
    expect(find.text(en.memoTotalDiffers(formatMoney(23500))), findsNothing);
    await tapConfirm(tester);
    await hooks.single!();
    final tx = source.confirmed.single['transaction'] as Map;
    expect(
      [tx['discount_paisa'], tx['tax_paisa'], tx['charges_paisa']],
      [2000, 1000, 500],
    );

    await tester.ensureVisible(find.widgetWithText(TextFormField, en.discount));
    await tester.enterText(
      find.widgetWithText(TextFormField, en.discount),
      '50',
    );
    await tester.pumpAndSettle();
    expect(find.text(en.memoTotalDiffers(formatMoney(23500))), findsOneWidget);
  });

  test(
    'adjustments belong to sales and purchases and keep the total positive',
    () {
      const item = TransactionItemDraft(
        productId: 'rice',
        quantity: 1,
        unitPricePaisa: 10000,
      );
      const purchase = TransactionDraft(
        kind: TransactionKind.purchase,
        items: [item],
        paidPaisa: 0,
        supplierId: 'supplier',
        discountPaisa: 1000,
        taxPaisa: 500,
        chargesPaisa: 200,
      );
      expect(purchase.totalPaisa, 9700);
      TransactionCalculator.validate(purchase);
      const sale = TransactionDraft(
        kind: TransactionKind.sale,
        items: [item],
        paidPaisa: 9900,
        discountPaisa: 100,
      );
      expect(sale.totalPaisa, 9900);
      TransactionCalculator.validate(sale);
      expect(
        () => TransactionCalculator.validate(
          const TransactionDraft(
            kind: TransactionKind.expense,
            items: [],
            paidPaisa: 1000,
            expenseCategory: 'rent',
            expenseAmountPaisa: 1000,
            taxPaisa: 10,
          ),
        ),
        throwsA(isA<TransactionValidationFailure>()),
      );
      expect(
        () => TransactionCalculator.validate(
          const TransactionDraft(
            kind: TransactionKind.purchase,
            items: [item],
            paidPaisa: 0,
            supplierId: 'supplier',
            discountPaisa: 10000,
          ),
        ),
        throwsA(isA<TransactionValidationFailure>()),
      );
    },
  );

  // ---- the shop's own memo to a customer: sale mode ----------------------------------------------------------

  InvoiceExtraction customerMemo({
    String name = 'Karim Mia',
    String phone = '',
  }) => InvoiceExtraction(
    id: 'memo-1',
    supplierName: 'Rahim Store',
    customerName: name,
    customerPhone: phone,
    invoiceNumber: '2207',
    invoiceDate: DateTime(2026, 12, 21),
    documentType: 'SALES_INVOICE',
    paidPaisa: 10000,
    discountPaisa: 1000,
    previousDuePaisa: 30000,
    lines: const [
      InvoiceExtractionLine(
        productName: 'Rice',
        quantity: 2,
        purchasePricePaisa: 7000,
      ),
    ],
  );

  Future<List<(TransactionDraft, Future<void> Function()?)>> pumpSale(
    WidgetTester tester,
    _LiveSource source,
    InvoiceExtraction extraction, {
    List<Customer> customers = const [
      Customer(
        id: 'karim',
        name: 'Karim Mia',
        phone: '01811556677',
        duePaisa: 30000,
      ),
      Customer(id: 'rina', name: 'Rina', phone: '01911000000'),
    ],
    double stock = 5,
  }) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(
        customers: customers,
        products: [
          Product(
            id: 'rice',
            name: 'Rice',
            category: 'Grocery',
            unit: 'kg',
            purchasePricePaisa: 5000,
            sellingPricePaisa: 6000,
            minimumStock: 1,
            stock: stock,
          ),
        ],
      ),
    );
    await operations.load('shop-1');
    final saved = <(TransactionDraft, Future<void> Function()?)>[];
    await tester.pumpWidget(const SizedBox()); // a fresh screen state per pump
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InvoiceVerificationScreen(
          operations: operations,
          extraction: extraction,
          dataSource: source,
          onConfirmDraft: (draft, beforeSave) => saved.add((draft, beforeSave)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return saved;
  }

  Future<void> tapSale(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text(en.confirmSale),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(en.confirmSale));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.confirmSale));
    await tester.pumpAndSettle();
  }

  testWidgets('a customer memo books a sale for the matched customer', (
    tester,
  ) async {
    final source = _LiveSource();
    final saved = await pumpSale(tester, source, customerMemo());
    // Sale mode: customer picker, no selling-price field, memo price label, old balance shown, not posted.
    expect(find.text(en.customer), findsWidgets);
    expect(find.widgetWithText(TextFormField, en.sellingPrice), findsNothing);
    expect(find.widgetWithText(TextFormField, en.unitPrice), findsOneWidget);
    expect(find.text(en.stockLeft('5')), findsOneWidget);
    expect(find.text(en.customerDueForMemo), findsOneWidget);
    expect(find.text(en.totalDueForInvoice), findsNothing);
    expect(
      find.text(en.memoOldBalance(formatMoney(30000), formatMoney(30000))),
      findsOneWidget,
    );
    await tapSale(tester);
    final (draft, hook) = saved.single;
    expect(draft.kind, TransactionKind.sale);
    expect(draft.customerId, 'karim');
    expect(draft.supplierId, isNull);
    expect(draft.items.single.sellingPricePaisa, isNull);
    expect(draft.totalPaisa, 13000); // 2 x 70 - 10
    await hook!();
    final tx = source.confirmed.single['transaction'] as Map;
    expect(
      [tx['kind'], tx['customer_id'], tx['discount_paisa'], tx['paid_paisa']],
      ['sale', 'karim', 1000, 10000],
    );
    expect(source.confirmed.single['document_type'], 'SALES_INVOICE');
  });

  testWidgets(
    'two customers with the same name are never guessed; the phone decides',
    (tester) async {
      const twins = [
        Customer(id: 'k1', name: 'Karim', phone: '01811556677'),
        Customer(id: 'k2', name: 'Karim', phone: '01711000000'),
      ];
      var saved = await pumpSale(
        tester,
        _LiveSource(),
        customerMemo(name: 'Karim'),
        customers: twins,
      );
      expect(find.text(en.chooseCustomer), findsOneWidget);
      await tapSale(tester);
      expect(saved, isEmpty);

      saved = await pumpSale(
        tester,
        _LiveSource(),
        customerMemo(name: 'Karim', phone: '01811-556677'),
        customers: twins,
      );
      expect(find.text(en.chooseCustomer), findsNothing);
      await tapSale(tester);
      expect(saved.single.$1.customerId, 'k1');
    },
  );

  testWidgets('an item row can be removed and only the rest is posted', (
    tester,
  ) async {
    final source = _LiveSource();
    final memo = customerMemo();
    final saved = await pumpSale(
      tester,
      source,
      InvoiceExtraction(
        id: memo.id,
        supplierName: memo.supplierName,
        customerName: memo.customerName,
        invoiceNumber: memo.invoiceNumber,
        invoiceDate: memo.invoiceDate,
        documentType: memo.documentType,
        paidPaisa: 0,
        lines: const [
          InvoiceExtractionLine(
            productName: 'Junk',
            quantity: 9,
            purchasePricePaisa: 100,
          ),
          InvoiceExtractionLine(
            productName: 'Rice',
            quantity: 2,
            purchasePricePaisa: 7000,
          ),
        ],
      ),
    );
    expect(find.byTooltip(en.remove), findsNWidgets(2));
    await tester.tap(find.byTooltip(en.remove).first);
    await tester.pumpAndSettle();
    expect(find.byTooltip(en.remove), findsOneWidget);
    await tapSale(tester);
    final item = saved.single.$1.items.single;
    expect([item.productId, item.quantity], ['rice', 2]);
  });

  testWidgets('walk-in needs full payment and short stock is shown', (
    tester,
  ) async {
    final saved = await pumpSale(
      tester,
      _LiveSource(),
      customerMemo(name: ''),
      customers: const [],
      stock: 1,
    );
    expect(find.text(en.notEnoughStock('1')), findsOneWidget);
    expect(find.text(en.addCustomerNamed('')), findsNothing);
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.walkInSale).last);
    await tester.pumpAndSettle();
    // Paid 100 of 130: a walk-in sale cannot leave a due.
    expect(find.text(en.error('ERR-TRANS-004')), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, en.invoicePaidAmount),
      '130',
    );
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-TRANS-004')), findsNothing);
    await tapSale(tester);
    expect(saved.single.$1.customerId, isNull);
    expect(saved.single.$1.paidPaisa, 13000);
  });

  testWidgets(
    'a memo line in dozens is booked as pieces with the dozen and its price kept',
    (tester) async {
      tester.view.physicalSize = const Size(900, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = _LiveSource();
      final operations = MerchantOperationsController(
        FakeMerchantOperationsRepository(
          suppliers: const [Supplier(id: 'supplier', name: 'Supply Co')],
          products: const [
            Product(
              id: 'egg',
              name: 'Egg',
              category: 'Grocery',
              unit: 'পিস',
              purchasePricePaisa: 1000,
              sellingPricePaisa: 1200,
              minimumStock: 1,
              stock: 0,
            ),
            Product(
              id: 'duck-egg',
              name: 'Duck Egg',
              category: 'Grocery',
              unit: 'পিস',
              purchasePricePaisa: 1500,
              sellingPricePaisa: 1800,
              minimumStock: 1,
              stock: 0,
            ),
          ],
        ),
      );
      await operations.load('shop-1');
      final hooks = <Future<void> Function()?>[];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: InvoiceVerificationScreen(
            operations: operations,
            extraction: InvoiceExtraction(
              id: 'inv-1',
              supplierName: 'Supply Co',
              invoiceNumber: 'M-7',
              invoiceDate: DateTime(2026, 12, 1),
              documentType: 'PURCHASE_INVOICE',
              paidPaisa: 60000,
              lines: const [
                InvoiceExtractionLine(
                  productName: 'ডিম',
                  quantity: 5,
                  unit: 'ডজন',
                  purchasePricePaisa: 12000,
                  matchedProductId: 'egg',
                ),
                InvoiceExtractionLine(
                  productName: 'ডিম',
                  quantity: 1,
                  purchasePricePaisa: 1500,
                  candidates: [('egg', 'Egg'), ('duck-egg', 'Duck Egg')],
                ),
                InvoiceExtractionLine(
                  productName: 'ডিম',
                  quantity: 24,
                  purchasePricePaisa: 4500,
                  matchedProductId: 'duck-egg',
                  writtenTotalPaisa: 10800, // the reader lost a 0 of 1080/-
                  expectedTotalPaisa: 108000,
                  calculatedTotal: false,
                ),
                InvoiceExtractionLine(
                  productName: 'ডিম',
                  quantity: 1,
                  purchasePricePaisa: 1500,
                  matchedProductId: 'duck-egg',
                  calculatedTotal: true,
                ),
              ],
            ),
            dataSource: source,
            onConfirmDraft: (_, beforeSave) => hooks.add(beforeSave),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('= 60 পিস'), findsOneWidget); // never 5 pieces
      expect(find.text(en.totalNotWritten), findsOneWidget);
      // A written amount that disagrees with quantity x rate is shown, never replaced.
      expect(
        find.text(
          en.memoAmountDiffers(formatMoney(10800), formatMoney(108000)),
        ),
        findsOneWidget,
      );
      // Two products fit the second line: nothing is picked until the merchant taps one.
      expect(find.text(en.chooseProduct), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'Duck Egg'));
      await tester.pumpAndSettle();
      for (final field
          in find
              .widgetWithText(TextFormField, en.sellingPrice)
              .evaluate()
              .toList()) {
        await tester.enterText(find.byWidget(field.widget), '20');
      }
      await tester.pumpAndSettle();
      await tapConfirm(tester);
      await hooks.single!();
      final items = (source.confirmed.single['transaction'] as Map)['items'];
      expect(items[0], {
        'product_id': 'egg',
        'quantity': 60.0,
        'unit_price_paisa': 1000,
        'selling_price_paisa': 2000,
        'entered_quantity': 5.0,
        'entered_unit': 'ডজন',
        'unit_factor': 12.0,
        'entered_price_paisa': 12000,
      });
      expect(items[1]['product_id'], 'duck-egg');
      expect(
        items[2]['quantity'],
        24,
      ); // posted as quantity x rate, as the merchant left it
      expect(items[1].containsKey('entered_unit'), isFalse);
    },
  );
}
