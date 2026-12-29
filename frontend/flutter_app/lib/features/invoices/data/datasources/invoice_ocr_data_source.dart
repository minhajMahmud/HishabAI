import 'dart:typed_data';

import '../models/invoice_extraction.dart';

abstract interface class InvoiceOcrDataSource {
  /// True when the extraction is sample data instead of OCR of the selected image.
  bool get isDemonstration;

  /// Name kept from Part 05; the API implementation runs OCR on the image or PDF.
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
    Uint8List? imageBytes,
    String? filename,
  });

  /// The merchant's voice recording or typed words about the document; returns it with `voice` filled.
  Future<InvoiceExtraction> explain(
    InvoiceExtraction extraction, {
    String? text,
    String? audioPath,
  });

  /// Books the verified purchase on the server and links it to the invoice record (POST /invoices/{id}/confirm).
  Future<void> confirm(String invoiceId, Map<String, dynamic> body);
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
      imageBytes: imageBytes,
      lines: const [
        InvoiceExtractionLine(
          productName: 'Rice',
          quantity: 2,
          purchasePricePaisa: 12000,
        ),
      ],
    );
  }

  /// The demo has no server record to explain or confirm.
  @override
  Future<InvoiceExtraction> explain(
    InvoiceExtraction extraction, {
    String? text,
    String? audioPath,
  }) => throw UnsupportedError('demo only');

  @override
  Future<void> confirm(String invoiceId, Map<String, dynamic> body) async {}
}
