/// A shop's bKash/Nagad receiving number (GET /shop/payment-methods, GET /customer/shops/{id}/payment-methods).
class PaymentMethodSetting {
  const PaymentMethodSetting({
    required this.method,
    this.enabled = true,
    this.accountNumber = '',
    this.accountType = 'personal',
    this.holderName = '',
    this.instructions = '',
  });

  factory PaymentMethodSetting.fromJson(Map<String, dynamic> j) =>
      PaymentMethodSetting(
        method: j['method'] as String,
        enabled: j['enabled'] as bool? ?? true,
        accountNumber: j['account_number'] as String? ?? '',
        accountType: j['account_type'] as String? ?? 'personal',
        holderName: j['holder_name'] as String? ?? '',
        instructions: j['instructions'] as String? ?? '',
      );

  /// `bkash` or `nagad`.
  final String method;
  final bool enabled;
  final String accountNumber;

  /// `personal` (Send Money), `merchant` (Payment) or `agent` (Cash In).
  final String accountType;
  final String holderName;
  final String instructions;

  String get label => method == 'bkash' ? 'bKash' : 'Nagad';

  Map<String, dynamic> toJson() => {
    'method': method,
    'enabled': enabled,
    'account_number': accountNumber,
    'account_type': accountType,
    'holder_name': holderName,
    'instructions': instructions,
  };
}

/// A customer's "I sent it" report. Not money in the books until the shop verifies it.
class PaymentRequestRecord {
  const PaymentRequestRecord({
    required this.id,
    required this.shopId,
    required this.shopName,
    required this.customerId,
    required this.customerName,
    required this.method,
    required this.toNumber,
    required this.amountPaisa,
    required this.externalTxnId,
    required this.paidAt,
    required this.status,
    required this.createdAt,
    this.customerPhone = '',
    this.senderNumber = '',
    this.note = '',
    this.rejectionReason = '',
    this.decidedAt,
  });

  factory PaymentRequestRecord.fromJson(Map<String, dynamic> j) =>
      PaymentRequestRecord(
        id: j['id'] as String,
        shopId: j['shop_id'] as String,
        shopName: j['shop_name'] as String,
        customerId: j['customer_id'] as String,
        customerName: j['customer_name'] as String,
        customerPhone: j['customer_phone'] as String? ?? '',
        method: j['method'] as String,
        toNumber: j['to_number'] as String,
        amountPaisa: j['amount_paisa'] as int,
        externalTxnId: j['external_txn_id'] as String,
        senderNumber: j['sender_number'] as String? ?? '',
        paidAt: DateTime.parse(j['paid_at'] as String).toLocal(),
        note: j['note'] as String? ?? '',
        status: j['status'] as String,
        rejectionReason: j['rejection_reason'] as String? ?? '',
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        decidedAt: j['decided_at'] == null
            ? null
            : DateTime.parse(j['decided_at'] as String).toLocal(),
      );

  final String id;
  final String shopId;
  final String shopName;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String method;
  final String toNumber;
  final int amountPaisa;
  final String externalTxnId;
  final String senderNumber;
  final DateTime paidAt;
  final String note;

  /// pending | verified | rejected | cancelled
  final String status;
  final String rejectionReason;
  final DateTime createdAt;
  final DateTime? decidedAt;

  String get methodLabel => method == 'bkash' ? 'bKash' : 'Nagad';
}
