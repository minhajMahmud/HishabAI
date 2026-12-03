import '../entities/shop.dart';
import '../entities/shop_member.dart';

/// Shop profile contract (FR-SHOP-01..02). Mock now, API in P06.
abstract class ShopRepository {
  Future<Shop?> findByOwner(String userId);

  /// Saves a new shop (empty id) or updates an existing one; returns the stored shop.
  Future<Shop> save(Shop shop);

  /// Workers of the owner's shop (owner only; the server enforces it).
  Future<List<ShopMember>> members();

  /// Invites a new worker (returns a one-time [ShopMember.inviteCode]) or links an existing unattached worker.
  Future<ShopMember> addMember({
    required String mobile,
    String? fullName,
    required Set<String> permissions,
    String? designation,
    String? employeeCode,
  });

  /// Changes a worker's permissions, designation or employee code, and/or turns their access off/on.
  /// A null argument leaves that value unchanged; an empty string clears it.
  Future<ShopMember> updateMember(
    String userId, {
    Set<String>? permissions,
    bool? active,
    String? designation,
    String? employeeCode,
  });

  /// Audited actions in the owner's shop, newest first; only [userId]'s when given, or only workers'
  /// (the owner's own left out) with [workersOnly].
  Future<List<MemberActivity>> activity({
    String? userId,
    bool workersOnly = false,
    int limit = 50,
  });

  /// New invitation code for a worker who has not accepted yet; the old code stops working.
  Future<ShopMember> renewInvite(String userId);

  Future<void> removeMember(String userId);
}
