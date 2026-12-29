import '../../../../core/network/api_client.dart';
import '../../domain/entities/cash_flow_estimate.dart';
import 'cash_flow_forecast_data_source.dart';

/// GET /finance/cash-flow-forecast: an estimate from 30-day averages, always labelled as an estimate.
class ApiCashFlowForecastDataSource implements CashFlowForecastDataSource {
  ApiCashFlowForecastDataSource(this._client);

  final ApiClient _client;

  @override
  bool get isDemonstration => false;

  @override
  Future<CashFlowEstimate> loadDemonstration(int days) async {
    final m =
        (await _client.get(
                  '/finance/cash-flow-forecast',
                  query: {'days': '$days'},
                )
                as Map)
            .cast<String, dynamic>();
    return CashFlowEstimate(
      days: m['days'] as int,
      expectedCollectionsPaisa: m['expected_collections_paisa'] as int,
      upcomingSupplierPaymentsPaisa:
          m['upcoming_supplier_payments_paisa'] as int,
      expectedRequirementPaisa: m['expected_requirement_paisa'] as int,
      availableCashPaisa: m['available_cash_paisa'] as int,
      shortfallPaisa: m['shortfall_paisa'] as int,
      confidence: (m['confidence'] as num).toDouble(),
    );
  }
}
