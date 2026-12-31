import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';

import '../../domain/entities/shop.dart';
import '../../domain/repositories/shop_repository.dart';

/// Current merchant's shop.
class ShopController extends ChangeNotifier {
  ShopController(this._repository);

  final ShopRepository _repository;

  /// For screens that manage shop data beyond the profile (staff).
  ShopRepository get repository => _repository;

  Shop? _shop;
  Shop? get shop => _shop;

  String? _loadedFor;

  /// True once [loadFor] finished for [userId]; until then the gate shows a loader.
  bool isLoadedFor(String userId) => _loadedFor == userId;

  /// Set when the shop could not be loaded (e.g. offline with a remote backend); the gate offers a retry.
  bool loadFailed = false;

  /// True right after this session created the shop; the gate shows the welcome screen until dismissed.
  bool showWelcome = false;

  /// Shop details typed on the registration form. Created for the new account once its shop lookup comes back
  /// empty; if that fails the gate shows the setup wizard as before.
  Shop Function(String ownerUserId)? pendingShop;

  void dismissWelcome() {
    showWelcome = false;
    notifyListeners();
  }

  Future<void> loadFor(String? userId) async {
    _shop = null;
    showWelcome = false;
    _loadedFor = null;
    loadFailed = false;
    notifyListeners();
    if (userId == null) return;
    try {
      _shop = await _repository.findByOwner(userId);
      final pending = pendingShop;
      pendingShop = null;
      if (_shop == null && pending != null) await save(pending(userId));
      _loadedFor = userId;
    } catch (_) {
      loadFailed = true;
    }
    notifyListeners();
  }

  /// Returns an SRS error ID on failure, null on success.
  /// The shop exists only once the server answered; nothing is assumed on failure.
  Future<String?> save(Shop shop) async {
    final creating = shop.id.isEmpty;
    try {
      _shop = await _repository.save(shop);
    } on ApiException catch (error) {
      // A create whose response was lost, or a second tap, already made the shop: reload it, never make two.
      if (!creating || error.errorId != 'ERR-SHOP-409') return error.errorId;
      try {
        _shop = await _repository.findByOwner(shop.ownerUserId);
      } catch (_) {
        return error.errorId;
      }
      if (_shop == null) return error.errorId;
    } catch (_) {
      return 'ERR-SEC-005';
    }
    if (creating) showWelcome = true;
    notifyListeners();
    return null;
  }
}
