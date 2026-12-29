import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/app.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/widgets/hishab_ui.dart';
import 'package:hishab_ai/core/routing/app_routes.dart';
import 'package:hishab_ai/features/authentication/data/repositories/mock_auth_repository.dart';
import 'package:hishab_ai/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:hishab_ai/features/ai_insights/data/datasources/insight_data_source.dart';
import 'package:hishab_ai/features/ai_insights/domain/entities/business_insight.dart';
import 'package:hishab_ai/features/ai_insights/presentation/screens/insights_screen.dart';
import 'package:hishab_ai/features/finance/data/datasources/cash_flow_forecast_data_source.dart';
import 'package:hishab_ai/features/finance/domain/entities/cash_flow_estimate.dart';
import 'package:hishab_ai/features/finance/presentation/screens/cash_flow_forecast_screen.dart';
import 'package:hishab_ai/features/finance/presentation/screens/profit_loss_screen.dart';
import 'package:hishab_ai/features/invoices/data/datasources/invoice_ocr_data_source.dart';
import 'package:hishab_ai/features/invoices/data/models/invoice_extraction.dart';
import 'package:hishab_ai/features/invoices/presentation/screens/invoice_capture_screen.dart';
import 'package:hishab_ai/features/transactions/data/datasources/voice_transaction_data_source.dart';
import 'package:hishab_ai/features/transactions/data/models/voice_transaction_response.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/mock_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/voice_review_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/voice_transaction_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/transaction_confirmation_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'support/fake_merchant_operations_repository.dart';

const bn = AppStrings.bn;
const en = AppStrings.en;

Future<MockAuthRepository> seededAuth() async {
  final auth = MockAuthRepository();
  await auth.register(
    fullName: 'Rahim',
    mobile: '01712345678',
    password: 'Rahim@123',
  );
  return auth;
}

