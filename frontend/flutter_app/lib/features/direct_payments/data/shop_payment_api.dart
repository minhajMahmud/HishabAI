import '../../../core/network/api_client.dart';
import 'direct_payment_models.dart';

/// Shop side: receiving numbers (owner) and customers' payment reports (staff with payments).
class ShopPaymentApi {
  const ShopPaymentApi(this._client);

  final ApiClient _client;

  List<Map<String, dynamic>> _list(Object? value) =>
      (value as List).cast<Map<String, dynamic>>();

  Future<List<PaymentMethodSetting>> methods() async => [
    for (final j in _list(await _client.get('/shop/payment-methods')))
      PaymentMethodSetting.fromJson(j),
  ];

  Future<List<PaymentMethodSetting>> saveMethods(
    List<PaymentMethodSetting> methods,
  ) async => [
    for (final j in _list(
      await _client.put('/shop/payment-methods', {
        'methods': [for (final m in methods) m.toJson()],
      }),
    ))
      PaymentMethodSetting.fromJson(j),
  ];

  Future<List<PaymentRequestRecord>> requests({String? status}) async => [
    for (final j in _list(
      await _client.get(
        '/payment-requests',
        query: status == null ? null : {'status': status},
      ),
    ))
      PaymentRequestRecord.fromJson(j),
  ];

  Future<PaymentRequestRecord> verify(String id) async =>
      PaymentRequestRecord.fromJson(
        ((await _client.post('/payment-requests/$id/verify', const {})) as Map)
            .cast<String, dynamic>(),
      );

  Future<PaymentRequestRecord> reject(String id, String reason) async =>
      PaymentRequestRecord.fromJson(
        ((await _client.post('/payment-requests/$id/reject', {
                  'reason': reason,
                }))
                as Map)
            .cast<String, dynamic>(),
      );
}
