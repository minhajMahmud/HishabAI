class InvoiceExtraction {
  const InvoiceExtraction({
    required this.supplierName,
    required this.invoiceNumber,
    required this.invoiceDate,
    required this.lines,
    this.confidence = 0.0,
    this.imagePath,
  });

  final String supplierName;
  final String invoiceNumber;
  final DateTime? invoiceDate;
  final List<InvoiceExtractionLine> lines;
  final double confidence;
  final String? imagePath;
}

class InvoiceExtractionLine {
  const InvoiceExtractionLine({
    required this.productName,
    required this.quantity,
    required this.purchasePricePaisa,
  });

  final String productName;
  final double quantity;
  final int purchasePricePaisa;
}
