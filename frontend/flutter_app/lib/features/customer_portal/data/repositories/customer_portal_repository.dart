import '../../../../core/network/api_client.dart';
import '../models/portal_models.dart';

/// Customer portal data. Server-only: customer records live in each shop's books, not on this device.
abstract interface class CustomerPortalRepository {
  Future<List<LinkedShop>> shops();
  Future<PortalSummary> summary(String shopId);
  Future<List<PortalTransaction>> transactions(
    String shopId, {
    DateTime? start,
    DateTime? end,
  });
  Future<List<PortalLedgerEntry>> ledger(String shopId);
  Future<List<PortalPayment>> payments(String shopId);
}

class ApiCustomerPortalRepository implements CustomerPortalRepository {
  /// [base] `/merchant` reads the same views for a merchant (the shops' supplier records).
  ApiCustomerPortalRepository(this._client, {this.base = '/customer'});

  final ApiClient _client;
  final String base;

  Future<List<Map<String, dynamic>>> _list(
    String path, [
    Map<String, String>? query,
  ]) async => ((await _client.get(path, query: query)) as List)
      .cast<Map<String, dynamic>>();

  @override
  Future<List<LinkedShop>> shops() async => [
    for (final j in await _list('$base/shops')) LinkedShop.fromJson(j),
  ];

  @override
  Future<PortalSummary> summary(String shopId) async => PortalSummary.fromJson(
    ((await _client.get('$base/shops/$shopId/summary')) as Map)
        .cast<String, dynamic>(),
  );

  @override
  Future<List<PortalTransaction>> transactions(
    String shopId, {
    DateTime? start,
    DateTime? end,
  }) async => [
    for (final j in await _list('$base/shops/$shopId/transactions', {
      if (start != null) 'start': start.toUtc().toIso8601String(),
      if (end != null) 'end': end.toUtc().toIso8601String(),
    }))
      PortalTransaction.fromJson(j),
  ];

  @override
  Future<List<PortalLedgerEntry>> ledger(String shopId) async => [
    for (final j in await _list('$base/shops/$shopId/ledger'))
      PortalLedgerEntry.fromJson(j),
  ];

  @override
  Future<List<PortalPayment>> payments(String shopId) async => [
    for (final j in await _list('$base/shops/$shopId/payments'))
      PortalPayment.fromJson(j),
  ];
}

/// Used when the app is built without API_BASE_URL: there is no source of customer data, so every call
/// fails with the "no connection" error instead of showing invented figures.
class UnavailableCustomerPortalRepository implements CustomerPortalRepository {
  const UnavailableCustomerPortalRepository();

  static Never _fail() => throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<List<LinkedShop>> shops() async => _fail();

  @override
  Future<PortalSummary> summary(String shopId) async => _fail();

  @override
  Future<List<PortalTransaction>> transactions(
    String shopId, {
    DateTime? start,
    DateTime? end,
  }) async => _fail();

  @override
  Future<List<PortalLedgerEntry>> ledger(String shopId) async => _fail();

  @override
  Future<List<PortalPayment>> payments(String shopId) async => _fail();
}
