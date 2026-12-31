import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../../shared/services/merchant_operations_repository.dart';
import '../../../../core/network/api_client.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';
import '../../domain/usecases/transaction_calculator.dart';

/// Coordinates the merchant's local operations and refreshes dependent ledgers after each write.
class MerchantOperationsController extends ChangeNotifier {
  MerchantOperationsController(this._repository);

  final MerchantOperationsRepository _repository;

  /// Signed-in user's permissions in the open shop (set by the router from GET /shop; owner: all). Screens use
  /// it to hide actions the server would reject, so offline entries never queue up only to fail at sync.
  Set<String> permissions = const {...ShopPermission.all};
  bool can(String permission) => permissions.contains(permission);

  /// Puts a due reminder in the customer's portal; true when the customer has an app account to see it.
  /// Null without a server (demo build): the screen falls back to copying the text.
  Future<bool> Function(String customerId)? sendReminder;

  String? _shopId;
  String? error;
  bool isLoading = false;
  List<Customer> customers = const [];
  List<Supplier> suppliers = const [];
  List<Product> products = const [];
  List<TransactionRecord> transactions = const [];
  List<PaymentRecord> payments = const [];
  List<PendingSyncItem> syncQueue = const [];
  List<MerchantNotification> notifications = const [];

  Future<void> load(String shopId) async {
    if (_shopId == shopId && !isLoading) return;
    _shopId = shopId;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await _reload();
    } on DatabaseException catch (exception) {
      error = exception.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (_shopId == null) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await _reload();
    } on DatabaseException catch (exception) {
      error = exception.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Everything a customer or supplier settled: separate payments plus the part paid at the sale or purchase.
  int paidPaisa(String partyId) =>
      payments
          .where((p) => p.partyId == partyId)
          .fold<int>(0, (sum, p) => sum + p.amountPaisa) +
      transactions
          .where((t) => t.partyId == partyId && !t.isCancelled)
          .fold<int>(0, (sum, t) => sum + t.paidPaisa);

  Future<Customer> saveCustomer(
    Customer customer, {
    int openingDuePaisa = 0,
  }) async {
    final stored = await _repository.saveCustomer(
      _requireShop(),
      customer,
      openingDuePaisa: openingDuePaisa,
    );
    await refresh();
    return stored;
  }

  Future<void> setCustomerActive(String customerId, bool active) async {
    await _repository.setCustomerActive(_requireShop(), customerId, active);
    await refresh();
  }

  Future<Supplier> saveSupplier(Supplier supplier) async {
    final stored = await _repository.saveSupplier(_requireShop(), supplier);
    await refresh();
    return stored;
  }

  /// Quick add from voice or a memo: a supplier already saved under exactly this name is used, never doubled.
  Future<Supplier> supplierNamed(String name) async =>
      suppliers
          .where((s) => supplierNameKey(s.name) == supplierNameKey(name))
          .firstOrNull ??
      await saveSupplier(Supplier(id: newClientId(), name: name.trim()));

  Future<Product> saveProduct(
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  }) async {
    final stored = await _repository.saveProduct(
      _requireShop(),
      product,
      openingStock: openingStock,
      openingPacks: openingPacks,
    );
    await refresh();
    // The reloaded record carries the opening stock; the saved one still says 0 in stock.
    return products.where((p) => p.id == stored.id).firstOrNull ?? stored;
  }

  Future<List<ProductPriceChange>> priceHistory(String productId) =>
      _repository.priceHistory(_requireShop(), productId);

  Future<Map<String, List<ProductPriceChange>>> priceHistories() async {
    final result = <String, List<ProductPriceChange>>{};
    for (final product in products) {
      result[product.id] = await priceHistory(product.id);
    }
    return result;
  }

  Future<List<InventoryMovement>> inventoryMovements(String productId) =>
      _repository.inventoryMovements(_requireShop(), productId);

