import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/core/widgets/hishab_ui.dart';
import 'package:hishab_ai/features/inventory/data/datasources/stock_data_source.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/inventory_dashboard_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/low_stock_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_adjustment_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_count_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_history_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_list_screen.dart';
import 'package:hishab_ai/features/inventory/presentation/screens/stock_move_screen.dart';
import 'package:hishab_ai/features/reports/presentation/screens/reports_screen.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop_member.dart';
import 'package:hishab_ai/features/synchronization/data/services/sync_service.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/manual_transaction_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/screens/transaction_details_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:hishab_ai/shared/services/sync_outbox.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

StockCount _count(StockCountStatus status, {double? rice}) => StockCount(
  id: 'c1',
  status: status,
  createdBy: 'Selim',
  createdAt: DateTime(2026, 12, 14),
  products: 2,
  counted: rice == null ? 0 : 1,
  differences: rice == null || rice == 10 ? 0 : 1,
  lines: [
    StockCountLine(
      productId: 'rice',
      productName: 'Rice',
      unit: 'kg',
      systemQuantity: 10,
      countedQuantity: rice,
      variance: rice == null ? null : rice - 10,
    ),
    const StockCountLine(
      productId: 'dal',
      productName: 'Dal',
      unit: 'kg',
      systemQuantity: 5,
    ),
  ],
);

class _FakeStock implements StockDataSource {
  final calls = <String>[];
  final saved = <Map<String, double>>[];
  final moves =
      <({String id, StockState from, StockState? to, double quantity})>[];
  bool failNextMove = false;
  final ledgers = <StockLedgerQuery>[];
  StockCount current = _count(StockCountStatus.counting);

  @override
  Future<StockSummary> summary() async => const StockSummary(
    products: 9,
    low: 1,
    outOfStock: 2,
    damaged: 1,
    quarantined: 0,
    sellableValuePaisa: 100000,
    heldValuePaisa: 5000,
  );

  @override
  Future<StockLevels> levels(String productId) async => const StockLevels(
    productId: 'rice',
    name: 'Rice',
    unit: 'kg',
    quantities: {StockState.sellable: 7, StockState.damaged: 3},
  );

  final lists = <StockQuery>[];
  int listed = 1;

  @override
  Future<List<StockLevels>> list(
    StockQuery query, {
    required int limit,
    required int offset,
  }) async {
    lists.add(query);
    calls.add('list:$offset');
    return [
      for (var i = offset; i < listed && i < offset + limit; i++)
        StockLevels(
          productId: i == 0 ? 'rice' : 'p$i',
          name: i == 0 ? 'Rice' : 'Item $i',
          unit: 'kg',
          category: 'grocery',
          purchasePricePaisa: 5000,
          minimumStock: 8,
          status: 'low',
          quantities: const {StockState.sellable: 7, StockState.damaged: 3},
        ),
    ];
  }

  @override
  Future<List<String>> categories() async => const ['grocery'];

  @override
  Future<List<StockMovementTotal>> movementReport(
    DateTime from,
    DateTime through,
  ) async => const [
    StockMovementTotal(
      productName: 'Rice',
      unit: 'kg',
      kind: 'sale',
      state: StockState.sellable,
      gained: 0,
      lost: 12.5,
    ),
  ];

  @override
  Future<void> move({
    required String id,
    required String productId,
    required StockState from,
    required StockState? to,
    required double quantity,
    required String reason,
    required String note,
  }) async {
    moves.add((id: id, from: from, to: to, quantity: quantity));
    if (failNextMove) {
      failNextMove = false;
      throw const ApiException('ERR-SYNC-002', 0);
    }
  }

  @override
  Future<List<StockLedgerRow>> ledger(
    StockLedgerQuery query, {
    required int limit,
    required int offset,
  }) async {
    final kind = query.kind;
    ledgers.add(query);
    if (query.transactionId != null) limit = 1;
    calls.add('ledger:$kind:$offset');
    final total = kind == null ? 60 : 1;
    return [
      for (var i = offset; i < total && i < offset + limit; i++)
        StockLedgerRow(
          id: '$i',
          productName: 'Item $i',
          unit: 'kg',
          kind: kind ?? 'sale',
          state: StockState.sellable,
          change: -2,
          reason: kind ?? 'sale',
          note: '',
          performedBy: 'Selim',
          occurredAt: DateTime(2026, 12, 14),
          before: 10,
          after: 8,
        ),
    ];
  }

  @override
  Future<List<StockCount>> counts() async => [current];
  @override
  Future<StockCount> count(String id) async => current;
  @override
  Future<StockCount> startCount(String id) async => current;

  @override
  Future<StockCount> saveCounted(
    String id,
    Map<String, double> quantities,
  ) async {
    calls.add('save');
    saved.add(quantities);
    return current = _count(
      StockCountStatus.counting,
      rice: quantities['rice'],
    );
  }