Future<void> login(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), '01712345678');
  await tester.enterText(find.byType(TextFormField).at(1), 'Rahim@123');
  await tester.tap(find.text(bn.loginAsOwner));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    // Narrow (360 dp) but tall phone: catches small-screen overflow; long forms fit without scrolling.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(720, 2400);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets('boots to Bangla login; empty submit shows field errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      HishabApp(
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
      ),
    );
    expect(find.text(bn.appTitle), findsOneWidget);
    await tester.tap(find.text(bn.loginAsOwner));
    await tester.pump();
    expect(find.text(bn.error('ERR-AUTH-003')), findsOneWidget);
    expect(find.text(bn.error('ERR-AUTH-008')), findsOneWidget);
  });

  testWidgets('wrong password shows ERR-AUTH-012', (tester) async {
    await tester.pumpWidget(HishabApp(authRepository: await seededAuth()));
    await tester.enterText(find.byType(TextFormField).at(0), '01712345678');
    await tester.enterText(find.byType(TextFormField).at(1), 'Wrong@123');
    await tester.tap(find.text(bn.loginAsOwner));
    await tester.pumpAndSettle();
    expect(find.text(bn.error('ERR-AUTH-012')), findsOneWidget);
  });

  testWidgets('password visibility can be toggled without losing input', (
    tester,
  ) async {
    await tester.pumpWidget(
      HishabApp(
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
      ),
    );
    final passwordField = find.byType(TextFormField).at(1);
    final editablePassword = find.byType(EditableText).at(1);
    await tester.enterText(passwordField, 'Rahim@123');
    expect(tester.widget<EditableText>(editablePassword).obscureText, isTrue);

    await tester.tap(find.byTooltip(bn.showPassword));
    await tester.pump();
    expect(tester.widget<EditableText>(editablePassword).obscureText, isFalse);
    expect(find.text('Rahim@123'), findsOneWidget);

    await tester.tap(find.byTooltip(bn.hidePassword));
    await tester.pump();
    expect(tester.widget<EditableText>(editablePassword).obscureText, isTrue);
    expect(
      tester.widget<TextFormField>(passwordField).controller!.text,
      'Rahim@123',
    );
  });

  testWidgets('manual sale writes its ledger only after confirmation', (
    tester,
  ) async {
    final repository = FakeMerchantOperationsRepository(
      customers: const [
        Customer(id: 'customer-1', name: 'Nadia', phone: '01712345678'),
      ],
      products: const [
        Product(
          id: 'product-1',
          name: 'Rice',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 400,
          sellingPricePaisa: 500,
          minimumStock: 1,
          stock: 5,
        ),
      ],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ManualTransactionScreen(operations: operations),
      ),
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nadia').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.addProductToBill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rice').last);
    await tester.pump();
    await tester.tap(find.text(en.addNProducts(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.verifyAction));
    await tester.pumpAndSettle();
    expect(repository.transactionWrites, 0);
    expect(repository.ledgerEntries, isEmpty);

    await tester.tap(find.text(en.saveTransaction));
    await tester.pumpAndSettle();
    expect(repository.transactionWrites, 1);
    expect(repository.ledgerEntries, hasLength(1));
    expect(repository.ledgerEntries.single.deltaPaisa, 500);
  });

  testWidgets('manual purchase labels its unit price as purchase price', (
    tester,
  ) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(
        suppliers: const [Supplier(id: 'supplier-1', name: 'Supply Co')],
        products: const [
          Product(
            id: 'product-1',
            name: 'Rice',
            category: 'Grocery',
            unit: 'kg',
            purchasePricePaisa: 400,
            sellingPricePaisa: 500,
            minimumStock: 1,
            stock: 5,
          ),
        ],
      ),
    );
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ManualTransactionScreen(
          operations: operations,
          initialKind: TransactionKind.purchase,
          initialSupplierId: 'supplier-1',
          initialProductId: 'product-1',
          initialQuantity: 2,
          initialUnitPricePaisa: 400,
        ),
      ),
    );

    expect(find.text(en.pricePerUnit('kg')), findsOneWidget);
    expect(find.text(en.unitPriceLabel), findsNothing);
  });

  testWidgets('transaction confirmation disables repeat submission', (
    tester,
  ) async {
    final gate = Completer<void>();
    final repository = FakeMerchantOperationsRepository(transactionGate: gate);
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: TransactionConfirmationScreen(
          operations: operations,
          draft: const TransactionDraft(
            kind: TransactionKind.expense,
            items: [],
            paidPaisa: 100,
            expenseAmountPaisa: 100,
            expenseCategory: 'Supplies',
          ),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text(en.saveTransaction),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(en.saveTransaction));
    await tester.pump();
    expect(repository.transactionWrites, 1);
    expect(
      tester
          .widget<HxButton>(find.widgetWithText(HxButton, en.saveTransaction))
          .busy,
      isTrue,
    );

    await tester.tap(find.text(en.saveTransaction));
    expect(repository.transactionWrites, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(repository.transactionWrites, 1);
  });

  testWidgets('register → shop setup wizard → welcome → owner dashboard', (
    tester,
  ) async {
    await tester.pumpWidget(
      HishabApp(
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
      ),
    );
    await tester.tap(find.text(bn.createAccount));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'মোঃ রহিম');
    await tester.enterText(fields.at(1), '01812345678');
    await tester.enterText(fields.at(3), 'Rahim@123');
    await tester.enterText(fields.at(4), 'Rahim@123');
    await tester.ensureVisible(find.text(bn.signupAsOwner));
    await tester.tap(find.text(bn.signupAsOwner));
    await tester.pumpAndSettle();
    // Terms are required before an account is created.
    expect(find.text(bn.termsRequired), findsOneWidget);
    expect(find.text(bn.shopSetupTitle), findsNothing);
    await tester.tap(find.byType(Checkbox));
    await tester.tap(find.text(bn.signupAsOwner));
    await tester.pumpAndSettle();

    // Step 1: owner name and mobile are pre-filled from the account.
    expect(find.text(bn.shopSetupTitle), findsOneWidget);
    expect(find.text('মোঃ রহিম'), findsOneWidget);
    expect(find.text('01812345678'), findsOneWidget);
    await tester.ensureVisible(find.text(bn.next));
    await tester.tap(find.text(bn.next));
    await tester.pump();
    expect(find.text(bn.error('ERR-SHOP-001')), findsOneWidget);
    expect(find.text(bn.error('ERR-SHOP-009')), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, bn.shopName),
      'রহিম জেনারেল স্টোর',
    );
    await tester.tap(
      find.byWidgetPredicate((w) => w is DropdownButtonFormField<String>).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(bn.businessTypeLabel('grocery')).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, bn.shopAddress),
      'Maijdee',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, bn.districtOptional),
      'Noakhali',
    );
    await tester.ensureVisible(find.text(bn.next));
    await tester.tap(find.text(bn.next));
    await tester.pumpAndSettle();

    // Step 2: business settings.
    expect(find.text(bn.currencyBdt), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, bn.openingCash),
      '250.00',
    );
    await tester.ensureVisible(find.text(bn.next));
    await tester.tap(find.text(bn.next));
    await tester.pumpAndSettle();

    // Step 3: review; editing goes back with the entered data kept.
    expect(find.text('Maijdee, Noakhali'), findsOneWidget);
    await tester.tap(find.text(bn.edit).first);
    await tester.pumpAndSettle();
    expect(find.text('রহিম জেনারেল স্টোর'), findsOneWidget);
    await tester.ensureVisible(find.text(bn.next));
    await tester.tap(find.text(bn.next));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(bn.next));
    await tester.tap(find.text(bn.next));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(bn.createShop));
    await tester.tap(find.text(bn.createShop));
    await tester.pumpAndSettle();

    // Welcome only after the shop exists; no figures on it.
    expect(find.text(bn.welcomeTitle('রহিম জেনারেল স্টোর')), findsOneWidget);
    expect(find.text(bn.todaySales), findsNothing);
    await tester.ensureVisible(find.text(bn.goToDashboard));
    await tester.tap(find.text(bn.goToDashboard));
    await tester.pumpAndSettle();

    expect(
      find.text('রহিম জেনারেল স্টোর'),
      findsOneWidget,
    ); // dashboard app bar
    expect(find.textContaining(bn.todaySales), findsOneWidget);
    expect(find.text(bn.gettingStarted), findsOneWidget);
  });

  testWidgets(
    'dashboard renders calculated fixture figures and low-stock alert',
    (tester) async {
      final now = DateTime.now();
      final operations = MerchantOperationsController(
        FakeMerchantOperationsRepository(
          suppliers: const [
            Supplier(id: 'supplier', name: 'Supply Co', outstandingPaisa: 600),
          ],
          products: const [
            Product(
              id: 'rice',
              name: 'Rice',
              category: 'Grocery',
              unit: 'kg',
              purchasePricePaisa: 500,
              sellingPricePaisa: 800,
              minimumStock: 2,
              stock: 2,
            ),
          ],
          transactions: [
            TransactionRecord(
              id: 'sale',
              kind: TransactionKind.sale,
              totalPaisa: 800,
              paidPaisa: 500,
              duePaisa: 300,
              occurredAt: now,
              syncStatus: 'SYNCED',
              paymentMethod: 'CASH',
              items: [
                TransactionItemDraft(
                  productId: 'rice',
                  quantity: 1,
                  unitPricePaisa: 800,
                ),
              ],
            ),
          ],
          payments: [
            PaymentRecord(
              id: 'receipt',
              direction: PaymentDirection.customerReceipt,
              partyId: 'customer',
              partyName: 'Nadia',
              amountPaisa: 200,
              method: 'CASH',
              occurredAt: now,
              syncStatus: 'SYNCED',
            ),
          ],
        ),
      );
      await operations.load('shop-1');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: DashboardScreen(
            shopName: 'Test Shop',
            operations: operations,
            openingCashPaisa: 10000,
            onCustomers: () {},
            onInventory: () {},
            onNotifications: () {},
            onInsights: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Today's sales ৳ 8"), findsOneWidget);
      expect(find.text('৳ 107'), findsOneWidget);
      expect(find.textContaining('৳ 6'), findsAtLeastNWidgets(1));
      // Only the customer step is left of the setup checklist.
      expect(find.text(en.stepsLeft(1)), findsOneWidget);
      expect(find.text('Add customer'), findsNothing);
      await tester.ensureVisible(find.text(en.gettingStarted));
      await tester.tap(find.text(en.gettingStarted));
      await tester.pumpAndSettle();
      expect(find.text('Add customer'), findsOneWidget);
      expect(find.text(en.addProduct), findsNothing);

      await tester.tap(find.byTooltip(en.hideBalance));
      await tester.pumpAndSettle();
      expect(find.text('৳ 107'), findsNothing);
      await tester.scrollUntilVisible(
        find.text(en.lowStockTitle('Rice')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(en.lowStockTitle('Rice')), findsOneWidget);
    },
  );

  testWidgets('profit and loss screen uses historical cost fixtures', (
    tester,
  ) async {
    final now = DateTime.now();
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(
        products: const [
          Product(
            id: 'rice',
            name: 'Rice',
            category: 'Grocery',
            unit: 'kg',
            purchasePricePaisa: 900,
            sellingPricePaisa: 1000,
            minimumStock: 1,
            stock: 5,
          ),
        ],
        transactions: [
          TransactionRecord(
            id: 'sale',
            kind: TransactionKind.sale,
            totalPaisa: 2000,
            paidPaisa: 2000,
            duePaisa: 0,
            occurredAt: now,
            syncStatus: 'SYNCED',
            items: [
              TransactionItemDraft(
                productId: 'rice',
                quantity: 2,
                unitPricePaisa: 1000,
              ),
            ],
          ),
          TransactionRecord(
            id: 'expense',
            kind: TransactionKind.expense,
            totalPaisa: 300,
            paidPaisa: 300,
            duePaisa: 0,
            occurredAt: now,
            syncStatus: 'SYNCED',
            items: const [],
          ),
        ],
        priceHistories: {
          'rice': [
            ProductPriceChange(
              purchasePricePaisa: 600,
              sellingPricePaisa: 1000,
              effectiveAt: now.subtract(const Duration(days: 1)),
            ),
          ],
        },
      ),
    );
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ProfitLossScreen(operations: operations),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('৳ 20'), findsOneWidget);
    expect(find.text('৳ 12'), findsOneWidget);
    expect(find.text('৳ 8'), findsOneWidget);
    expect(find.text('৳ 3'), findsOneWidget);
    expect(find.text('৳ 5'), findsAtLeastNWidgets(1));
  });

  testWidgets('voice sample must pass review and explicit confirmation', (
    tester,
  ) async {
    final repository = FakeMerchantOperationsRepository(
      customers: const [Customer(id: 'rahim', name: 'Rahim')],
      products: const [
        Product(
          id: 'rice',
          name: 'Rice',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 10000,
          sellingPricePaisa: 15000,
          minimumStock: 1,
          stock: 5,
        ),
      ],
    );
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceTransactionScreen(operations: operations),
      ),
    );

    await tester.tap(find.text(en.startDemoRecording));
    await tester.pump();
    expect(find.text(en.recordingInProgress), findsOneWidget);
    await tester.tap(find.text(en.stopRecording));
    await tester.pumpAndSettle();
    expect(find.text(en.transcript), findsOneWidget);

    await tester.ensureVisible(find.text(en.continueLabel));
    await tester.tap(find.text(en.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(en.confirmTransaction), findsOneWidget);
    expect(repository.transactionWrites, 0);

    await tester.ensureVisible(find.text(en.saveTransaction));
    await tester.tap(find.text(en.saveTransaction));
    await tester.pumpAndSettle();
    expect(repository.transactionWrites, 1);
    expect(repository.transactionDrafts.single.totalPaisa, 30000);
    expect(repository.transactionDrafts.single.paidPaisa, 10000);
  });

  testWidgets(
    'voice review asks for missing quantity and blocks low confidence',
    (tester) async {
      final operations = MerchantOperationsController(
        FakeMerchantOperationsRepository(
          customers: const [Customer(id: 'rahim', name: 'Rahim')],
          products: const [
            Product(
              id: 'rice',
              name: 'Rice',
              category: 'Grocery',
              unit: 'kg',
              purchasePricePaisa: 10000,
              sellingPricePaisa: 15000,
              minimumStock: 1,
              stock: 5,
            ),
          ],
        ),
      );
      await operations.load('shop-1');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: VoiceReviewScreen(
            operations: operations,
            response: VoiceTransactionResponse(
              transcript: 'Rice sale',
              audioClear: true,
              confidence: 0.4,
              kind: TransactionKind.sale,
              customerName: 'Rahim',
              productName: 'Rice',
              unitPricePaisa: 15000,
              paidPaisa: 10000,
              missingFields: const ['quantity'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Please clarify this field: Quantity'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      var continueButton = tester.widget<HxButton>(
        find.widgetWithText(HxButton, en.continueLabel),
      );
      expect(continueButton.onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, en.quantity),
        '2',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      continueButton = tester.widget<HxButton>(
        find.widgetWithText(HxButton, en.continueLabel),
      );
      expect(continueButton.onPressed, isNotNull);
    },
  );

  testWidgets('unclear voice sample shows retry and manual entry', (
    tester,
  ) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(),
    );
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: VoiceTransactionScreen(
          operations: operations,
          dataSource: _FixedVoiceDataSource(
            const VoiceTransactionResponse(
              transcript: '',
              audioClear: false,
              confidence: 0,
              kind: null,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text(en.startDemoRecording));
    await tester.pump();
    await tester.tap(find.text(en.stopRecording));
    await tester.pumpAndSettle();
    expect(find.text(en.speechUnclear), findsOneWidget);
    expect(find.text(en.sayAgain), findsOneWidget);
    expect(find.text(en.enterManually), findsOneWidget);
  });

  testWidgets(
    'invoice capture opens editable purchase review and saves once on confirm',
    (tester) async {
      final imagePath = await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'hishab-invoice',
        );
        final imageFile = File('${directory.path}/invoice.png');
        await imageFile.writeAsBytes([
          137,
          80,
          78,
          71,
          13,
          10,
          26,
          10,
          0,
          0,
          0,
          13,
          73,
          72,
          68,
          82,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          1,
          8,
          6,
          0,
          0,
          0,
          31,
          21,
          196,
          137,
          0,
          0,
          0,
          11,
          73,
          68,
          65,
          84,
          120,
          156,
          99,
          96,
          0,
          2,
          0,
          0,
          5,
          0,
          1,
          168,
          90,
          8,
          178,
          0,
          0,
          0,
          0,
          73,
          69,
          78,
          68,
          174,
          66,
          96,
          130,
        ]);
        return (directory: directory, path: imageFile.path);
      });
      expect(imagePath, isNotNull);
      final imageFilePath = imagePath!.path;
      addTearDown(() async {
        await tester.runAsync(() async {
          try {
            await imagePath.directory.delete(recursive: true);
          } on FileSystemException {
            // Windows keeps the picked image open until the test ends; the OS clears its temp folder.
          }
        });
      });

      final repository = FakeMerchantOperationsRepository(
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
      );
      final operations = MerchantOperationsController(repository);
      await operations.load('shop-1');
      final pickedSources = <ImageSource>[];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: InvoiceCaptureScreen(
            operations: operations,
            onConfirmDraft: (draft, _) {
              tester
                  .state<NavigatorState>(find.byType(Navigator))
                  .push(
                    MaterialPageRoute<void>(
                      builder: (_) => TransactionConfirmationScreen(
                        draft: draft,
                        operations: operations,
                      ),
                    ),
                  );
            },
            dataSource: _FixedInvoiceOcrDataSource(
              InvoiceExtraction(
                supplierName: 'Supply Co',
                invoiceNumber: 'INV-42',
                invoiceDate: DateTime(2026, 12, 1),
                confidence: 0.9,
                lines: const [
                  InvoiceExtractionLine(
                    productName: 'Rice',
                    quantity: 2,
                    purchasePricePaisa: 12000,
                  ),
                ],
              ),
            ),
            pickImage: (source) async {
              pickedSources.add(source);
              return XFile(imageFilePath);
            },
          ),
        ),
      );

      await tester.tap(find.text(en.takePhoto));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      // Real file IO: tap inside runAsync so the picked image loads outside fake async.
      await tester.runAsync(() async {
        await tester.tap(find.text(en.chooseFromGallery));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        pickedSources,
        containsAll([ImageSource.camera, ImageSource.gallery]),
      );
      await tester.tap(find.text(en.showDemoExtraction));
      await tester.pumpAndSettle();
      expect(find.text(en.invoiceReview), findsOneWidget);
      expect(find.text(en.demoExtractionNotice), findsOneWidget);
      expect(repository.transactionWrites, 0);

      await tester.enterText(find.byType(TextFormField).at(4), '140.00');
      // Paid is unknown on this invoice: it starts empty (never a guessed 0) and the merchant fills it.
      final paidField = find.widgetWithText(
        TextFormField,
        en.invoicePaidAmount,
      );
      expect(paidField, findsOneWidget);
      await tester.enterText(paidField, '0');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(en.confirmToStock),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text(en.confirmToStock));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.confirmToStock));
      await tester.pumpAndSettle();
      expect(find.text(en.confirmTransaction), findsOneWidget);
      expect(find.text(en.supplier), findsOneWidget);
      expect(repository.transactionWrites, 0);

      await tester.scrollUntilVisible(
        find.text(en.saveTransaction),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text(en.saveTransaction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.saveTransaction));
      await tester.pumpAndSettle();
      expect(repository.transactionWrites, 1);
      final purchase = repository.transactionDrafts.single;
      expect(purchase.kind, TransactionKind.purchase);
      expect(purchase.totalPaisa, 24000);
      expect(purchase.items.single.sellingPricePaisa, 14000);
      expect(purchase.supplierId, 'supplier');
    },
  );

  testWidgets('invoice image type is validated before review', (tester) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(),
    );
    await operations.load('shop-1');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InvoiceCaptureScreen(
          operations: operations,
          onConfirmDraft: (_, _) {},
          pickImage: (_) async => XFile('/tmp/invoice.gif'),
        ),
      ),
    );

    await tester.tap(find.text(en.chooseFromGallery));
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-OCR-002')), findsOneWidget);
    expect(find.text(en.showDemoExtraction), findsNothing);
  });

  testWidgets('insights and cash-flow figures are labelled as demonstrations', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(locale: Locale('en'), home: InsightsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.demoInsightsNotice), findsOneWidget);
    expect(find.text('Sample stock insight'), findsOneWidget);

    await tester.tap(find.text('Sample stock insight'));
    await tester.pumpAndSettle();
    expect(
      find.text('This is demonstration content. No shop data was analyzed.'),
      findsOneWidget,
    );

    // Fresh key: re-pumping MaterialApp otherwise keeps the old home route.
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        locale: const Locale('en'),
        home: const CashFlowForecastScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text(en.demoEstimateNotice), findsOneWidget);
    expect(find.text(en.estimateLabel), findsNWidgets(6));
    // Header plus the selected 3-day chip.
    expect(find.text(en.periodDays(3)), findsNWidgets(2));
  });

  testWidgets('insights show empty and error states from the data boundary', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: InsightsScreen(dataSource: _EmptyInsightDataSource()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.noInsights), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        locale: const Locale('en'),
        home: InsightsScreen(dataSource: _ErrorInsightDataSource()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-AI-001')), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        locale: const Locale('en'),
        home: CashFlowForecastScreen(dataSource: _ErrorCashFlowDataSource()),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-FIN-005')), findsOneWidget);
  });

  testWidgets('settings: switch to English, then log out', (tester) async {
    final shops = MockShopRepository();
    await shops.save(
      const Shop(
        ownerUserId: 'user-1',
        shopName: 'Rahim Store',
        ownerName: 'Rahim',
        mobile: '01712345678',
        address: 'Noakhali',
        businessType: 'grocery',
      ),
    );
    await tester.pumpWidget(
      HishabApp(
        authRepository: await seededAuth(),
        shopRepository: shops,
        merchantOperationsRepository: FakeMerchantOperationsRepository(),
      ),
    );
    await login(tester);
    expect(find.text('Rahim Store'), findsOneWidget);

    await tester.tap(find.text(bn.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(bn.sectionAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(bn.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text(en.settings), findsOneWidget);
    await tester.ensureVisible(find.byType(SwitchListTile));
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(en.settings), findsWidgets); // back on More
    await tester.ensureVisible(find.text(en.logout));
    await tester.tap(find.text(en.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(HxButton, en.logout).last);
    await tester.pumpAndSettle();
    expect(find.text(en.loginAsOwner), findsWidgets);
    expect(find.text(en.openNewAccount), findsOneWidget);
    // Back navigation must not reveal protected screens after logout.
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isFalse,
    );
  });

  testWidgets(
    'inactivity timeout ends the session and drops protected routes',
    (tester) async {
      final shops = MockShopRepository();
      await shops.save(
        const Shop(
          ownerUserId: 'user-1',
          shopName: 'Rahim Store',
          ownerName: 'Rahim',
          mobile: '01712345678',
          address: 'Noakhali',
          businessType: 'grocery',
        ),
      );
      await tester.pumpWidget(
        HishabApp(
          authRepository: await seededAuth(),
          shopRepository: shops,
          merchantOperationsRepository: FakeMerchantOperationsRepository(),
          sessionTimeout: const Duration(minutes: 5),
        ),
      );
      await login(tester);
      await tester.tap(find.text(bn.more));
      await tester.pumpAndSettle();
      await tester.tap(find.text(bn.sectionAccount));
      await tester.pumpAndSettle();
      await tester.tap(find.text(bn.settings));
      await tester.pumpAndSettle();

      // Activity restarts the timer, so 4 + 4 minutes does not expire.
      await tester.pump(const Duration(minutes: 4));
      await tester.tap(find.text('English'));
      await tester.pump(const Duration(minutes: 4));
      await tester.pumpAndSettle();
      expect(find.text(en.settings), findsOneWidget);

      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(find.text(en.sessionExpired), findsOneWidget);
      expect(find.text(en.settings), findsNothing);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isFalse,
      );

      await tester.enterText(find.byType(TextFormField).at(0), '01712345678');
      await tester.enterText(find.byType(TextFormField).at(1), 'Rahim@123');
      await tester.tap(find.text(en.loginAsOwner));
      await tester.pumpAndSettle();
      expect(find.text('Rahim Store'), findsOneWidget);
    },
  );

  testWidgets('protected route without session falls back to login', (
    tester,
  ) async {
    await tester.pumpWidget(const HishabApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.settings);
    await tester.pumpAndSettle();
    expect(find.text(bn.settings), findsNothing);
    expect(find.text(bn.loginAsOwner), findsWidgets);
  });

  testWidgets('forgot password → reset with mock code → back to login', (
    tester,
  ) async {
    await tester.pumpWidget(HishabApp(authRepository: await seededAuth()));
    await tester.tap(find.text(bn.forgotReset));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '01999999999');
    await tester.tap(find.text(bn.sendCode));
    await tester.pumpAndSettle();
    expect(find.text(bn.error('ERR-AUTH-014')), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '01712345678');
    await tester.tap(find.text(bn.sendCode));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '000000');
    await tester.enterText(fields.at(1), 'Newpass@1');
    await tester.enterText(fields.at(2), 'Newpass@1');
    await tester.tap(find.text(bn.resetPassword));
    await tester.pumpAndSettle();
    expect(find.text(bn.error('ERR-AUTH-015')), findsOneWidget);

    await tester.enterText(fields.at(0), MockAuthRepository.resetCode);
    await tester.tap(find.text(bn.resetPassword));
    await tester.pumpAndSettle();
    expect(find.text(bn.passwordResetDone), findsOneWidget);
    expect(find.text(bn.appTitle), findsOneWidget);
  });
}

