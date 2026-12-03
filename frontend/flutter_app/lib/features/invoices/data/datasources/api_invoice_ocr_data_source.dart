import 'dart:io';

import '../../../../core/network/api_client.dart';
import '../models/invoice_extraction.dart';
import 'invoice_ocr_data_source.dart';

/// POST /invoices: server-side OCR. The result is unverified; the existing verification screen and the
/// transaction confirmation screen remain the only path to a saved purchase.
class ApiInvoiceOcrDataSource implements InvoiceOcrDataSource {
  ApiInvoiceOcrDataSource(this._client);

  final ApiClient _client;

  @override
  bool get isDemonstration => false;

  @override
  Future<InvoiceExtraction> loadDemonstration({
    required String imagePath,
  }) async {
    final extension = imagePath.split('.').last.toLowerCase();
    final type = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final m = (await _client.upload(
      '/invoices',
      'image',
      File(imagePath),
      type,
    ) as Map).cast<String, dynamic>();
    final date = m['invoice_date'] as String?;
    return InvoiceExtraction(
      supplierName: m['supplier_name'] as String,
      invoiceNumber: m['invoice_number'] as String,
      invoiceDate: date == null ? null : DateTime.parse(date),
      confidence: (m['confidence'] as num?)?.toDouble() ?? 0,
      imagePath: imagePath,
      lines: [
        for (final line in (m['lines'] as List).cast<Map<String, dynamic>>())
          InvoiceExtractionLine(
            productName: line['product_name'] as String,
            quantity: (line['quantity'] as num).toDouble(),
            purchasePricePaisa: line['unit_price_paisa'] as int,
          ),
      ],
    );
  }
}
