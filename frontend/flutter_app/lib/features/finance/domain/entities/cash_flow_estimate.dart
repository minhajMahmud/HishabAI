class CashFlowEstimate {
  const CashFlowEstimate({
    required this.days,
    required this.expectedCollectionsPaisa,
    required this.upcomingSupplierPaymentsPaisa,
    required this.expectedRequirementPaisa,
    required this.availableCashPaisa,
    required this.shortfallPaisa,
    required this.confidence,
  });

  final int days;
  final int expectedCollectionsPaisa;
  final int upcomingSupplierPaymentsPaisa;
  final int expectedRequirementPaisa;
  final int availableCashPaisa;
  final int shortfallPaisa;
  final double confidence;
}
