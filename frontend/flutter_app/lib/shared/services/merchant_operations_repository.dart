import '../models/merchant_records.dart';

/// Cross-feature persistence contract for atomic merchant bookkeeping operations.
abstract interface class MerchantOperationsRepository {
  Future<List<Customer>> customers(String shopId);
  Future<Customer> saveCustomer(
    String shopId,
    Customer customer, {
    int openingDuePaisa = 0,
  });
  Future<void> setCustomerActive(String shopId, String customerId, bool active);

  Future<List<Supplier>> suppliers(String shopId);
  Future<Supplier> saveSupplier(String shopId, Supplier supplier);

  Future<List<Product>> products(String shopId);
  Future<List<InventoryMovement>> inventoryMovements(
    String shopId,
    String productId,
  );
  Future<List<ProductPriceChange>> priceHistory(
    String shopId,
    String productId,
  );
  Future<Product> saveProduct(
    String shopId,
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  });
  Future<void> adjustStock(
    String shopId,
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  });

  /// Opens whole sealed packs into loose stock (negative: repacks loose stock); total stock does not change.
  /// [unit] names the pack size; empty = the product's pack.
  Future<void> openPack(
    String shopId,
    String productId,
    int packs, {
    String unit = '',
  });

  Future<List<TransactionRecord>> transactions(String shopId);
  Future<TransactionRecord> createTransaction(
    String shopId,
    TransactionDraft draft,
  );
  Future<void> cancelTransaction(
    String shopId,
    String transactionId, {
    required String reason,
  });

  /// Gives back part or all of a sale or purchase; prices come from the original.
  Future<TransactionRecord> returnTransaction(
    String shopId,
    String transactionId, {
    required Map<String, double> quantities,
    required int refundPaisa,
    required String paymentMethod,
    required String reason,
  });

  Future<List<PaymentRecord>> payments(String shopId);
  Future<PaymentRecord> recordPayment(
    String shopId, {
    required PaymentDirection direction,
    required String partyId,
    required int amountPaisa,
    required String method,
    required String reference,
    required String note,
  });
  /// Owner correction of a customer due or a supplier outstanding ([partyType] customer | supplier).
  Future<void> adjustDue(
    String shopId,
    String partyId, {
    required int deltaPaisa,
    required String reason,
    String partyType = 'customer',
  });

  Future<List<LedgerEntry>> ledger(
    String shopId, {
    required String partyType,
    required String partyId,
  });
  Future<List<PendingSyncItem>> pendingSyncItems(String shopId);
  Future<void> refreshNotifications(String shopId);
  Future<List<MerchantNotification>> notifications(String shopId);
  Future<void> markNotificationRead(String shopId, String notificationId);
  Future<int> localStorageBytes(String shopId);
}
