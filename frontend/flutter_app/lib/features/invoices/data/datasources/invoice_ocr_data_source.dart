import 'dart:typed_data';

import '../models/invoice_extraction.dart';

abstract interface class InvoiceOcrDataSource {
  /// True when the extraction is sample data instead of OCR of the selected image.
  bool get isDemonstration;

  /// Name kept from Part 05; the API implementation runs OCR on the image.
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
    Uint8List? imageBytes,
    String? filename,
  });
}

class DemoInvoiceOcrDataSource implements InvoiceOcrDataSource {
  const DemoInvoiceOcrDataSource();

  @override
  bool get isDemonstration => true;

  @override
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
    Uint8List? imageBytes,
    String? filename,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final today = DateTime.now();
    return InvoiceExtraction(
      supplierName: 'Sample supplier',
      invoiceNumber: 'DEMO-001',
      invoiceDate: DateTime(today.year, today.month, today.day),
      confidence: 0.88,
      imagePath: imagePath,
      lines: const [
        InvoiceExtractionLine(
          productName: 'Rice',
          quantity: 2,
          purchasePricePaisa: 12000,
        ),
      ],
    );
  }
}
