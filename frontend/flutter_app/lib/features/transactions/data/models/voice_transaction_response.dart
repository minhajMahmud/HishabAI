import '../../../../shared/models/merchant_records.dart';

class VoiceTransactionResponse {
  const VoiceTransactionResponse({
    required this.transcript,
    required this.audioClear,
    required this.confidence,
    required this.kind,
    this.rawKind,
    this.customerName,
    this.productName,
    this.quantity,
    this.unitPricePaisa,
    this.paidPaisa,
    this.occurredAt,
    this.missingFields = const [],
  });

  final String transcript;
  final bool audioClear;
  final double confidence;
  final TransactionKind? kind;
  final String? rawKind;
  final String? customerName;
  final String? productName;
  final double? quantity;
  final int? unitPricePaisa;
  final int? paidPaisa;
  final DateTime? occurredAt;
  final List<String> missingFields;
}
