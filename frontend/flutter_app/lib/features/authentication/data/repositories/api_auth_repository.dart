import '../../../../core/routing/role_navigation.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

/// FR-AUTH-01..04 against the backend; server errors keep their SRS IDs.
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._client);

  final ApiClient _client;

  Future<T> _call<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (error) {
      throw AuthFailure(error.errorId);
    }
  }

  AppUser _open(dynamic session) {
    final map = (session as Map).cast<String, dynamic>();
    _client.setSession(map);
    return _user(map['user']);
  }

  AppUser _user(dynamic json) {
    final user = (json as Map).cast<String, dynamic>();
    return AppUser(
      id: user['id'] as String,
      fullName: user['full_name'] as String,
      mobile: user['mobile'] as String,
      email: user['email'] as String?,
      role: switch (user['role']) {
        'owner' => AppRole.shopOwner,
        'worker' => AppRole.worker,
        'customer' => AppRole.customer,
        'merchant' => AppRole.merchant,
        'admin' => AppRole.admin,
        _ => throw const AuthFailure('ERR-SEC-005'),
      },
      phoneVerified: user['phone_verified'] as bool? ?? false,
    );
  }

  @override
  Future<AppUser> register({
    required String fullName,
    required String mobile,
    String? email,
    required String password,
    AppRole role = AppRole.shopOwner,
  }) => _call(
    () async => _open(
      await _client.post('/auth/register', {
        'full_name': fullName.trim(),
        'mobile': mobile.trim(),
        'email': (email == null || email.trim().isEmpty) ? null : email.trim(),
        'password': password,
        // Workers and admins cannot self-register (server rejects them too).
        'role': switch (role) {
          AppRole.customer => 'customer',
          AppRole.merchant => 'merchant',
          _ => 'owner',
        },
      }),
    ),
  );

  @override
  Future<AppUser> login(String identifier, String password) => _call(
    () async => _open(
      await _client.post('/auth/login', {
        'identifier': identifier,
        'password': password,
      }),
    ),
  );

  @override
  Future<AppUser> acceptInvitation({
    required String mobile,
    required String code,
    required String password,
  }) => _call(
    () async => _open(
      await _client.post('/auth/invitations/accept', {
        'mobile': mobile.trim(),
        'code': code.trim(),
        'password': password,
      }),
    ),
  );

  @override
  Future<void> requestPasswordReset(String identifier) => _call(
    () => _client.post('/auth/password-reset/request', {
      'identifier': identifier,
    }),
  );

  @override
  Future<void> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) => _call(
    () => _client.post('/auth/password-reset/confirm', {
      'identifier': identifier,
      'code': code,
      'new_password': newPassword,
    }),
  );

  @override
  Future<AppUser?> restore() async {
    final session = await _client.resumeSession();
    return session == null ? null : _user(session['user']);
  }

  @override
  Future<void> logout() async {
    try {
      if (_client.hasSession) await _client.post('/auth/logout');
    } on ApiException {
      // Offline or already expired: the local session still ends.
    } finally {
      _client.clearSession();
    }
  }

  @override
  Future<void> requestPhoneVerification() =>
      _call(() => _client.post('/auth/phone-verification/request'));

  @override
  Future<AppUser> confirmPhoneVerification(String code) => _call(
    () async => _user(
      await _client.post('/auth/phone-verification/confirm', {'code': code}),
    ),
  );
}
