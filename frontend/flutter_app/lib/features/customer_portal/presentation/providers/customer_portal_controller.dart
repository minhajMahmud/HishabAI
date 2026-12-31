import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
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
    } on ApiException catch (error) {
      errorId = error.errorId;
    } on Exception {
      errorId = 'ERR-SEC-005';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectShop(String shopId) async {
    if (shopId == selectedShopId) return;
    selectedShopId = shopId;
    summary = null;
    await load();
  }
}
