import 'dart:io';
import 'dart:typed_data';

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
    Uint8List? imageBytes,
    String? filename,
  }) async {
    final name = filename ?? imagePath.split(RegExp(r'[/\\]')).last;
    final extension = name.split('.').last.toLowerCase();
    final type = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final m =
        (imageBytes != null
                ? await _client.uploadBytes(
                    '/invoices',
                    'image',
                    imageBytes,
                    name.isEmpty ? 'invoice.jpg' : name,
                    type,
                  )
                : await _client.upload(
                    '/invoices',
                    'image',
                    File(imagePath),
                    type,
                  ))
            as Map;
    final data = m.cast<String, dynamic>();
    final date = data['invoice_date'] as String?;
    return InvoiceExtraction(
      supplierName: data['supplier_name'] as String,
      invoiceNumber: data['invoice_number'] as String,
      invoiceDate: date == null ? null : DateTime.parse(date),
      confidence: (data['confidence'] as num?)?.toDouble() ?? 0,
      imagePath: imagePath,
      lines: [
        for (final line in (data['lines'] as List).cast<Map<String, dynamic>>())
          InvoiceExtractionLine(
            productName: line['product_name'] as String,
            quantity: (line['quantity'] as num).toDouble(),
            purchasePricePaisa: line['unit_price_paisa'] as int,
          ),
      ],
    );
  }
}
