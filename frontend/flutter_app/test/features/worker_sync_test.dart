import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/core/routing/home_shell.dart';
import 'package:hishab_ai/features/dashboard/presentation/screens/worker_home_screen.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/api_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop_member.dart';
import 'package:hishab_ai/features/synchronization/data/services/sync_service.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:hishab_ai/shared/services/sync_outbox.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

const en = AppStrings.en;

/// Records requests; answers uploads as accepted and serves a fixed snapshot.
class _FakeServer extends ApiClient {
  _FakeServer({this.offline = false, this.shop, this.refuse = false})
    : super('http://test');

  final bool offline;

  /// Answers every operation as refused for good (not retryable), like a validation error.
  final bool refuse;
  final Map<String, dynamic>? shop;
  final calls = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    calls.add('GET $path');
    if (offline) throw const ApiException('ERR-SYNC-002', 0);
    if (path == '/shop') return shop;
    return {'since': '2026-09-01T00:00:00+00:00', 'customers': []};
  }

  @override
  Future<dynamic> post(String path, [Object? body, Duration? timeout]) async {
    calls.add('POST $path');
    if (offline) throw const ApiException('ERR-SYNC-002', 0);
    final ops = (body! as Map)['operations'] as List;
    return [
      for (final op in ops)
        refuse
            ? {
                'op_id': (op as Map)['op_id'],
                'status': 'FAILED',
                'error_id': 'ERR-TXN-003',
                'retryable': false,
              }
            : {'op_id': (op as Map)['op_id'], 'status': 'SYNCED'},
    ];
  }
}

class _Outbox implements SyncOutbox {
  _Outbox(this.pending);

  List<OutboxOperation> pending;
  Map<String, dynamic>? applied;
  bool refuseSnapshot = false;

  @override
  Future<List<OutboxOperation>> pendingOperations(
    String shopId, {
    int limit = 100,
  }) async => pending;

  @override
  Future<void> recordOutcomes(String shopId, List<OutboxOutcome> o) async =>
      pending = [];

  @override
  Future<List<String>> productsMissingPhoto(String shopId) async => const [];

  @override
  Future<void> savePhoto(
    String shopId,
    String productId,
    String imageId,
    Uint8List image,
  ) async {}

  @override
  Future<bool> applySnapshot(String shopId, Map<String, dynamic> s) async {
    if (refuseSnapshot) return false;
    applied = s;
    return true;
  }
}

/// Queues an upload for every saved product, like the SQLite store.
class _QueueingRepository extends FakeMerchantOperationsRepository {
  final queue = <PendingSyncItem>[];
  final saved = <Product>[];

  @override
  Future<List<Product>> products(String shopId) async => [...saved];

  @override
  Future<List<PendingSyncItem>> pendingSyncItems(String shopId) async => [
    ...queue,
  ];

  @override
  Future<Product> saveProduct(
    String shopId,
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  }) async {
    saved.add(product);
    queue.add(
      PendingSyncItem(
        id: 'op-${product.id}',
        entityType: 'product.upsert',
        createdAt: DateTime(2026, 12, 14),
        status: 'PENDING',
      ),
    );
    return product;
  }
}

Product _product(String id) => Product(
  id: id,
  name: 'Product $id',
  category: 'grocery',
  unit: 'kg',
  purchasePricePaisa: 100,
  sellingPricePaisa: 200,
  minimumStock: 0,
  stock: 0,
  createdAt: DateTime(2026, 12, 14),
);

OutboxOperation _op() => OutboxOperation(
  opId: 'op1',
  type: 'transaction.create',
  payload: const {},
  createdAt: DateTime(2026, 12, 3),
);

