// Runs only against a live backend: HISHAB_API_URL=http://127.0.0.1:8000 flutter test test/integration
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/features/ai_insights/data/datasources/api_insight_data_source.dart';
import 'package:hishab_ai/features/authentication/data/repositories/api_auth_repository.dart';
import 'package:hishab_ai/features/authentication/domain/repositories/auth_repository.dart';
import 'package:hishab_ai/features/inventory/data/datasources/stock_data_source.dart';
import 'package:hishab_ai/features/invoices/data/datasources/api_invoice_ocr_data_source.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/api_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/features/synchronization/data/services/sync_service.dart';
import 'package:hishab_ai/shared/services/client_id.dart';
import 'package:hishab_ai/shared/services/sync_outbox.dart';

class _MemoryOutbox implements SyncOutbox {
  final ops = <OutboxOperation>[];
  final status = <String, OutboxOutcome>{};

  @override
  Future<List<OutboxOperation>> pendingOperations(
    String shopId, {
    int limit = 100,
  }) async => ops
      .where((op) => (status[op.opId]?.status ?? 'PENDING') == 'PENDING')
      .take(limit)
      .toList();

  @override
  Future<void> recordOutcomes(
    String shopId,
    List<OutboxOutcome> outcomes,
  ) async {
    for (final o in outcomes) {
      status[o.opId] = o;
    }
  }

  Map<String, dynamic>? snapshot;

  @override
  Future<bool> applySnapshot(
    String shopId,
    Map<String, dynamic> snapshot,
  ) async {
    this.snapshot = snapshot;
    return true;
  }

  void add(String type, Map<String, Object?> payload) => ops.add(
    OutboxOperation(
      opId: newClientId(),
      type: type,
      payload: payload,
      createdAt: DateTime.now(),
    ),
  );
}

