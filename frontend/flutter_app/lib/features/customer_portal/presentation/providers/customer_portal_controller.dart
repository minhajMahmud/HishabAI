import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../direct_payments/data/direct_payment_models.dart';
import '../../data/models/portal_models.dart';
import '../../data/repositories/customer_portal_repository.dart';

/// Linked shops, the selected shop and its summary. Detail screens load their own lists.
class CustomerPortalController extends ChangeNotifier {
  CustomerPortalController(this.repository, {this.merchant = false});

  final CustomerPortalRepository repository;

  /// Merchant portal: balances are what each shop owes the merchant, not what the user owes.
  final bool merchant;

  List<LinkedShop> shops = const [];
  PortalSummary? summary;

  /// Due reminders from the shops, newest first; empty in the merchant portal.
  List<PortalReminder> reminders = const [];

  /// The customer's bKash/Nagad payment reports, newest first (customer portal only).
  List<PaymentRequestRecord> paymentRequests = const [];

  /// Latest bills from every linked shop (not only the selected one), newest first.
  List<PortalTransaction> recentPurchases = const [];
  String? selectedShopId;
  bool isLoading = false;

  /// SRS error ID of the last failure, or null.
  String? errorId;

  LinkedShop? get selectedShop =>
      shops.where((s) => s.shopId == selectedShopId).firstOrNull;

  Future<void> load() async {
    isLoading = true;
    errorId = null;
    notifyListeners();
    try {
      shops = await repository.shops();
      if (selectedShop == null) selectedShopId = shops.firstOrNull?.shopId;
      summary = selectedShopId == null
          ? null
          : await repository.summary(selectedShopId!);
      // Extra: a failure keeps the last list and must not hide the shops' figures.
      recentPurchases = await repository
          .allTransactions()
          .then((rows) => rows.take(5).toList())
          .catchError((Object _) => recentPurchases);
      if (!merchant) {
        // Reminders are extra: their failure must not hide the shop's figures.
        reminders = await repository.reminders().catchError(
          (Object _) => reminders,
        );
        paymentRequests = await repository.paymentRequests().catchError(
          (Object _) => paymentRequests,
        );
      }
    } on ApiException catch (error) {
      errorId = error.errorId;
    } on Exception {
      errorId = 'ERR-SEC-005';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> markReminderRead(PortalReminder reminder) async {
    try {
      await repository.markReminderRead(reminder.id);
    } on Exception {
      return; // stays unread; shown again next time
    }
    reminders = [
      for (final r in reminders)
        r.id == reminder.id
            ? PortalReminder(
                id: r.id,
                shopId: r.shopId,
                shopName: r.shopName,
                amountPaisa: r.amountPaisa,
                createdAt: r.createdAt,
                read: true,
                kind: r.kind,
              )
            : r,
    ];
    notifyListeners();
  }

  Future<void> selectShop(String shopId) async {
    if (shopId == selectedShopId) return;
    selectedShopId = shopId;
    summary = null;
    await load();
  }
}
