import '../../../core/network/api_client.dart';

/// Admin Portal data (srs_amendment_roles.md AR-ADM). Accounts and shop profiles only, never shop finances.

class AdminSummary {
  const AdminSummary({
    required this.usersTotal,
    required this.usersActive,
    required this.usersInactive,
    required this.owners,
    required this.workers,
    required this.customers,
    required this.shopsTotal,
    required this.shopsActive,
    required this.shopsSuspended,
    required this.newOwners30d,
    required this.shopsByMonth,
    this.usersByMonth = const [],
  });

  final int usersTotal;
  final int usersActive;
  final int usersInactive;
  final int owners;
  final int workers;
  final int customers;
  final int shopsTotal;
  final int shopsActive;
  final int shopsSuspended;
  final int newOwners30d;

  /// ("2026-12", count), oldest first.
  final List<(String, int)> shopsByMonth;
  final List<(String, int)> usersByMonth;

  static List<(String, int)> _months(Object? json) => [
    for (final e in ((json as List?) ?? const []).cast<Map>())
      (e['month'] as String, e['count'] as int),
  ];

  factory AdminSummary.fromJson(Map<String, dynamic> m) => AdminSummary(
    usersTotal: m['users_total'] as int,
    usersActive: m['users_active'] as int,
    usersInactive: m['users_inactive'] as int,
    owners: m['owners'] as int,
    workers: m['workers'] as int,
    customers: m['customers'] as int,
    shopsTotal: m['shops_total'] as int,
    shopsActive: m['shops_active'] as int,
    shopsSuspended: m['shops_suspended'] as int,
    newOwners30d: m['new_owners_30d'] as int,
    shopsByMonth: _months(m['shops_by_month']),
    usersByMonth: _months(m['users_by_month']),
  );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.fullName,
    required this.mobile,
    this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    this.lastLoginAt,
    this.shopName,
    this.shopRole,
  });

  final String id;
  final String fullName;
  final String mobile;
  final String? email;
  final String role;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? lastLoginAt;
  final String? shopName;
  final String? shopRole;

  factory AdminUser.fromJson(Map<String, dynamic> m) => AdminUser(
    id: m['id'] as String,
    fullName: m['full_name'] as String,
    mobile: m['mobile'] as String,
    email: m['email'] as String?,
    role: m['role'] as String,
    isActive: m['is_active'] as bool,
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
    lastLoginAt: m['last_login_at'] == null
        ? null
        : DateTime.parse(m['last_login_at'] as String).toLocal(),
    shopName: m['shop_name'] as String?,
    shopRole: m['shop_role'] as String?,
  );
}

class AdminShop {
  const AdminShop({
    required this.id,
    required this.shopName,
    required this.businessType,
    required this.mobile,
    required this.address,
    required this.isActive,
    required this.ownerName,
    required this.ownerMobile,
    required this.workerCount,
    required this.createdAt,
  });

  final String id;
  final String shopName;
  final String businessType;
  final String mobile;
  final String address;
  final bool isActive;
  final String ownerName;
  final String ownerMobile;
  final int workerCount;
  final DateTime createdAt;

  factory AdminShop.fromJson(Map<String, dynamic> m) => AdminShop(
    id: m['id'] as String,
    shopName: m['shop_name'] as String,
    businessType: m['business_type'] as String,
    mobile: m['mobile'] as String,
    address: m['address'] as String,
    isActive: m['status'] == 'active',
    ownerName: m['owner_name'] as String,
    ownerMobile: m['owner_mobile'] as String,
    workerCount: m['worker_count'] as int,
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
  );
}

class AdminAuditEntry {
  const AdminAuditEntry({
    required this.createdAt,
    required this.action,
    this.actorName,
    this.entityType,
    this.entityId,
    this.reason,
  });

  final DateTime createdAt;
  final String action;
  final String? actorName;
  final String? entityType;
  final String? entityId;
  final String? reason;

  factory AdminAuditEntry.fromJson(Map<String, dynamic> m) => AdminAuditEntry(
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
    action: m['action'] as String,
    actorName: m['actor_name'] as String?,
    entityType: m['entity_type'] as String?,
    entityId: m['entity_id'] as String?,
    reason: (m['details'] as Map?)?['reason'] as String?,
  );
}

/// One service from GET /admin/health: a live check made for that request, never an assumed status.
class ServiceHealth {
  const ServiceHealth({
    required this.name,
    required this.status,
    this.detail,
    this.lastSuccessAt,
  });

  final String name;

  /// ok / down (live probe) or available / unavailable (dependency present on the server).
  final String status;
  final String? detail;
  final DateTime? lastSuccessAt;

  bool get healthy => status == 'ok' || status == 'available';

  factory ServiceHealth.fromJson(Map<String, dynamic> m) => ServiceHealth(
    name: m['name'] as String,
    status: m['status'] as String,
    detail: m['detail'] as String?,
    lastSuccessAt: m['last_success_at'] == null
        ? null
        : DateTime.parse(m['last_success_at'] as String).toLocal(),
  );
}

class PlatformHealth {
  const PlatformHealth({required this.checkedAt, required this.services});

  final DateTime checkedAt;
  final List<ServiceHealth> services;

  factory PlatformHealth.fromJson(Map<String, dynamic> m) => PlatformHealth(
    checkedAt: DateTime.parse(m['checked_at'] as String).toLocal(),
    services: [
      for (final e in m['services'] as List)
        ServiceHealth.fromJson((e as Map).cast<String, dynamic>()),
    ],
  );
}