  @override
  Future<StockCount> submitCount(String id) async =>
      current = _count(StockCountStatus.submitted, rice: 8);

  @override
  Future<StockCount> approveCount(String id) async {
    calls.add('approve');
    return current = _count(StockCountStatus.approved, rice: 8);
  }

  @override
  Future<StockCount> rejectCount(String id, String reason) async {
    calls.add('reject:$reason');
    return current = _count(StockCountStatus.rejected, rice: 8);
  }
}

StockAccess _access(_FakeStock source, {bool owner = true}) => StockAccess(
  source: source,
  isOwner: owner,
  sync: () async {
    source.calls.add('sync');
    return null;
  },
);

const _rice = Product(
  id: 'rice',
  name: 'Rice',
  category: 'grocery',
  unit: 'kg',
  purchasePricePaisa: 5000,
  sellingPricePaisa: 6000,
  minimumStock: 8,
  stock: 7,
);

/// One low product, one healthy one, and the purchase that brought the low one in.
FakeMerchantOperationsRepository _records() => FakeMerchantOperationsRepository(
  products: const [
    _rice,
    Product(
      id: 'dal',
      name: 'Dal',
      category: 'grocery',
      unit: 'kg',
      purchasePricePaisa: 5000,
      sellingPricePaisa: 6000,
      minimumStock: 1,
      stock: 20,
    ),
  ],
  suppliers: const [Supplier(id: 's1', name: 'Karim Traders')],
  transactions: [
    TransactionRecord(
      id: 't1',
      kind: TransactionKind.purchase,
      totalPaisa: 5000,
      paidPaisa: 5000,
      duePaisa: 0,
      occurredAt: DateTime(2026, 12, 1),
      syncStatus: 'SYNCED',
      partyId: 's1',
      partyName: 'Karim Traders',
      items: const [
        TransactionItemDraft(
          productId: 'rice',
          quantity: 1,
          unitPricePaisa: 5000,
        ),
      ],
    ),
  ],
);

Future<MerchantOperationsController> _operations() async {
  final operations = MerchantOperationsController(_records());
  await operations.load('shop-1');
  return operations;
}

class _RecordingRepository extends FakeMerchantOperationsRepository {
  _RecordingRepository() : super(products: const [_rice]);

  final adjustments = <(String, double, String)>[];

  @override
  Future<void> adjustStock(
    String shopId,
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  }) async => adjustments.add((productId, actualStock, reason));
}

class _FailingStock extends _FakeStock {
  bool fail = true;

  @override
  Future<List<StockLevels>> list(
    StockQuery query, {
    required int limit,
    required int offset,
  }) => fail
      ? Future.error(const ApiException('ERR-SYNC-002', 0))
      : super.list(query, limit: limit, offset: offset);
}

class _EmptyOutbox implements SyncOutbox {
  int applied = 0;

