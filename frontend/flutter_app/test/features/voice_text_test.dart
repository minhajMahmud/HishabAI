import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/transactions/data/datasources/voice_transaction_data_source.dart';
import 'package:hishab_ai/features/transactions/data/models/voice_transaction_response.dart';
import 'package:hishab_ai/features/transactions/data/services/voice_recorder.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/voice_review_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/core/widgets/money_text.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/voice_transaction_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

/// Server-backed source double: records the text it was asked to parse.
class _ServerVoice implements VoiceTransactionDataSource {
  String? parsed;
  String? transcribedPath;
  bool fileExistedAtUpload = false;

  @override
  Future<VoiceTransactionResponse> transcribe(String audioPath) async {
    transcribedPath = audioPath;
    fileExistedAtUpload = File(audioPath).existsSync();
    return parseText('spoken sale');
  }

  @override
  bool get isDemo => false;

  @override
  Future<VoiceTransactionResponse> processSample({required bool isBangla}) =>
      throw UnimplementedError();

  @override
  Future<VoiceTransactionResponse> parseText(String text) async {
    parsed = text;
    return VoiceTransactionResponse(
      transcript: text,
      audioClear: true,
      confidence: 0.9,
      kind: TransactionKind.sale,
      customerName: 'Rahim',
    );
  }
}

/// Microphone double: writes a small file on start so the upload/cleanup path is real.
class _FakeMic implements VoiceRecorder {
  _FakeMic({this.allowed = true});

  final bool allowed;
  String? path;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<void> start(String path) async {
    this.path = path;
    File(path).writeAsBytesSync([0, 1, 2]);
  }

  @override
  Future<String?> stop() async => path;

  @override
  Future<void> cancel() async {}

  @override
  Stream<double> levels() => Stream.value(0.5);

  @override
  Future<void> dispose() async {}
}