  Future<void> adjustStock(
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  }) async {
    await _repository.adjustStock(
      _requireShop(),
      productId,
      actualStock: actualStock,
      reason: reason,
      note: note,
    );
    await refresh();
  }

  Future<void> openPack(String productId, int packs, {String unit = ''}) async {
    await _repository.openPack(_requireShop(), productId, packs, unit: unit);
    await refresh();
  }

  Future<TransactionRecord> createTransaction(TransactionDraft draft) async {
    // Every entry route (manual, voice, invoice) ends here: never queue an entry the server will refuse.
    if (!can(
      draft.kind == TransactionKind.sale
          ? ShopPermission.sales
          : ShopPermission.purchases,
    )) {
      throw const ApiException('ERR-SEC-002', 403);
    }
    TransactionCalculator.validate(draft);
    final stored = await _repository.createTransaction(_requireShop(), draft);
    await refresh();
    return stored;
  }

  Future<void> cancelTransaction(
    String transactionId, {
    required String reason,
  }) async {
    await _repository.cancelTransaction(
      _requireShop(),
      transactionId,
      reason: reason,
    );
    await refresh();
  }

  Future<TransactionRecord> returnTransaction(
    String transactionId, {
    required Map<String, double> quantities,
    required int refundPaisa,
    required String paymentMethod,
    required String reason,
  }) async {
    // Same permission as cancelling: a return can hand cash back.
    if (!can(ShopPermission.corrections)) {
      throw const ApiException('ERR-SEC-002', 403);
    }
    final stored = await _repository.returnTransaction(
      _requireShop(),
      transactionId,
      quantities: quantities,
      refundPaisa: refundPaisa,
      paymentMethod: paymentMethod,
      reason: reason,
    );
    await refresh();
    return stored;
  }

  /// Quantity per product still returnable on [original]: bought minus active returns.
  Map<String, double> returnable(TransactionRecord original) {
    final left = <String, double>{};
    for (final item in original.items) {
      left[item.productId] = (left[item.productId] ?? 0) + item.quantity;
    }
    for (final t in transactions) {
      if (t.returnsId != original.id || t.isCancelled) continue;
      for (final item in t.items) {
        left[item.productId] = (left[item.productId] ?? 0) - item.quantity;
      }
    }
    return left;
  }

  Future<PaymentRecord> recordPayment({
    required PaymentDirection direction,
    required String partyId,
    required int amountPaisa,
    required String method,
    required String reference,
    required String note,
  }) async {
    final stored = await _repository.recordPayment(
      _requireShop(),
      direction: direction,
      partyId: partyId,
      amountPaisa: amountPaisa,
      method: method,
      reference: reference,
      note: note,
    );
    await refresh();
    return stored;
  }

  Future<void> adjustDue(
    String partyId, {
    required int deltaPaisa,
    required String reason,
    String partyType = 'customer',
  }) async {
    await _repository.adjustDue(
      _requireShop(),
      partyId,
      deltaPaisa: deltaPaisa,
      reason: reason,
      partyType: partyType,
    );
    await refresh();
  }

  Future<List<LedgerEntry>> ledger({
    required String partyType,
    required String partyId,
  }) => _repository.ledger(
    _requireShop(),
    partyType: partyType,
    partyId: partyId,
  );

  Future<void> refreshNotifications() async {
    final shopId = _requireShop();
    await _repository.refreshNotifications(shopId);
    notifications = await _repository.notifications(shopId);
    notifyListeners();
  }

  Future<void> markNotificationRead(String notificationId) async {
    final shopId = _requireShop();
    await _repository.markNotificationRead(shopId, notificationId);
    notifications = await _repository.notifications(shopId);
    notifyListeners();
  }

  Future<int> localStorageBytes() =>
      _repository.localStorageBytes(_requireShop());

  String _requireShop() =>
      _shopId ?? (throw StateError('Merchant data has not been loaded.'));

  Future<void> _reload() async {
    final shopId = _requireShop();
    customers = await _repository.customers(shopId);
    suppliers = await _repository.suppliers(shopId);
    products = await _repository.products(shopId);
    transactions = await _repository.transactions(shopId);
    payments = await _repository.payments(shopId);
    syncQueue = await _repository.pendingSyncItems(shopId);
    await _repository.refreshNotifications(shopId);
    notifications = await _repository.notifications(shopId);
  }
}
