import '../../domain/entities/cash_flow_estimate.dart';

abstract interface class CashFlowForecastDataSource {
  /// True when figures are sample data rather than an estimate from the shop's records.
  bool get isDemonstration;

  /// Name kept from Part 05; the API implementation returns a real (labelled) estimate.
  Future<CashFlowEstimate> loadDemonstration(int days);
}

class DemoCashFlowForecastDataSource implements CashFlowForecastDataSource {
  const DemoCashFlowForecastDataSource();

  @override
  bool get isDemonstration => true;

  @override
  Future<CashFlowEstimate> loadDemonstration(int days) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    const collections = 850000;
    const supplierPayments = 600000;
    const availableCash = 500000;
    return CashFlowEstimate(
      days: days,
      expectedCollectionsPaisa: collections,
      upcomingSupplierPaymentsPaisa: supplierPayments,
      expectedRequirementPaisa: supplierPayments,
      availableCashPaisa: availableCash,
      shortfallPaisa: (supplierPayments - collections - availableCash)
          .clamp(0, 1 << 31)
          .toInt(),
      confidence: 0.62,
    );
  }
}
