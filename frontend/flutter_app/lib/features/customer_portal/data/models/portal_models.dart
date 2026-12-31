/// Read-only views of the signed-in customer's own records (GET /customer/...).
class LinkedShop {
  const LinkedShop({
    required this.shopId,
    required this.shopName,
    required this.shopAddress,
    required this.shopMobile,
    required this.customerName,
    required this.duePaisa,
    this.lastPaymentAt,
    this.shopStatus = 'active',
    this.shopOwnerName = '',
    this.totalPaidPaisa = 0,
    this.transactionCount = 0,
    this.lastTransactionAt,
    this.totalPurchasePaisa = 0,
    this.totalCreditPaisa = 0,
  });

  factory LinkedShop.fromJson(Map<String, dynamic> j) => LinkedShop(
    shopId: j['shop_id'] as String,
    shopName: j['shop_name'] as String,
    shopAddress: j['shop_address'] as String,
    shopMobile: j['shop_mobile'] as String,
    customerName: j['customer_name'] as String,
    duePaisa: j['due_paisa'] as int,
    lastPaymentAt: _date(j['last_payment_at']),
    shopStatus: j['shop_status'] as String? ?? 'active',
    shopOwnerName: j['shop_owner_name'] as String? ?? '',
    totalPaidPaisa: j['total_paid_paisa'] as int? ?? 0,
    transactionCount: j['transaction_count'] as int? ?? 0,
    lastTransactionAt: _date(j['last_transaction_at']),
    totalPurchasePaisa: j['total_purchase_paisa'] as int? ?? 0,
    totalCreditPaisa: j['total_credit_paisa'] as int? ?? 0,
  );

  final String shopId;
  final String shopName;
  final String shopAddress;
  final String shopMobile;
  final String customerName;
  final int duePaisa;
  final DateTime? lastPaymentAt;

  /// `active` or `suspended` (by a platform admin): records stay readable, nothing new is recorded.
  final String shopStatus;
  final String shopOwnerName;

  /// Payments the shop recorded (a pending bKash/Nagad report is not counted).
  final int totalPaidPaisa;
  final int transactionCount;
  final DateTime? lastTransactionAt;

  /// Confirmed bills from this shop (cash + credit), and their unpaid part when billed.
  final int totalPurchasePaisa;
  final int totalCreditPaisa;
  bool get suspended => shopStatus == 'suspended';
}

/// A due reminder (তাগাদা) a shop sent to this customer.
class PortalReminder {
  const PortalReminder({
    required this.id,
    required this.shopId,
    required this.shopName,
    required this.amountPaisa,
    required this.createdAt,
    this.read = false,
    this.kind = 'due_reminder',
  });

  factory PortalReminder.fromJson(Map<String, dynamic> j) => PortalReminder(
    id: j['id'] as String,
    shopId: j['shop_id'] as String,
    shopName: j['shop_name'] as String,
    amountPaisa: j['amount_paisa'] as int,
    createdAt: _date(j['created_at'])!,
    read: j['read'] as bool? ?? false,
    kind: j['kind'] as String? ?? 'due_reminder',
  );

  final String id;
  final String shopId;
  final String shopName;
  final int amountPaisa;
  final DateTime createdAt;
  final bool read;

  /// due_reminder | payment_verified | payment_rejected
  final String kind;
}

class PortalItem {
  const PortalItem({
    required this.productName,
    required this.unit,
    required this.quantity,
    required this.unitPricePaisa,
    required this.totalPaisa,
  });

  factory PortalItem.fromJson(Map<String, dynamic> j) => PortalItem(
    productName: j['product_name'] as String,
    unit: j['unit'] as String,
    quantity: (j['quantity'] as num).toDouble(),
    unitPricePaisa: j['unit_price_paisa'] as int,
    totalPaisa: j['total_paisa'] as int,
  );

  final String productName;
  final String unit;
  final double quantity;
  final int unitPricePaisa;
  final int totalPaisa;
}

