import '../../../../core/routing/role_navigation.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

/// MOCK: in-memory accounts for UI development until the backend exists (P06). Not for production.
// shortcut: passwords held in plain memory and lost on restart; real hashing and storage are server-side in P06.
class MockAuthRepository implements AuthRepository {
  /// Fixed verification code accepted by the mock password reset.
  static const resetCode = '123456';

  final _accounts = <({AppUser user, String password})>[];

  int _indexOf(String identifier) {
    final id = identifier.trim().toLowerCase();
    return _accounts.indexWhere(
      (a) => a.user.mobile == id || a.user.email == id,
    );
  }

  @override
  Future<AppUser> register({
    required String fullName,
    required String mobile,
    String? email,
    required String password,
    AppRole role = AppRole.shopOwner,
  }) async {
    final normalizedEmail = (email == null || email.trim().isEmpty)
        ? null
        : email.trim().toLowerCase();
    if (_accounts.any((a) => a.user.mobile == mobile.trim())) {
      throw const AuthFailure('ERR-AUTH-005');
    }
    if (normalizedEmail != null &&
        _accounts.any((a) => a.user.email == normalizedEmail)) {
      throw const AuthFailure('ERR-AUTH-007');
    }
    final user = AppUser(
      id: 'user-${_accounts.length + 1}',
      fullName: fullName.trim(),
      mobile: mobile.trim(),
      email: normalizedEmail,
      role: role,
      phoneVerified: role != AppRole.customer,
    );
    _accounts.add((user: user, password: password));
    _current = _accounts.length - 1;
    return user;
  }

  @override
  Future<AppUser> login(String identifier, String password) async {
    final i = _indexOf(identifier);
    // One message for unknown account and wrong password, so login does not reveal which accounts exist.
    if (i < 0 || _accounts[i].password != password) {
      throw const AuthFailure('ERR-AUTH-012');
    }
    _current = i;
    return _accounts[i].user;
  }

  /// Invitations are created by the server (owner's worker management), so the offline demo has none.
  @override
  Future<AppUser> acceptInvitation({
    required String mobile,
    required String code,
    required String password,
  }) async => throw const AuthFailure('ERR-SYNC-002');

  @override
  Future<void> requestPasswordReset(String identifier) async {
    if (_indexOf(identifier) < 0) throw const AuthFailure('ERR-AUTH-014');
  }

  @override
  Future<void> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    final i = _indexOf(identifier);
    if (i < 0 || code != resetCode) throw const AuthFailure('ERR-AUTH-015');
    _accounts[i] = (user: _accounts[i].user, password: newPassword);
  }

  @override
  Future<void> logout() async => _current = null;

  @override
  Future<AppUser?> restore() async => null;

  int? _current;

  @override
  Future<void> requestPhoneVerification() async {
    if (_current == null) throw const AuthFailure('ERR-SEC-001');
  }

  @override
  Future<AppUser> confirmPhoneVerification(String code) async {
    final i = _current;
    if (i == null) throw const AuthFailure('ERR-SEC-001');
    if (code.trim() != resetCode) throw const AuthFailure('ERR-PHONE-002');
    final user = _accounts[i].user.copyWith(phoneVerified: true);
    _accounts[i] = (user: user, password: _accounts[i].password);
    return user;
  }
}
