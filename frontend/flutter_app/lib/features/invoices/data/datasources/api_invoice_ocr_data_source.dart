import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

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
      'pdf' => 'application/pdf',
      _ => 'image/jpeg',
    };
    final bytes = imageBytes ?? await File(imagePath).readAsBytes();
    final m = await _client.uploadBytes(
      '/invoices',
      'image',
      bytes,
      name.isEmpty ? 'invoice.jpg' : name,
      type,
    );
    return invoiceFromJson(
      (m as Map).cast<String, dynamic>(),
      imagePath: imagePath,
      imageBytes: bytes,
      isPdf: type == 'application/pdf',
    );
  }

  @override
  Future<InvoiceExtraction> explain(
    InvoiceExtraction extraction, {
    String? text,
    String? audioPath,
  }) async {
    final path = '/invoices/${extraction.id}/voice';
    final Object? m;
    if (audioPath == null) {
      m = await _client.postForm(path, {'text': text ?? ''});
    } else if (kIsWeb) {
      final resp = await http.get(Uri.parse(audioPath));
      if (resp.statusCode >= 400) {
        throw const ApiException('ERR-VOICE-001', 400);
      }
      m = await _client.uploadBytes(
        path,
        'audio',
        resp.bodyBytes,
        'voice.webm',
        'audio/webm',
      );
    } else {
      m = await _client.upload(path, 'audio', File(audioPath), 'audio/mp4');
    }
    return invoiceFromJson(
      (m as Map).cast<String, dynamic>(),
      imagePath: extraction.imagePath,
      imageBytes: extraction.imageBytes,
      isPdf: extraction.isPdf,
    );
  }

  @override
  Future<void> confirm(String invoiceId, Map<String, dynamic> body) =>
      _client.post('/invoices/$invoiceId/confirm', body);
}

InvoiceExtraction invoiceFromJson(
  Map<String, dynamic> data, {
  String? imagePath,
  Uint8List? imageBytes,
  bool isPdf = false,
}) {
  final date = data['invoice_date'] as String?;
  return InvoiceExtraction(
    id: data['id'] as String?,
    supplierName: data['supplier_name'] as String,
    invoiceNumber: data['invoice_number'] as String,
    invoiceDate: date == null ? null : DateTime.parse(date),
    confidence: (data['confidence'] as num?)?.toDouble() ?? 0,
    imagePath: imagePath,
    imageBytes: imageBytes,
    isPdf: isPdf,
    warnings: (data['warnings'] as List? ?? const []).cast<String>(),
    duplicateOf: data['duplicate_of'] as String?,
    documentType: data['document_type'] as String? ?? 'UNKNOWN',
    documentTypeCandidates: (data['document_type_candidates'] as List? ?? [])
        .cast<String>(),
    totalPaisa: data['total_paisa'] as int?,
    paidPaisa: data['paid_paisa'] as int?,
    reader: data['reader'] as String?,
    imageWidth: data['image_width'] as int?,
    imageHeight: data['image_height'] as int?,
    regions: (data['regions'] as Map? ?? const {}).cast<String, dynamic>(),
    voice: (data['voice'] as Map?)?.cast<String, dynamic>(),
    paymentMethod: data['payment_method'] as String?,
    customerName: data['customer_name'] as String? ?? '',
    previousDuePaisa: data['previous_due_paisa'] as int?,
    customerPhone: data['customer_phone'] as String? ?? '',
    reviewFields: (data['review_fields'] as List? ?? const []).cast<String>(),
    discountPaisa: data['discount_paisa'] as int?,
    taxPaisa: data['tax_paisa'] as int?,
    chargesPaisa: data['charges_paisa'] as int?,
    lines: [
      for (final line in (data['lines'] as List).cast<Map<String, dynamic>>())
        InvoiceExtractionLine(
          productName: line['product_name'] as String,
          quantity: (line['quantity'] as num).toDouble(),
          purchasePricePaisa: line['unit_price_paisa'] as int,
          unit: line['unit'] as String?,
          matchedProductId: line['matched_product_id'] as String?,
          candidates: [
            for (final c in (line['candidates'] as List? ?? const []))
              ((c as Map)['id'] as String, c['name'] as String),
          ],
          calculatedTotal: line['total_source'] == 'calculated',
          writtenTotalPaisa: line['total_paisa'] as int?,
          expectedTotalPaisa: line['expected_total_paisa'] as int?,
        ),
    ],
  );
}
