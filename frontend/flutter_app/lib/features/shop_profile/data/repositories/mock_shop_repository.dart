import '../../../../core/network/api_client.dart';
import '../../domain/entities/shop.dart';
import '../../domain/entities/shop_member.dart';
import '../../domain/repositories/shop_repository.dart';

/// MOCK: in-memory shops until the backend exists (P06). One shop per owner (AMB-23).
class MockShopRepository implements ShopRepository {
  final _byOwner = <String, Shop>{};

  @override
  Future<Shop?> findByOwner(String userId) async => _byOwner[userId];

  @override
  Future<Shop> save(Shop shop) async {
    final existingId = _byOwner[shop.ownerUserId]?.id;
    final stored = Shop(
      id: existingId ?? 'shop-${_byOwner.length + 1}',
      ownerUserId: shop.ownerUserId,
      shopName: shop.shopName,
      ownerName: shop.ownerName,
      mobile: shop.mobile,
      email: shop.email,
      address: shop.address,
      district: shop.district,
      area: shop.area,
      businessType: shop.businessType,
      openingTime: shop.openingTime,
      closingTime: shop.closingTime,
      description: shop.description,
      currency: shop.currency,
      openingCashPaisa: shop.openingCashPaisa,
      booksClosedUntil: shop.booksClosedUntil,
    );
    _byOwner[shop.ownerUserId] = stored;
    return stored;
  }

  @override
  Future<List<ShopMember>> members() async => const [];

  /// Worker accounts exist only on the server; offline there is nobody to invite or change.
  @override
  Future<ShopMember> addMember({
    required String mobile,
    String? fullName,
    required Set<String> permissions,
    String? designation,
    String? employeeCode,
  }) async => throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<ShopMember> updateMember(
    String userId, {
    Set<String>? permissions,
    bool? active,
    String? designation,
    String? employeeCode,
  }) async => throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<List<MemberActivity>> activity({
    String? userId,
    bool workersOnly = false,
    int limit = 50,
  }) async => const [];

  @override
  Future<ShopMember> renewInvite(String userId) async =>
      throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<void> removeMember(String userId) async =>
      throw const ApiException('ERR-SYNC-002', 0);
}