void main() {
  test('sync uploads first, then downloads the shop records', () async {
    final server = _FakeServer();
    final outbox = _Outbox([_op()]);
    expect(await SyncService(server, outbox).syncNow('shop-1'), isNull);
    expect(server.calls, ['POST /sync/operations', 'GET /sync/snapshot']);
    expect(outbox.applied?['since'], '2026-09-01T00:00:00+00:00');
  });

  test(
    'offline: nothing is downloaded or replaced, and the error says so',
    () async {
      final outbox = _Outbox([_op()]);
      expect(
        await SyncService(_FakeServer(offline: true), outbox).syncNow('shop-1'),
        'ERR-SYNC-002',
      );
      expect(outbox.applied, isNull);
      expect(outbox.pending, hasLength(1)); // still queued, not shown as saved
    },
  );

  test('a refused entry is reported but new shop data still comes down', () async {
    final server = _FakeServer(refuse: true);
    final outbox = _Outbox([_op()]);
    expect(await SyncService(server, outbox).syncNow('shop-1'), 'ERR-SYNC-006');
    expect(server.calls, ['POST /sync/operations', 'GET /sync/snapshot']);
    expect(outbox.applied, isNotNull);
  });

  test('a snapshot is refused while local entries are unsent', () async {
    final outbox = _Outbox([])..refuseSnapshot = true;
    expect(
      await SyncService(_FakeServer(), outbox).syncNow('shop-1'),
      'ERR-SYNC-003',
    );
  });

  testWidgets('a saved product uploads at once; offline does not loop', (
    tester,
  ) async {
    final repository = _QueueingRepository();
    final operations = MerchantOperationsController(repository);
    var syncs = 0;
    var offline = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: HomeShell(
          shopId: 'shop-1',
          shopName: 'Rahim Store',
          openingCashPaisa: 0,
          operations: operations,
          onReauthenticate: (_) async => null,
          syncNow: (_) async {
            syncs++;
            if (offline) return 'ERR-SYNC-002';
            repository.queue.clear();
            // Another device's product arrives with the first download.
            if (syncs == 1) repository.saved.add(_product('remote'));
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(syncs, 1);
    expect(operations.products.single.id, 'remote'); // shown without re-login

    await operations.saveProduct(_product('p1'));
    await tester.pumpAndSettle();
    expect(syncs, 2);
    expect(operations.syncQueue, isEmpty);

    offline = true;
    await operations.saveProduct(_product('p2'));
    await tester.pumpAndSettle();
    expect(syncs, 3); // tried once, kept in the queue
    expect(operations.syncQueue, hasLength(1));

    offline = false;
    await operations.saveProduct(_product('p3'));
    await tester.pumpAndSettle();
    expect(syncs, 4); // takes the waiting entry along
    expect(operations.syncQueue, isEmpty);
  });

  test('a shop answer without permissions grants none (fail closed)', () async {
    final shop = await ApiShopRepository(
      _FakeServer(
        shop: {
          'id': 's1',
          'owner_user_id': 'o1',
          'shop_name': 'Rahim Store',
          'owner_name': 'Rahim',
          'mobile': '01712345678',
          'address': 'Maijdee',
          'opening_time': '08:00',
          'closing_time': '22:00',
          'currency': 'BDT',
          'opening_cash_paisa': 0,
        },
      ),
    ).findByOwner('w1');
    expect(shop!.permissions, isEmpty);
  });

  testWidgets('worker home: figures with reports, offline banner, no samples', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final operations =
        MerchantOperationsController(
            FakeMerchantOperationsRepository(
              customers: const [
                Customer(id: 'c1', name: 'Karim', duePaisa: 1500),
              ],
              transactions: [
                TransactionRecord(
                  id: 't1',
                  kind: TransactionKind.purchase,
                  totalPaisa: 4000,
                  paidPaisa: 4000,
                  duePaisa: 0,
                  occurredAt: DateTime.now(),
                  syncStatus: 'SYNCED',
                  items: const [],
                  paymentMethod: 'CASH',
                ),
              ],
            ),
          )
          ..permissions = {
            ShopPermission.sales,
            ShopPermission.purchases,
            ShopPermission.payments,
            ShopPermission.inventory,
            ShopPermission.reports,
          };
    await operations.load('shop-1');
    var retriedSync = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: WorkerHomeScreen(
          shopName: 'Rahim Store',
          workerName: 'Selim',
          operations: operations,
          onTransactions: () {},
          onRefresh: () async {},
          onRetrySync: () => retriedSync = true,
          syncError: 'ERR-SYNC-002',
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [
      en.addSale,
      en.addPurchase,
      en.addExpense,
      en.receivePayment,
      en.addProduct,
      en.todaySales,
      en.todayPurchases,
      en.todayExpenses,
      en.customerDues,
      en.lowStock,
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text(en.addCustomer), findsNothing);
    // Today's purchase card and the recent-entry row, both from records.
    expect(find.text('৳ 40'), findsNWidgets(2));
    expect(find.text('৳ 15'), findsOneWidget); // customer dues
    await tester.tap(find.text(en.offlineBanner(0)));
    expect(retriedSync, isTrue);
  });
}