class _FixedVoiceDataSource implements VoiceTransactionDataSource {
  const _FixedVoiceDataSource(this.response);

  final VoiceTransactionResponse response;

  @override
  bool get isDemo => true;

  @override
  Future<VoiceTransactionResponse> processSample({
    required bool isBangla,
  }) async => response;

  @override
  Future<VoiceTransactionResponse> parseText(String text) async => response;

  @override
  Future<VoiceTransactionResponse> transcribe(String audioPath) async =>
      response;
}

class _FixedInvoiceOcrDataSource implements InvoiceOcrDataSource {
  const _FixedInvoiceOcrDataSource(this.extraction);

  final InvoiceExtraction extraction;
  @override
  bool get isDemonstration => true;

  @override
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
    Uint8List? imageBytes,
    String? filename,
  }) async => extraction;

  @override
  Future<InvoiceExtraction> explain(
    InvoiceExtraction extraction, {
    String? text,
    String? audioPath,
  }) async => extraction;

  @override
  Future<void> confirm(String invoiceId, Map<String, dynamic> body) async {}
}

class _EmptyInsightDataSource implements InsightDataSource {
  @override
  bool get isDemonstration => true;

  @override
  Future<List<BusinessInsight>> loadDemonstrations({
    required bool isBangla,
  }) async => const [];
}

class _ErrorInsightDataSource implements InsightDataSource {
  @override
  bool get isDemonstration => true;

  @override
  Future<List<BusinessInsight>> loadDemonstrations({required bool isBangla}) =>
      Future.error(StateError('demo source failure'));
}

class _ErrorCashFlowDataSource implements CashFlowForecastDataSource {
  @override
  bool get isDemonstration => true;

  @override
  Future<CashFlowEstimate> loadDemonstration(int days) =>
      Future.error(StateError('demo source failure'));
}