class PortalTransaction {
  const PortalTransaction({
    required this.id,
    required this.occurredAt,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.duePaisa,
    required this.paymentMethod,
    required this.cancelled,
    required this.items,
    this.kind = 'sale',
    this.shopId = '',
    this.shopName = '',
  });

  factory PortalTransaction.fromJson(Map<String, dynamic> j) =>
      PortalTransaction(
        id: j['id'] as String,
        occurredAt: _date(j['occurred_at'])!,
        totalPaisa: j['total_paisa'] as int,
        paidPaisa: j['paid_paisa'] as int,
        duePaisa: j['due_paisa'] as int,
        paymentMethod: j['payment_method'] as String,
        cancelled: j['status'] == 'CANCELLED',
        items: [
          for (final i in (j['items'] as List).cast<Map<String, dynamic>>())
            PortalItem.fromJson(i),
        ],
        kind: j['kind'] as String? ?? 'sale',
        shopId: j['shop_id'] as String? ?? '',
        shopName: j['shop_name'] as String? ?? '',
      );

  final String id;

  /// sale | saleReturn (customer); purchase | purchaseReturn (merchant).
  final String kind;

  /// Filled in the all-shops list (GET /customer/transactions); '' in a one-shop list.
  final String shopId;
  final String shopName;
  final DateTime occurredAt;
  final int totalPaisa;
  final int paidPaisa;
  final int duePaisa;
  final String paymentMethod;
  final bool cancelled;
  final List<PortalItem> items;
}

/// Ledger kinds: opening | transaction | payment | adjustment | cancellation.
class PortalLedgerEntry {
  const PortalLedgerEntry({
    required this.id,
    required this.kind,
    required this.deltaPaisa,
    required this.balancePaisa,
    required this.occurredAt,
    this.shopId = '',
    this.shopName = '',
    this.runningPaisa,
  });

  factory PortalLedgerEntry.fromJson(Map<String, dynamic> j) =>
      PortalLedgerEntry(
        id: j['id'] as String,
        kind: j['kind'] as String,
        deltaPaisa: j['delta_paisa'] as int,
        balancePaisa: j['balance_paisa'] as int,
        occurredAt: _date(j['occurred_at'])!,
        shopId: j['shop_id'] as String? ?? '',
        shopName: j['shop_name'] as String? ?? '',
        runningPaisa: j['running_paisa'] as int?,
      );

  /// Combined khata only (GET /customer/khata): the shop of this line, and the total owed across all
  /// shops after it. [balancePaisa] stays this shop's own balance.
  final String shopId;
  final String shopName;
  final int? runningPaisa;

  final String id;
  final String kind;
  final int deltaPaisa;
  final int balancePaisa;
  final DateTime occurredAt;
}

class PortalPayment {
  const PortalPayment({
    required this.id,
    required this.amountPaisa,
    required this.method,
    required this.occurredAt,
  });

  factory PortalPayment.fromJson(Map<String, dynamic> j) => PortalPayment(
    id: j['id'] as String,
    amountPaisa: j['amount_paisa'] as int,
    method: j['method'] as String,
    occurredAt: _date(j['occurred_at'])!,
  );

  final String id;
  final int amountPaisa;
  final String method;
  final DateTime occurredAt;
}

class PortalSummary {
  const PortalSummary({
    required this.shop,
    required this.recentTransactions,
    required this.transactionCount,
  });

  factory PortalSummary.fromJson(Map<String, dynamic> j) => PortalSummary(
    shop: LinkedShop.fromJson((j['shop'] as Map).cast<String, dynamic>()),
    recentTransactions: [
      for (final t
          in (j['recent_transactions'] as List).cast<Map<String, dynamic>>())
        PortalTransaction.fromJson(t),
    ],
    transactionCount: j['transaction_count'] as int,
  );

  final LinkedShop shop;
  final List<PortalTransaction> recentTransactions;
  final int transactionCount;
}

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toLocal();