  @override
  Future<bool> applySnapshot(
    String shopId,
    Map<String, dynamic> snapshot,
  ) async {
    applied++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #pendingOperations
      ? Future.value(<OutboxOperation>[])
      : super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: screen,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a retried move keeps its ID and cannot exceed the stock', (
    tester,
  ) async {
    final source = _FakeStock()..failNextMove = true;
    await _pump(
      tester,
      StockMoveScreen(productId: 'rice', stock: _access(source)),
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '4'); // only 3 damaged
    await tester.enterText(fields.at(1), 'repaired');
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    expect(find.text(en.error('ERR-INV-020')), findsOneWidget);
    expect(source.moves, isEmpty);

    await tester.enterText(fields.at(0), '2');
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    expect(source.moves, hasLength(2));
    expect(source.moves[0], source.moves[1]);
    expect(source.moves[0].from, StockState.damaged);
    expect(source.moves[0].to, StockState.sellable);
  });

  testWidgets('history shows balances, filters and loads the next page', (
    tester,
  ) async {
    final source = _FakeStock();
    await _pump(tester, StockHistoryScreen(stock: _access(source)));
    expect(find.text('10 → 8'), findsNWidgets(50));
    expect(find.textContaining('Damaged: 3 kg'), findsOneWidget);
    await tester.ensureVisible(find.text(en.showMore));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.showMore));
    await tester.pumpAndSettle();
    expect(find.text('10 → 8'), findsNWidgets(60));
    expect(find.text(en.showMore), findsNothing);
    await tester.ensureVisible(find.text(en.movementKind('purchase')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.movementKind('purchase')));
    await tester.pumpAndSettle();
    expect(source.calls.last, 'ledger:purchase:0');
    expect(find.text('10 → 8'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'rice');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(source.ledgers.last.search, 'rice');
    expect(source.ledgers.last.kind, 'purchase');
  });

  testWidgets('a count syncs first, sends only new entries, then is approved', (
    tester,
  ) async {
    final source = _FakeStock();
    await _pump(
      tester,
      StockCountScreen(countId: 'c1', stock: _access(source)),
    );
    await tester.enterText(find.byType(TextFormField).first, '8');
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    expect(source.calls, ['sync', 'save']);
    expect(source.saved, [
      {'rice': 8.0},
    ]);
    expect(find.text('Difference: -2'), findsOneWidget);

    await tester.tap(find.text(en.submitCount));
    await tester.pumpAndSettle();
    expect(source.saved, hasLength(1)); // nothing new, nothing re-sent
    await tester.tap(find.text(en.submitCount).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.approveCount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.approveCount).last);
    await tester.pumpAndSettle();
    expect(source.calls, containsAllInOrder(['approve', 'sync']));
    expect(find.text(en.countStatus('approved')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('a worker cannot approve; rejecting needs a reason', (
    tester,
  ) async {
    final source = _FakeStock()
      ..current = _count(StockCountStatus.submitted, rice: 8);
    await _pump(
      tester,
      StockCountScreen(countId: 'c1', stock: _access(source, owner: false)),
    );
    expect(find.text(en.approveCount), findsNothing);
    expect(find.text(en.rejectCount), findsNothing);
    expect(find.text(en.waitingForApproval), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      StockCountScreen(countId: 'c1', stock: _access(source)),
    );
    await tester.tap(find.text(en.rejectCount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.rejectCount).last);
    await tester.pumpAndSettle();
    expect(find.text(en.reasonRequired), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'count again');
    await tester.tap(find.text(en.rejectCount).last);
    await tester.pumpAndSettle();
    expect(source.calls, contains('reject:count again'));
  });

  testWidgets('stock counts and history are hidden without a server', (
    tester,
  ) async {
    final operations = MerchantOperationsController(
      FakeMerchantOperationsRepository(),
    );
    await operations.load('shop-1');
    await _pump(tester, InventoryDashboardScreen(operations: operations));
    expect(find.text(en.stockCount), findsNothing);
    await _pump(
      tester,
      InventoryDashboardScreen(
        operations: operations,
        stock: _access(_FakeStock()),
      ),
    );
    expect(find.text(en.stockCount), findsOneWidget);
    expect(find.text(en.stockHistory), findsOneWidget);
  });

  testWidgets('the stock list filters, pages and copies every match', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final operations = await _operations();
    final source = _FakeStock()..listed = 30;
    await _pump(
      tester,
      StockListScreen(operations: operations, stock: _access(source)),
    );
    expect(source.calls, ['sync', 'list:0']);
    expect(find.text('Item 24'), findsOneWidget);
    expect(find.text('Item 25'), findsNothing);
    await tester.ensureVisible(find.text(en.next));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.next));
    await tester.pumpAndSettle();
    expect(source.calls.last, 'list:25');
    expect(find.text('Item 25'), findsOneWidget);

    await tester.tap(find.byTooltip(en.copyTable));
    await tester.pumpAndSettle();
    expect(copied!.split('\r\n'), hasLength(31));

    // A new filter starts at the first page again.
    await tester.ensureVisible(find.text(en.stockStatusLabel('low')).first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(HxChipBar),
        matching: find.text(en.stockStatusLabel('low')),
      ),
    );
    await tester.pumpAndSettle();
    expect(source.calls.last, 'list:0');
    expect(source.lists.last.status, 'low');
  });

  testWidgets('the stock list is a table on wide screens', (tester) async {
    final operations = await _operations();
    final source = _FakeStock();
    await _pump(
      tester,
      StockListScreen(operations: operations, stock: _access(source)),
      width: 1200,
    );
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('7 kg'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip(en.actions));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(en.actions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.stockHistory));
    await tester.pumpAndSettle();
    expect(source.ledgers.last.productId, 'rice');
  });

  testWidgets('a failed stock list can be retried', (tester) async {
    final operations = await _operations();
    final source = _FailingStock();
    await _pump(
      tester,
      StockListScreen(operations: operations, stock: _access(source)),
    );
    expect(find.text(en.error('ERR-SYNC-002')), findsOneWidget);
    source.fail = false;
    await tester.tap(find.text(en.retry));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);
  });

  test('exported names cannot run as spreadsheet formulas', () {
    final csv = stockCsv(en, const [
      StockLevels(
        productId: 'x',
        name: '=HYPERLINK("a")',
        unit: 'kg',
        quantities: {StockState.sellable: 1.5},
      ),
    ]);
    expect(csv, contains('"\'=HYPERLINK(""a"")",'));
    expect(csv, contains(',1.5,0,0,'));
  });

  testWidgets('adjusting shows the result first and refuses bad amounts', (
    tester,
  ) async {
    final repository = _RecordingRepository();
    final operations = MerchantOperationsController(repository);
    await operations.load('shop-1');
    final source = _FakeStock();
    await _pump(
      tester,
      StockAdjustmentScreen(
        product: _rice,
        operations: operations,
        stock: _access(source),
      ),
    );
    Future<void> save() async {
      await tester.tap(find.text(en.save).first);
      await tester.pumpAndSettle();
    }

    final quantity = find.byType(TextFormField).first;
    await tester.tap(find.text(en.removeStock));
    await tester.enterText(quantity, '9'); // only 7 in stock
    await save();
    expect(find.text(en.error('ERR-INV-015')), findsOneWidget);
    expect(find.text(en.error('ERR-INV-014')), findsOneWidget);

    await tester.enterText(quantity, '2.5');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.lost).last);
    await tester.pumpAndSettle();
    expect(find.text('7 → 4.5 kg (-2.5)'), findsOneWidget);
    await save();
    expect(repository.adjustments, isEmpty); // not before confirming
    expect(find.text('Rice: 7 → 4.5 kg (-2.5)'), findsOneWidget);
    await tester.tap(find.text(en.save).last);
    await tester.pumpAndSettle();
    expect(repository.adjustments, [('rice', 4.5, 'lost')]);
    expect(source.calls, contains('sync'));
  });

  testWidgets('low stock offers a ready-filled purchase', (tester) async {
    final operations = await _operations();
    await _pump(tester, LowStockScreen(operations: operations));
    expect(find.text('Dal'), findsNothing); // above its minimum
    expect(find.text(en.reorderSuggestion('9 kg')), findsOneWidget);
    expect(find.text(en.lastSupplier('Karim Traders')), findsOneWidget);
    await tester.tap(find.text(en.reorder));
    await tester.pumpAndSettle();
    final form = tester.widget<ManualTransactionScreen>(
      find.byType(ManualTransactionScreen),
    );
    expect(form.initialKind, TransactionKind.purchase);
    expect((form.initialProductId, form.initialQuantity), ('rice', 9));
    expect(form.initialSupplierId, 's1');

    await tester.pumpWidget(const SizedBox());
    operations.permissions = const {ShopPermission.inventory};
    await _pump(tester, LowStockScreen(operations: operations));
    expect(find.text(en.reorder), findsNothing);
  });

  testWidgets('a sale shows the stock before and after', (tester) async {
    final operations = await _operations();
    final source = _FakeStock();
    TransactionDetailsScreen screen(StockAccess? stock) =>
        TransactionDetailsScreen(
          transaction: operations.transactions.single,
          operations: operations,
          stock: stock,
        );
    await _pump(tester, screen(_access(source)));
    expect(source.ledgers.single.transactionId, 't1');
    expect(find.text('10 → 8'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, screen(null));
    expect(find.text(en.stockChange), findsNothing);
  });

  testWidgets('figures reload when the records on the device change', (
    tester,
  ) async {
    final operations = await _operations();
    final source = _FakeStock();
    await _pump(
      tester,
      InventoryDashboardScreen(operations: operations, stock: _access(source)),
    );
    final before = source.ledgers.length;
    await operations.refresh();
    await tester.pumpAndSettle();
    expect(source.ledgers.length, before + 1);
  });

  testWidgets('reports list stock in and out per product', (tester) async {
    final operations = await _operations();
    await _pump(
      tester,
      ReportsScreen(operations: operations, stock: _access(_FakeStock())),
    );
    await tester.ensureVisible(find.text(en.stockMovementReport));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.stockMovementReport));
    await tester.pumpAndSettle();
    expect(find.text('${en.quantityOut}: 12.5 kg'), findsOneWidget);
  });

  test('a second sync waits for the running one', () async {
    final answer = Completer<http.Response>();
    final outbox = _EmptyOutbox();
    final sync = SyncService(
      ApiClient('http://server', httpClient: MockClient((_) => answer.future)),
      outbox,
    );
    final both = Future.wait([sync.syncNow('s'), sync.syncNow('s')]);
    answer.complete(http.Response('{}', 200));
    await both;
    expect(outbox.applied, 1);
  });

  test('a write-off is sent as a null destination', () async {
    late Map<String, dynamic> body;
    final source = ApiStockDataSource(
      ApiClient(
        'http://server',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/v1/products/stock-moves');
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{}', 201);
        }),
      ),
    );
    await source.move(
      id: 'm1',
      productId: 'rice',
      from: StockState.damaged,
      to: null,
      quantity: 1.5,
      reason: 'thrown away',
      note: '',
    );
    expect(body['to_state'], isNull);
    expect(body.containsKey('to_state'), isTrue);
    expect((body['from_state'], body['quantity']), ('damaged', 1.5));
  });
}
