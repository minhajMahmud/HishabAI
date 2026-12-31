import '../../../../core/network/api_client.dart';
import '../../domain/entities/shop.dart';
import '../../domain/entities/shop_member.dart';
import '../../domain/repositories/shop_repository.dart';

/// FR-SHOP-01..02 against the backend. The server resolves the shop from the session, not from userId.
class ApiShopRepository implements ShopRepository {
  ApiShopRepository(this._client);

  final ApiClient _client;

  Shop _fromJson(dynamic json) {
    final m = (json as Map).cast<String, dynamic>();
    return Shop(
      id: m['id'] as String,
      ownerUserId: m['owner_user_id'] as String,
      shopName: m['shop_name'] as String,
      ownerName: m['owner_name'] as String,
      mobile: m['mobile'] as String,
      email: m['email'] as String?,
      address: m['address'] as String,
      district: m['district'] as String?,
      area: m['area'] as String?,
      businessType: m['business_type'] as String?,
      openingTime: m['opening_time'] as String,
      closingTime: m['closing_time'] as String,
      description: m['description'] as String?,
      currency: m['currency'] as String,
      openingCashPaisa: m['opening_cash_paisa'] as int,
      booksClosedUntil: DateTime.tryParse(
        m['books_closed_until'] as String? ?? '',
      ),
      // Fail closed: no list means no worker permissions (the router gives an owner all of them).
      permissions: {...(m['permissions'] as List? ?? const []).cast<String>()},
    );
  }

  @override
  Future<Shop?> findByOwner(String userId) async {
    try {
      return _fromJson(await _client.get('/shop'));
    } on ApiException catch (error) {
      if (error.errorId == 'ERR-SHOP-404') return null;
      rethrow;
    }
  }

  @override
  Future<Shop> save(Shop shop) async {
    final body = {
      'shop_name': shop.shopName,
      'owner_name': shop.ownerName,
      'mobile': shop.mobile,
      'email': shop.email,
      'address': shop.address,
      'district': shop.district,
      'area': shop.area,
      'business_type': shop.businessType,
      'opening_time': shop.openingTime,
      'closing_time': shop.closingTime,
      'description': shop.description,
      'opening_cash_paisa': shop.openingCashPaisa,
      // A new shop is open; the server ignores it on create.
      if (shop.id.isNotEmpty)
        'books_closed_until': shop.booksClosedUntil
            ?.toIso8601String()
            .substring(0, 10),
    };
    return _fromJson(
      shop.id.isEmpty
          ? await _client.post('/shop', body)
          : await _client.put('/shop', body),
    );
  }

  static ShopMember _member(dynamic json) {
    final m = (json as Map).cast<String, dynamic>();
    return ShopMember(
      userId: m['user_id'] as String,
      fullName: m['full_name'] as String,
      mobile: m['mobile'] as String,
      status:
          MemberStatus.values.asNameMap()[m['status']] ?? MemberStatus.active,
      permissions: {...(m['permissions'] as List? ?? const []).cast<String>()},
      inviteCode: m['invite_code'] as String?,
      email: m['email'] as String?,
      designation: m['designation'] as String?,
      employeeCode: m['employee_code'] as String?,
      lastActiveAt: _time(m['last_active_at']),
    );
  }

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  @override
  Future<List<MemberActivity>> activity({
    String? userId,
    bool workersOnly = false,
    int limit = 50,
  }) async => [
    for (final row
        in await _client.get(
              '/shop/activity',
              query: {
                'limit': '$limit',
                'user_id': ?userId,
                if (workersOnly) 'workers_only': 'true',
              },
            )
            as List)
      if (row case final Map<String, dynamic> m)
        MemberActivity(
          id: m['id'] as String,
          userId: m['user_id'] as String?,
          actorName: m['actor_name'] as String?,
          action: m['action'] as String,
          entityType: m['entity_type'] as String,
          entityId: m['entity_id'] as String?,
          details: (m['details'] as Map?)?.cast<String, dynamic>() ?? const {},
          createdAt: _time(m['created_at']) ?? DateTime.now(),
        ),
  ];

  @override
  Future<List<ShopMember>> members() async => [
    for (final m in await _client.get('/shop/members') as List) _member(m),
  ];

  @override
  Future<ShopMember> addMember({
    required String mobile,
    String? fullName,
    required Set<String> permissions,
    String? designation,
    String? employeeCode,
  }) async => _member(
    await _client.post('/shop/members', {
      'mobile': mobile.trim(),
      'full_name': (fullName ?? '').trim().isEmpty ? null : fullName!.trim(),
      'permissions': [...permissions],
      'designation': ?designation?.trim(),
      'employee_code': ?employeeCode?.trim(),
    }),
  );

  @override
  Future<ShopMember> updateMember(
    String userId, {
    Set<String>? permissions,
    bool? active,
    String? designation,
    String? employeeCode,
  }) async => _member(
    await _client.patch('/shop/members/$userId', {
      if (permissions != null) 'permissions': [...permissions],
      'active': ?active,
      'designation': ?designation?.trim(),
      'employee_code': ?employeeCode?.trim(),
    }),
  );

  @override
  Future<ShopMember> renewInvite(String userId) async =>
      _member(await _client.post('/shop/members/$userId/invite'));

  @override
  Future<void> removeMember(String userId) =>
      _client.delete('/shop/members/$userId');
}
