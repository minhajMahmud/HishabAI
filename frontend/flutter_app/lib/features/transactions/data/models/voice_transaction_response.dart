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
    this.paymentMethod,
    this.customerCandidates = const [],
    this.spokenCustomerName,
    this.spokenProductName,
    this.unit,
    this.productCandidates = const [],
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

  /// CASH | BANK | MOBILE_BANKING, only when the merchant said it.
  final String? paymentMethod;

  /// Names of every customer the speech could mean; the merchant must pick one.
  final List<String> customerCandidates;

  /// A name that was said but matches no customer; offered in "add customer", never auto-created.
  final String? spokenCustomerName;

  /// Said, but no product fits: added on continue (sale: with the sold quantity as opening stock).
  final String? spokenProductName;

  /// kg | g | litre | piece | packet | dozen | sack | box, as spoken.
  final String? unit;

  /// (id, name) of every product the speech could mean; one is preselected, several must be picked.
  final List<({String id, String name})> productCandidates;
  final List<String> missingFields;
}
