import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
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

  testWidgets('a quotation is blocked until the merchant says it is a purchase', (
    tester,
  ) async {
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
  });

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
}
