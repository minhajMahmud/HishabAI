import 'dart:typed_data';

class InvoiceExtraction {
  const InvoiceExtraction({
    this.id,
    required this.supplierName,
    required this.invoiceNumber,
    required this.invoiceDate,
    required this.lines,
    this.confidence = 0.0,
    this.imagePath,
    this.warnings = const [],
    this.duplicateOf,
    this.documentType = 'PURCHASE_INVOICE',
    this.documentTypeCandidates = const [],
    this.totalPaisa,
    this.paidPaisa,
    this.reader,
    this.imageBytes,
    this.isPdf = false,
    this.imageWidth,
    this.imageHeight,
    this.regions = const {},
    this.voice,
  });

  /// Server invoice record id; null for the demo, which has no server record.
  final String? id;

  final String supplierName;
  final String invoiceNumber;
  final DateTime? invoiceDate;
  final List<InvoiceExtractionLine> lines;
  final double confidence;
  final String? imagePath;

  /// Server findings the merchant must look at (arithmetic, AI-read values, duplicates).
  final List<String> warnings;

  /// An earlier invoice record with the same file or invoice number.
  final String? duplicateOf;

  /// What the paper is (ai_services/ocr/classify.py); only PURCHASE_INVOICE posts as a purchase.
  final String documentType;
  final List<String> documentTypeCandidates;

  /// Printed amounts; null means the document did not say (never read as zero).
  final int? totalPaisa;
  final int? paidPaisa;
  final String? reader;
  final Uint8List? imageBytes;
  final bool isPdf;
  final int? imageWidth;
  final int? imageHeight;

  /// field -> {line, text, page, box [x, y, w, h] | null}; "lines" is a list, one per item row.
  final Map<String, dynamic> regions;

  /// The merchant's spoken explanation compared with the document, incl. conflicts.
  final Map<String, dynamic>? voice;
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