/// List filters shared by users and shops. [kind] is the account type (users) or business type (shops).
class AdminQuery {
  const AdminQuery({
    this.text = '',
    this.kind,
    this.active,
    this.from,
    this.to,
    this.offset = 0,
  });

  final String text;
  final String? kind;
  final bool? active;
  final DateTime? from;
  final DateTime? to;
  final int offset;
}

/// Server page size for admin lists (the API caps it at 200).
const adminPageSize = 50;

abstract class AdminRepository {
  Future<AdminSummary> summary();
  Future<List<AdminUser>> users([AdminQuery query = const AdminQuery()]);
  Future<List<AdminAuditEntry>> userActivity(String userId);
  Future<AdminUser> setUserActive(String userId, bool active, String reason);
  Future<List<AdminShop>> shops([AdminQuery query = const AdminQuery()]);
  Future<List<AdminAuditEntry>> shopActivity(String shopId);
  Future<AdminShop> setShopActive(String shopId, bool active, String reason);
  Future<List<AdminAuditEntry>> auditLog({int offset = 0});
  Future<PlatformHealth> health();
}

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this._client);

  final ApiClient _client;

  static List<T> _list<T>(dynamic json, T Function(Map<String, dynamic>) f) => [
    for (final m in json as List) f((m as Map).cast<String, dynamic>()),
  ];

  static Map<String, String> _query(Map<String, String?> values) => {
    for (final MapEntry(:key, :value) in values.entries)
      if (value != null && value.trim().isNotEmpty) key: value.trim(),
  };

  static String? _day(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Map<String, String> _common(AdminQuery q) => _query({
    'q': q.text,
    'registered_from': _day(q.from),
    'registered_to': _day(q.to),
    'limit': '$adminPageSize',
    'offset': '${q.offset}',
  });

  @override
  Future<AdminSummary> summary() async => AdminSummary.fromJson(
    ((await _client.get('/admin/summary')) as Map).cast<String, dynamic>(),
  );

  @override
  Future<List<AdminUser>> users([AdminQuery q = const AdminQuery()]) async =>
      _list(
        await _client.get(
          '/admin/users',
          query: {
            ..._common(q),
            ..._query({'role': q.kind, 'active': q.active?.toString()}),
          },
        ),
        AdminUser.fromJson,
      );

  @override
  Future<List<AdminAuditEntry>> userActivity(String userId) async => _list(
    await _client.get('/admin/users/$userId/activity'),
    AdminAuditEntry.fromJson,
  );

  @override
  Future<AdminUser> setUserActive(
    String userId,
    bool active,
    String reason,
  ) async => AdminUser.fromJson(
    ((await _client.post('/admin/users/$userId/status', {
              'active': active,
              'reason': reason,
            }))
            as Map)
        .cast<String, dynamic>(),
  );

  @override
  Future<List<AdminShop>> shops([AdminQuery q = const AdminQuery()]) async =>
      _list(
        await _client.get(
          '/admin/shops',
          query: {
            ..._common(q),
            ..._query({
              'business_type': q.kind,
              'status': switch (q.active) {
                true => 'active',
                false => 'suspended',
                null => null,
              },
            }),
          },
        ),
        AdminShop.fromJson,
      );

  @override
  Future<List<AdminAuditEntry>> shopActivity(String shopId) async => _list(
    await _client.get('/admin/shops/$shopId/activity'),
    AdminAuditEntry.fromJson,
  );

  @override
  Future<AdminShop> setShopActive(
    String shopId,
    bool active,
    String reason,
  ) async => AdminShop.fromJson(
    ((await _client.post('/admin/shops/$shopId/status', {
              'active': active,
              'reason': reason,
            }))
            as Map)
        .cast<String, dynamic>(),
  );

  @override
  Future<List<AdminAuditEntry>> auditLog({int offset = 0}) async => _list(
    await _client.get(
      '/admin/audit',
      query: {'limit': '$adminPageSize', 'offset': '$offset'},
    ),
    AdminAuditEntry.fromJson,
  );

  @override
  Future<PlatformHealth> health() async => PlatformHealth.fromJson(
    ((await _client.get('/admin/health')) as Map).cast<String, dynamic>(),
  );
}

/// No backend configured: the Admin Portal has nothing to manage and says so (never shows invented figures).
class UnavailableAdminRepository implements AdminRepository {
  const UnavailableAdminRepository();

  static Never _fail() => throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<AdminSummary> summary() async => _fail();
  @override
  Future<List<AdminUser>> users([
    AdminQuery query = const AdminQuery(),
  ]) async => _fail();
  @override
  Future<List<AdminAuditEntry>> userActivity(String userId) async => _fail();
  @override
  Future<AdminUser> setUserActive(
    String userId,
    bool active,
    String reason,
  ) async => _fail();
  @override
  Future<List<AdminShop>> shops([
    AdminQuery query = const AdminQuery(),
  ]) async => _fail();
  @override
  Future<List<AdminAuditEntry>> shopActivity(String shopId) async => _fail();
  @override
  Future<AdminShop> setShopActive(
    String shopId,
    bool active,
    String reason,
  ) async => _fail();
  @override
  Future<List<AdminAuditEntry>> auditLog({int offset = 0}) async => _fail();
  @override
  Future<PlatformHealth> health() async => _fail();
}
