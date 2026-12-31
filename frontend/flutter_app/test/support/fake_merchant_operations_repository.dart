import 'dart:async';

import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:hishab_ai/shared/services/merchant_notification_generator.dart';
import 'package:hishab_ai/shared/services/merchant_operations_repository.dart';

/// In-memory repository shared by widget tests and UI snapshot tests.
class FakeMerchantOperationsRepository implements MerchantOperationsRepository {
  FakeMerchantOperationsRepository({
    this._customers = const [],
    this._suppliers = const [],
    this._products = const [],
    this._transactions = const [],
    this._payments = const [],
    this._priceHistories = const {},
    this.transactionGate,
  });

  final List<Customer> _customers;
  final List<Supplier> _suppliers;
  final List<Product> _products;
  final List<TransactionRecord> _transactions;
  final List<PaymentRecord> _payments;
  final Map<String, List<ProductPriceChange>> _priceHistories;
  final Completer<void>? transactionGate;
  final List<LedgerEntry> ledgerEntries = [];
  final List<TransactionDraft> transactionDrafts = [];
  final List<MerchantNotification> _notifications = [];

  int transactionWrites = 0;

  /// Records added through save*, with the opening stock each product got.
  final List<Customer> savedCustomers = [];
  final List<Supplier> savedSuppliers = [];
  final List<Product> savedProducts = [];
  final Map<String, double> openingStocks = {};

  @override
  Future<List<Customer>> customers(String shopId) async => [
    ..._customers,
    ...savedCustomers,
  ];

  @override
  Future<Customer> saveCustomer(
    String shopId,
    Customer customer, {
    int openingDuePaisa = 0,
  }) async {
    savedCustomers.add(customer);
    return customer;
  }

  @override
  Future<void> setCustomerActive(
    String shopId,
    String customerId,
    bool active,
  ) async {}

  @override
  Future<List<Supplier>> suppliers(String shopId) async => [
    ..._suppliers,
    ...savedSuppliers,
  ];

  @override
  Future<Supplier> saveSupplier(String shopId, Supplier supplier) async {
    savedSuppliers.add(supplier);
    return supplier;
  }

  @override
  Future<List<Product>> products(String shopId) async => [
    ..._products,
    ...savedProducts,
  ];

  @override
  Future<List<InventoryMovement>> inventoryMovements(
    String shopId,
    String productId,
  ) async => const [];

  @override
  Future<List<ProductPriceChange>> priceHistory(
    String shopId,
    String productId,
  ) async => _priceHistories[productId] ?? const [];

  @override
  Future<Product> saveProduct(
    String shopId,
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  }) async {
    savedProducts.add(product);
    openingStocks[product.id] = openingStock;
    return product;
  }

  @override
  Future<void> adjustStock(
    String shopId,
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  }) async => adjustedStock[productId] = actualStock;

  /// Last stock count set per product by [adjustStock].
  final Map<String, double> adjustedStock = {};

  final openedPacks = <(String, int)>[];

  @override
  Future<void> openPack(
    String shopId,
    String productId,
    int packs, {
    String unit = '',
  }) async => openedPacks.add((productId, packs));

  @override
  Future<List<TransactionRecord>> transactions(String shopId) async =>
      _transactions;

  @override
  Future<TransactionRecord> createTransaction(
    String shopId,
    TransactionDraft draft,
  ) async {
    transactionWrites += 1;
    await transactionGate?.future;
    transactionDrafts.add(draft);
    if (draft.customerId != null && draft.duePaisa > 0) {
      ledgerEntries.add(
        LedgerEntry(
          id: draft.clientId,
          description: 'Sale',
          deltaPaisa: draft.duePaisa,
          balancePaisa: draft.duePaisa,
          occurredAt: DateTime.now(),
          syncStatus: 'PENDING',
        ),
      );
    } else if (draft.supplierId != null && draft.duePaisa > 0) {
      ledgerEntries.add(
        LedgerEntry(
          id: draft.clientId,
          description: 'Purchase',
          deltaPaisa: draft.duePaisa,
          balancePaisa: draft.duePaisa,
          occurredAt: DateTime.now(),
          syncStatus: 'PENDING',
        ),
      );
    }
    return TransactionRecord(
      id: draft.clientId,
      kind: draft.kind,
      totalPaisa: draft.totalPaisa,
      paidPaisa: draft.paidPaisa,
      duePaisa: draft.duePaisa,
      paymentMethod: draft.paymentMethod,
      occurredAt: DateTime.now(),
      syncStatus: 'PENDING',
      items: draft.items,
    );
  }

  @override
  Future<void> cancelTransaction(
    String shopId,
    String transactionId, {
    required String reason,
  }) async {}

  @override
  Future<TransactionRecord> returnTransaction(
    String shopId,
    String transactionId, {
    required Map<String, double> quantities,
    required int refundPaisa,
    required String paymentMethod,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<List<PaymentRecord>> payments(String shopId) async => _payments;

  @override
  Future<PaymentRecord> recordPayment(
    String shopId, {
    required PaymentDirection direction,
    required String partyId,
    required int amountPaisa,
    required String method,
    required String reference,
    required String note,
  }) async {
    final payment = PaymentRecord(
      id: 'payment-${recordedPayments.length + 1}',
      direction: direction,
      partyId: partyId,
      partyName: '',
      amountPaisa: amountPaisa,
      method: method,
      occurredAt: DateTime.now(),
      syncStatus: 'pending',
      reference: reference,
      note: note,
    );
    recordedPayments.add(payment);
    return payment;
  }

  final List<PaymentRecord> recordedPayments = [];

  final List<(String, String, int)> adjustedDues = [];

  @override
  Future<void> adjustDue(
    String shopId,
    String partyId, {
    required int deltaPaisa,
    required String reason,
    String partyType = 'customer',
  }) async => adjustedDues.add((partyType, partyId, deltaPaisa));

  @override
  Future<List<LedgerEntry>> ledger(
    String shopId, {
    required String partyType,
    required String partyId,
  }) async => ledgerEntries;

  @override
  Future<List<PendingSyncItem>> pendingSyncItems(String shopId) async =>
      const [];

  @override
  Future<void> refreshNotifications(String shopId) async {
    final previous = {for (final item in _notifications) item.id: item};
    final generated = MerchantNotificationGenerator.generate(
      products: _products,
      customers: _customers,
      suppliers: _suppliers,
    );
    _notifications
      ..clear()
      ..addAll(
        generated.map(
          (item) => MerchantNotification(
            id: item.id,
            type: item.type,
            targetId: item.targetId,
            targetName: item.targetName,
            createdAt: previous[item.id]?.createdAt ?? item.createdAt,
            readAt: previous[item.id]?.readAt,
          ),
        ),
      );
  }

  @override
  Future<List<MerchantNotification>> notifications(String shopId) async =>
      List.unmodifiable(_notifications);

  @override
  Future<void> markNotificationRead(
    String shopId,
    String notificationId,
  ) async {
    final index = _notifications.indexWhere(
      (item) => item.id == notificationId,
    );
    if (index < 0) return;
    final item = _notifications[index];
    _notifications[index] = MerchantNotification(
      id: item.id,
      type: item.type,
      targetId: item.targetId,
      targetName: item.targetName,
      createdAt: item.createdAt,
      readAt: DateTime.now(),
    );
  }

  @override
  Future<int> localStorageBytes(String shopId) async => 4096;
}
