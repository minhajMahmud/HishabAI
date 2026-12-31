import '../../../../core/network/api_client.dart';
import '../../../direct_payments/data/direct_payment_models.dart';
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

  /// Bills from every linked shop, or one when [shopId] is given; newest first.
  Future<List<PortalTransaction>> allTransactions({
    String? shopId,
    DateTime? start,
    DateTime? end,
  });

  /// Every shop's ledger merged by time (oldest first), with the running total across shops.
  Future<List<PortalLedgerEntry>> khata();
  Future<List<PortalPayment>> payments(String shopId);

  /// Due reminders the shops sent (customer portal only).
  Future<List<PortalReminder>> reminders();
  Future<void> markReminderRead(String id);

  /// The shop's enabled bKash/Nagad numbers, and the customer's reports of money sent to them.
  Future<List<PaymentMethodSetting>> paymentMethods(String shopId);
  Future<PaymentRequestRecord> submitPayment(
    String shopId, {
    required String method,
    required int amountPaisa,
    required String transactionId,
    String senderNumber = '',
    String note = '',
  });
  Future<List<PaymentRequestRecord>> paymentRequests();
  Future<PaymentRequestRecord> cancelPaymentRequest(String id);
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
  Future<List<PortalTransaction>> allTransactions({
    String? shopId,
    DateTime? start,
    DateTime? end,
  }) async => [
    for (final j in await _list('$base/transactions', {
      'shop_id': ?shopId,
      if (start != null) 'start': start.toUtc().toIso8601String(),
      if (end != null) 'end': end.toUtc().toIso8601String(),
    }))
      PortalTransaction.fromJson(j),
  ];

  @override
  Future<List<PortalLedgerEntry>> khata() async => [
    for (final j in await _list('$base/khata')) PortalLedgerEntry.fromJson(j),
  ];

  @override
  Future<List<PortalPayment>> payments(String shopId) async => [
    for (final j in await _list('$base/shops/$shopId/payments'))
      PortalPayment.fromJson(j),
  ];

  @override
  Future<List<PortalReminder>> reminders() async => [
    for (final j in await _list('$base/reminders')) PortalReminder.fromJson(j),
  ];

  @override
  Future<void> markReminderRead(String id) =>
      _client.post('$base/reminders/$id/read', const {});

  @override
  Future<List<PaymentMethodSetting>> paymentMethods(String shopId) async => [
    for (final j in await _list('$base/shops/$shopId/payment-methods'))
      PaymentMethodSetting.fromJson(j),
  ];

  @override
  Future<PaymentRequestRecord> submitPayment(
    String shopId, {
    required String method,
    required int amountPaisa,
    required String transactionId,
    String senderNumber = '',
    String note = '',
  }) async => PaymentRequestRecord.fromJson(
    ((await _client.post('$base/shops/$shopId/payment-requests', {
              'method': method,
              'amount_paisa': amountPaisa,
              'external_txn_id': transactionId,
              'sender_number': senderNumber,
              'note': note,
            }))
            as Map)
        .cast<String, dynamic>(),
  );

  @override
  Future<List<PaymentRequestRecord>> paymentRequests() async => [
    for (final j in await _list('$base/payment-requests'))
      PaymentRequestRecord.fromJson(j),
  ];

  @override
  Future<PaymentRequestRecord> cancelPaymentRequest(String id) async =>
      PaymentRequestRecord.fromJson(
        ((await _client.post('$base/payment-requests/$id/cancel', const {}))
                as Map)
            .cast<String, dynamic>(),
      );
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
  Future<List<PortalTransaction>> allTransactions({
    String? shopId,
    DateTime? start,
    DateTime? end,
  }) async => _fail();

  @override
  Future<List<PortalLedgerEntry>> khata() async => _fail();

  @override
  Future<List<PortalPayment>> payments(String shopId) async => _fail();

  @override
  Future<List<PortalReminder>> reminders() async => _fail();

  @override
  Future<void> markReminderRead(String id) async => _fail();

  @override
  Future<List<PaymentMethodSetting>> paymentMethods(String shopId) async =>
      _fail();

  @override
  Future<PaymentRequestRecord> submitPayment(
    String shopId, {
    required String method,
    required int amountPaisa,
    required String transactionId,
    String senderNumber = '',
    String note = '',
  }) async => _fail();

  @override
  Future<List<PaymentRequestRecord>> paymentRequests() async => _fail();

  @override
  Future<PaymentRequestRecord> cancelPaymentRequest(String id) async =>
      _fail();
}