Future<void> pumpVoice(
  WidgetTester tester,
  VoiceTransactionDataSource source, {
  VoiceRecorder? mic,
}) async {
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final operations = MerchantOperationsController(
    FakeMerchantOperationsRepository(),
  );
  await operations.load('shop-1');
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      home: VoiceTransactionScreen(
        operations: operations,
        dataSource: source,
        recorder: mic,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('VoiceDraftOut maps to an unsaved draft with missing fields', () {
    final draft = voiceDraftFromJson({
      'status': 'requires_clarification',
      'processing_id': 'p1',
      'transcription': 'Rahim 2 kg rice',
      'transcription_confidence': null,
      'extraction_confidence': 0.55,
      'extracted_data': {
        'kind': 'sale',
        'customer': {'id': 'c1', 'name': 'Rahim', 'matched': true},
        'product': null,
        'quantity': 2,
        'unit': 'kg',
        'unit_price_paisa': null,
        'total_paisa': null,
        'paid_paisa': 0,
        'due_paisa': null,
      },
      'validation': {
        'is_valid': false,
        'requires_clarification': true,
        'missing_fields': ['product', 'unit_price'],
        'warnings': [],
        'error_ids': ['ERR-VOICE-005'],
      },
    });
    expect(draft.kind, TransactionKind.sale);
    expect(draft.customerName, 'Rahim');
    expect(draft.productName, isNull);
    expect(draft.quantity, 2.0);
    expect(draft.paidPaisa, 0);
    expect(draft.confidence, 0.55);
    expect(draft.missingFields, ['product', 'unit_price']);
    expect(draft.paymentMethod, isNull);
    expect(draft.customerCandidates, isEmpty);
    expect(draft.occurredAt, isNull);
  });

  test('spoken method, past day and candidates reach the review model', () {
    final draft = voiceDraftFromJson({
      'processing_id': 'p2',
      'transcription': 'গতকাল রহিম বিকাশে ৫০০ টাকা দিয়েছে',
      'transcription_confidence': 0.9,
      'extraction_confidence': 0.5,
      'extracted_data': {
        'kind': 'customer_payment',
        'customer': null,
        'product': null,
        'quantity': null,
        'unit': null,
        'unit_price_paisa': null,
        'total_paisa': 50000,
        'paid_paisa': 50000,
        'due_paisa': 0,
        'payment_method': 'MOBILE_BANKING',
        'occurred_on': '2020-01-05',
        'customer_candidates': [
          {'id': 'c1', 'name': 'আব্দুর রহিম', 'matched': false},
          {'id': 'c2', 'name': 'রহিম উদ্দিন', 'matched': false},
        ],
        'product_candidates': [],
      },
      'validation': {
        'is_valid': false,
        'requires_clarification': true,
        'missing_fields': ['customer'],
        'warnings': ['ambiguous_customer'],
        'error_ids': ['ERR-VOICE-011'],
      },
    });
    expect(draft.paymentMethod, 'MOBILE_BANKING');
    expect(draft.customerCandidates, ['আব্দুর রহিম', 'রহিম উদ্দিন']);
    expect(
      (draft.occurredAt!.year, draft.occurredAt!.month, draft.occurredAt!.day),
      (2020, 1, 5),
    );
  });

  test('a new spoken customer name reaches the review model', () {
    final draft = voiceDraftFromJson({
      'transcription': 'রহিমকে ৫০০ টাকা বাকি দিলাম',
      'extraction_confidence': 0.5,
      'extracted_data': {
        'kind': 'sale',
        'customer': null,
        'product': null,
        'spoken_customer_name': 'রহিম',
      },
      'validation': {'missing_fields': <String>[]},
    });
    expect(draft.customerName, isNull);
    expect(draft.spokenCustomerName, 'রহিম');
  });

  testWidgets(
    'typed text goes to the parser and opens the review, no fake recording',
    (tester) async {
      final source = _ServerVoice();
      await pumpVoice(tester, source);
      expect(find.text(en.startDemoRecording), findsNothing);

      await tester.ensureVisible(find.text(en.makeDraft));
      await tester.pump();
      await tester.tap(find.text(en.makeDraft));
      await tester.pump();
      expect(find.text(en.typeTransactionRequired), findsOneWidget);
      expect(source.parsed, isNull);

      await tester.enterText(find.byType(TextField), 'Sold rice to Rahim');
      await tester.ensureVisible(find.text(en.makeDraft));
      await tester.pump();
      await tester.tap(find.text(en.makeDraft));
      await tester.pumpAndSettle();
      expect(source.parsed, 'Sold rice to Rahim');
      expect(find.byType(VoiceReviewScreen), findsOneWidget);
    },
  );

  testWidgets('a spoken expense opens the review and saves as an expense', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: const VoiceTransactionResponse(
            transcript: 'Electricity bill 500',
            audioClear: true,
            confidence: 1,
            kind: TransactionKind.expense,
            rawKind: 'expense',
            paidPaisa: 50000,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(en.expenseCategory), findsOneWidget);
    expect(find.text(en.productName), findsNothing);

    await tester.tap(find.text(en.continueLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.saveTransaction));
    await tester.pumpAndSettle();
    final draft = repository.transactionDrafts.single;
    expect(draft.kind, TransactionKind.expense);
    expect(draft.expenseCategory, 'Electricity bill 500');
    expect((draft.totalPaisa, draft.paidPaisa), (50000, 50000));
    expect(draft.items, isEmpty);
  });

  testWidgets('spoken new customer and product are added on continue', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: const VoiceTransactionResponse(
            transcript: 'বিকি ২ কেজি মিনিকেট চাল ৮০ টাকা করে কিনেছে',
            audioClear: true,
            confidence: 1,
            kind: TransactionKind.sale,
            rawKind: 'sale',
            quantity: 2,
            unit: 'kg',
            unitPricePaisa: 8000,
            spokenCustomerName: 'বিকি',
            spokenProductName: 'মিনিকেট চাল',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(en.newProductWillBeAdded('মিনিকেট চাল')),
      findsOneWidget,
    );
    expect(find.textContaining('মিনিকেট চাল'), findsWidgets);

    await tester.tap(find.text(en.continueLabel));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repository.savedCustomers.single.name, 'বিকি');
    final product = repository.savedProducts.single;
    expect(
      (product.name, product.unit, product.sellingPricePaisa),
      ('মিনিকেট চাল', 'kg', 8000),
    );
    // Sold before it was ever entered: the sold quantity becomes its opening stock.
    expect(repository.openingStocks[product.id], 2);

    await tester.tap(find.text(en.saveTransaction));
    await tester.pumpAndSettle();
    final draft = repository.transactionDrafts.single;
    expect(draft.customerId, repository.savedCustomers.single.id);
    expect(draft.items.single.productId, product.id);
    expect((draft.totalPaisa, draft.paidPaisa), (16000, 16000));
  });

  testWidgets('a payment from a customer not in the list adds that customer', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: const VoiceTransactionResponse(
            transcript: 'জামাল ৫০০ টাকা জমা দিল',
            audioClear: true,
            confidence: 1,
            kind: null,
            rawKind: 'customer_payment',
            paidPaisa: 50000,
            spokenCustomerName: 'জামাল',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(en.newCustomerWillBeAdded('জামাল')),
      findsOneWidget,
    );

    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final customer = repository.savedCustomers.single;
    expect(customer.name, 'জামাল');
    final payment = repository.recordedPayments.single;
    expect((payment.partyId, payment.amountPaisa), (customer.id, 50000));
    expect(payment.direction, PaymentDirection.customerReceipt);
  });

  testWidgets('several products said at once open one bill at stock prices', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Product shampoo(String id, String name, int sell) => Product(
      id: id,
      name: name,
      category: 'Cosmetics',
      unit: 'পিস',
      purchasePricePaisa: 100,
      sellingPricePaisa: sell,
      minimumStock: 0,
      stock: 50,
    );
    final repository = FakeMerchantOperationsRepository(
      products: [
        shampoo('dv', 'Dove Shampoo', 400),
        shampoo('s', 'Sunsilk Shampoo', 300),
      ],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: const VoiceTransactionResponse(
            transcript: 'দুই পিস ডাব শ্যাম্পু আর তিন পিস সানসিল্ক শ্যাম্পু',
            audioClear: true,
            confidence: 1,
            kind: TransactionKind.sale,
            rawKind: 'sale',
            items: [
              VoiceItem(productId: 'dv', quantity: 2, unit: 'piece'),
              VoiceItem(productId: 's', quantity: 3, unit: 'piece'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.itemsInBill(2)), findsOneWidget);
    // No price said: each line takes the product's selling price.
    expect(find.text(formatMoney(800)), findsOneWidget);
    expect(find.text(formatMoney(900)), findsOneWidget);

    await tester.tap(find.text(en.continueLabel));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ManualTransactionScreen), findsOneWidget);
    expect(find.text('Dove Shampoo'), findsWidgets);
    expect(find.text('Sunsilk Shampoo'), findsWidgets);
  });

  testWidgets('only the money handed over was said: stock price, then change', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeMerchantOperationsRepository(
      products: [
        const Product(
          id: 'r',
          name: 'Rice',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 6000,
          sellingPricePaisa: 8000,
          minimumStock: 0,
          stock: 10,
        ),
      ],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: const VoiceTransactionResponse(
            transcript: 'দুই কেজি চাল নিল দুইশ টাকা দিল',
            audioClear: true,
            confidence: 1,
            kind: TransactionKind.sale,
            rawKind: 'sale',
            productName: 'Rice',
            quantity: 2,
            unit: 'kg',
            unitPricePaisa: 10000,
            paidPaisa: 20000,
            priceFromTotal: true,
            totalFromPaid: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 2 kg at the stock price ৳80 is ৳160; of the ৳200 handed over, ৳40 goes back.
    expect(find.text(formatMoney(16000)), findsWidgets);
    expect(find.text(en.changeToReturn), findsOneWidget);
    expect(find.text(formatMoney(4000)), findsOneWidget);
  });

  testWidgets('a bill of several products prices from stock and gives change', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Product item(String id, String unit, int sell) => Product(
      id: id,
      name: id,
      category: 'Grocery',
      unit: unit,
      purchasePricePaisa: 100,
      sellingPricePaisa: sell,
      minimumStock: 0,
      stock: 14,
    );
    final repository = FakeMerchantOperationsRepository(
      products: [item('Rice', 'kg', 8000), item('Dal', 'kg', 10000), item('Oil', 'বস্তা', 90000)],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    Future<void> open(List<VoiceItem> items) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceReviewScreen(
          operations: operations,
          dataSource: _ServerVoice(),
          response: VoiceTransactionResponse(
            transcript: 'bill',
            audioClear: true,
            confidence: 1,
            kind: TransactionKind.sale,
            rawKind: 'sale',
            paidPaisa: 20000,
            totalFromPaid: true,
            items: items,
          ),
        ),
      ),
    );
    await open(const [
      VoiceItem(productId: 'Rice', quantity: 1, unit: 'kg'),
      VoiceItem(productId: 'Dal', quantity: 1, unit: 'kg'),
    ]);
    await tester.pumpAndSettle();
    // ৳80 + ৳100 at stock prices; ৳200 handed over, ৳20 back.
    expect(find.text(formatMoney(18000)), findsOneWidget);
    expect(find.text(en.changeToReturn), findsOneWidget);
    expect(find.text(formatMoney(2000)), findsOneWidget);

    // A new product has no price: typed on its line, then the bill totals and shows the change.
    await open(const [
      VoiceItem(productId: 'Rice', quantity: 1, unit: 'kg'),
      VoiceItem(spokenProductName: 'ডাল', quantity: 1, unit: 'kg'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text(en.changeToReturn), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, '${en.sellingPrice} (${en.pricePerUnit('kg')})'),
      '100',
    );
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(18000)), findsOneWidget);
    expect(find.text(formatMoney(2000)), findsOneWidget);

    // Oil is counted in sacks: a litre cannot be priced, and the bill says why.
    await open(const [
      VoiceItem(productId: 'Oil', quantity: 1, unit: 'litre'),
      VoiceItem(productId: 'Rice', quantity: 1, unit: 'kg'),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Oil: This product is counted in বস্তা'), findsOneWidget);
  });

  testWidgets('offline demo cannot parse text and says so', (tester) async {
    await pumpVoice(tester, const DemoVoiceTransactionDataSource());
    expect(find.text(en.startDemoRecording), findsWidgets);
    await tester.enterText(find.byType(TextField), 'Sold rice');
    await tester.ensureVisible(find.text(en.makeDraft));
    await tester.pump();
    await tester.tap(find.text(en.makeDraft));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceReviewScreen), findsNothing);
    expect(find.text(en.error('ERR-SYNC-002')), findsOneWidget);
  });

  testWidgets(
    'live recording uploads the audio, opens the draft and deletes the file',
    (tester) async {
      final source = _ServerVoice();
      final mic = _FakeMic();
      await pumpVoice(tester, source, mic: mic);

      await tester.runAsync(() async {
        await tester.tap(find.text(en.startRecording));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.text(en.recordingInProgress), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text(en.stopRecording));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(source.transcribedPath, mic.path);
      expect(source.fileExistedAtUpload, isTrue);
      expect(find.byType(VoiceReviewScreen), findsOneWidget);
      expect(File(mic.path!).existsSync(), isFalse);
    },
  );

  testWidgets('denied microphone explains how to continue', (tester) async {
    await pumpVoice(tester, _ServerVoice(), mic: _FakeMic(allowed: false));
    await tester.tap(find.text(en.startRecording));
    await tester.pumpAndSettle();
    expect(find.text(en.micPermissionDenied), findsOneWidget);
    expect(find.text(en.recordingInProgress), findsNothing);
  });
}