void main() {
  final url = Platform.environment['HISHAB_API_URL'] ?? '';

  test(
    'Flutter adapters work against the real backend',
    () async {
      final client = ApiClient(url);
      final auth = ApiAuthRepository(client);
      final mobile = '017${DateTime.now().millisecondsSinceEpoch % 100000000}'
          .padRight(11, '0');
      final user = await auth.register(
        fullName: 'Rahim',
        mobile: mobile,
        password: 'Rahim@123',
      );
      expect(user.mobile, mobile);
      await expectLater(
        auth.login(mobile, 'Wrong@123'),
        throwsA(
          isA<AuthFailure>().having((f) => f.errorId, 'id', 'ERR-AUTH-012'),
        ),
      );
      await auth.login(mobile, 'Rahim@123');

      final shops = ApiShopRepository(client);
      expect(await shops.findByOwner(user.id), isNull);
      final shop = await shops.save(
        Shop(
          ownerUserId: user.id,
          shopName: 'Rahim Store',
          ownerName: 'Rahim',
          mobile: mobile,
          address: 'Noakhali',
          businessType: 'grocery',
          openingCashPaisa: 50000,
        ),
      );
      expect((await shops.findByOwner(user.id))!.id, shop.id);

      final outbox = _MemoryOutbox();
      final customerId = newClientId(),
          productId = newClientId(),
          saleId = newClientId();
      outbox
        ..add('customer.upsert', {
          'id': customerId,
          'name': 'Karim',
          'opening_due_paisa': 0,
        })
        ..add('product.upsert', {
          'id': productId,
          'name': 'Sugar',
          'category': 'grocery',
          'unit': 'kg',
          'purchase_price_paisa': 9000,
          'selling_price_paisa': 10000,
          'minimum_stock': 5,
          'opening_stock': 6,
        })
        ..add('transaction.create', {
          'id': saleId,
          'kind': 'sale',
          'customer_id': customerId,
          'paid_paisa': 5000,
          'payment_method': 'CASH',
          'occurred_at': DateTime.now().toUtc().toIso8601String(),
          'items': [
            {'product_id': productId, 'quantity': 2, 'unit_price_paisa': 10000},
          ],
        });
      final sync = SyncService(client, outbox);
      expect(await sync.syncNow(shop.id), isNull);
      expect(outbox.status.values.map((o) => o.status).toSet(), {'SYNCED'});
      // Replaying already-synced operations is harmless.
      outbox.status.clear();
      expect(await sync.syncNow(shop.id), isNull);
      final customer = await client.get('/customers/$customerId') as Map;
      expect(customer['due_paisa'], 15000);

      final insights = await ApiInsightDataSource(client)
          .loadDemonstrations(isBangla: false);
      expect(
        insights.map((i) => i.id),
        containsAll(['low_stock', 'customer_dues']),
      );

      final image = File('../../backend/app/tests/fixtures/invoice_bn_en.png');
      final extraction = await ApiInvoiceOcrDataSource(client)
          .loadDemonstration(imagePath: image.path);
      expect(extraction.invoiceNumber, 'INV-42');
      expect(extraction.lines.map((l) => l.productName), ['Sugar', 'চিনি']);

      // Stock states, ledger and counts. The sale above already took 2 units.
      final stock = ApiStockDataSource(client);
      final atStart = (await stock.levels(productId)).of(StockState.sellable);
      Future<void> damageOne(String id) => stock.move(
        id: id,
        productId: productId,
        from: StockState.sellable,
        to: StockState.damaged,
        quantity: 1,
        reason: 'broken',
        note: '',
      );
      final moveId = newClientId();
      await damageOne(moveId);
      await damageOne(moveId); // a retry moves nothing more
      final held = (await stock.list(
        const StockQuery(heldOnly: true),
        limit: 10,
        offset: 0,
      )).single;
      expect(held.of(StockState.damaged), 1);
      expect(held.of(StockState.sellable), atStart - 1);
      expect((await stock.summary()).heldValuePaisa, greaterThan(0));
      final rows = await stock.ledger(
        StockLedgerQuery(
          productId: productId,
          kind: 'damaged',
          search: 'sug',
          from: DateTime.now(),
          through: DateTime.now(),
        ),
        limit: 10,
        offset: 0,
      );
      expect(rows.map((r) => r.change).toSet(), {-1.0, 1.0});
      expect(rows.first.performedBy, 'Rahim');

      // The sale shows the stock it took, and an adjustment made offline reaches the ledger at the next sync.
      final sold = (await stock.ledger(
        StockLedgerQuery(transactionId: saleId),
        limit: 10,
        offset: 0,
      )).single;
      expect((sold.before, sold.after, sold.transactionId), (6, 4, saleId));
      final adjustmentId = newClientId();
      outbox.add('stock.adjust', {
        'id': adjustmentId,
        'product_id': productId,
        'quantity_change': 4,
        'reason': 'count',
        'note': '',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(await sync.syncNow(shop.id), isNull);
      final adjusted = (await stock.ledger(
        const StockLedgerQuery(kind: 'adjustment'),
        limit: 10,
        offset: 0,
      )).single;
      expect((adjusted.id, adjusted.after), (adjustmentId, atStart + 3));
      for (final sort in StockSort.values) {
        final listed = await stock.list(
          StockQuery(
            search: 'Sugar',
            category: (await stock.categories()).single,
            sort: sort,
          ),
          limit: 10,
          offset: 0,
        );
        expect(listed.single.of(StockState.sellable), atStart + 3);
      }
      final report = await stock.movementReport(
        // A day each way: the server counts days in its own time zone.
        DateTime.now().subtract(const Duration(days: 1)),
        DateTime.now().add(const Duration(days: 1)),
      );
      expect(report.firstWhere((r) => r.kind == 'sale').lost, 2);

      var count = await stock.startCount(newClientId());
      count = await stock.saveCounted(count.id, {productId: atStart - 3});
      expect(count.lines.single.variance, -6);
      count = await stock.submitCount(count.id);
      count = await stock.approveCount(count.id);
      expect(count.status, StockCountStatus.approved);
      expect(
        (await stock.levels(productId)).of(StockState.sellable),
        atStart - 3,
      );
      expect((await stock.counts()).single.id, count.id);

      await auth.logout();
      await expectLater(client.get('/customers'), throwsA(isA<ApiException>()));
    },
    skip: url.isEmpty
        ? 'set HISHAB_API_URL to run against a live backend'
        : false,
  );
}
