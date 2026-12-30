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
    this.paymentMethod,
    this.customerName = '',
    this.previousDuePaisa,
    this.customerPhone = '',
    this.reviewFields = const [],
    this.discountPaisa,
    this.taxPaisa,
    this.chargesPaisa,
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

  /// Printed payment method (CASH, MOBILE_BANKING, BANK, CARD); null when none or several.
  final String? paymentMethod;

  /// The buyer line of the shop's own memo (ক্রেতা / Customer); empty when not printed.
  final String customerName;

  /// An older balance printed on the memo; shown next to the khata, never posted.
  final int? previousDuePaisa;
  final String customerPhone;

  /// Fields read with low OCR confidence ("total_paisa", "lines.0", ...): the merchant must check them.
  final List<String> reviewFields;

  /// Printed discount, VAT/tax and other charges (delivery, labour); null when not on the memo.
  final int? discountPaisa;
  final int? taxPaisa;
  final int? chargesPaisa;
}

class InvoiceExtractionLine {
  const InvoiceExtractionLine({
    required this.productName,
    required this.quantity,
    required this.purchasePricePaisa,
    this.unit,
    this.matchedProductId,
    this.candidates = const [],
    this.calculatedTotal = false,
    this.writtenTotalPaisa,
    this.expectedTotalPaisa,
  });

  final String productName;
  final double quantity;

  /// Price per [unit] as written (৳120 a ডজন).
  final int purchasePricePaisa;

  /// The unit written on the memo (ডজন, kg), null when none was written.
  final String? unit;

  /// Set by the server only when one catalogue product clearly fits.
  final String? matchedProductId;

  /// Products that could fit when the server could not decide: (id, name).
  final List<(String, String)> candidates;

  /// The line total was not written: quantity x price was worked out.
  final bool calculatedTotal;

  /// The amount written on the memo, and quantity x rate when the two differ (never replaced: the merchant decides).
  final int? writtenTotalPaisa;
  final int? expectedTotalPaisa;
}
