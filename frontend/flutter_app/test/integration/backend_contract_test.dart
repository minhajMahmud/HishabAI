// Runs only against a live backend: HISHAB_API_URL=http://127.0.0.1:8000 flutter test test/integration
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/features/ai_insights/data/datasources/api_insight_data_source.dart';
import 'package:hishab_ai/features/authentication/data/repositories/api_auth_repository.dart';
import 'package:hishab_ai/features/authentication/domain/repositories/auth_repository.dart';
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
  Future<List<String>> productsMissingPhoto(String shopId) async => const [];

  @override
  Future<void> savePhoto(
    String shopId,
    String productId,
    String imageId,
    Uint8List image,
  ) async {}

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

      final insights = await ApiInsightDataSource(
        client,
      ).loadDemonstrations(isBangla: false);
      expect(
        insights.map((i) => i.id),
        containsAll(['low_stock', 'customer_dues']),
      );

      final image = File('../../backend/app/tests/fixtures/invoice_bn_en.png');
      final extraction = await ApiInvoiceOcrDataSource(
        client,
      ).loadDemonstration(imagePath: image.path);
      expect(extraction.invoiceNumber, 'INV-42');
      expect(extraction.lines.map((l) => l.productName), ['Sugar', 'চিনি']);

      await auth.logout();
      await expectLater(client.get('/customers'), throwsA(isA<ApiException>()));
    },
    skip: url.isEmpty
        ? 'set HISHAB_API_URL to run against a live backend'
        : false,
  );
}
