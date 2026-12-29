import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/role_navigation.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

/// Session state. Actions return an SRS error ID on failure, null on success.
class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;

  AppUser? _user;
  AppUser? get user => _user;

  /// Identifier from the forgot-password step, used by the reset step.
  String? resetIdentifier;

  /// True after an inactivity timeout signed the user out (NFR-04.4); cleared on login.
  bool sessionExpired = false;

  Future<String?> login(String identifier, String password) => _run(() async {
    _user = await _repository.login(identifier.trim(), password);
    sessionExpired = false;
  });

  Future<String?> reauthenticate(String password) async {
    final user = _user;
    if (user == null) return 'ERR-AUTH-012';
    try {
      final verified = await _repository.login(user.mobile, password);
      return verified.id == user.id ? null : 'ERR-AUTH-012';
    } on AuthFailure catch (failure) {
      return failure.errorId;
    }
  }

  Future<String?> register({
    required String fullName,
    required String mobile,
    String? email,
    required String password,
    AppRole role = AppRole.shopOwner,
  }) => _run(
    () async => _user = await _repository.register(
      fullName: fullName,
      mobile: mobile,
      email: email,
      password: password,
      role: role,
    ),
  );

  Future<String?> acceptInvitation({
    required String mobile,
    required String code,
    required String password,
  }) => _run(
    () async => _user = await _repository.acceptInvitation(
      mobile: mobile,
      code: code,
      password: password,
    ),
  );

  Future<String?> requestPhoneVerification() =>
      _run(_repository.requestPhoneVerification);

  Future<String?> confirmPhoneVerification(String code) => _run(
    () async => _user = await _repository.confirmPhoneVerification(code),
  );

  Future<String?> requestPasswordReset(String identifier) => _run(() async {
    await _repository.requestPasswordReset(identifier.trim());
    resetIdentifier = identifier.trim();
  });

  Future<String?> resetPassword(String code, String newPassword) => _run(
    () => _repository.resetPassword(
      identifier: resetIdentifier ?? '',
      code: code.trim(),
      newPassword: newPassword,
    ),
  );

  /// True until [restore] finishes, so a reload shows a spinner instead of the login screen.
  bool restoring = false;

  Future<void> restore() async {
    restoring = true;
    notifyListeners();
    try {
      _user ??= await _repository.restore();
    } catch (_) {
      // No saved session: the user logs in as usual.
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _repository.logout();
    _user = null;
    notifyListeners();
  }

  /// Ends the session after inactivity; the user must log in again (NFR-04.4, AMB-17).
  Future<void> expireSession() async {
    if (_user == null) return;
    await logout();
    sessionExpired = true;
    notifyListeners();
  }

  Future<String?> _run(Future<void> Function() action) async {
    try {
      await action();
      notifyListeners();
      return null;
    } on AuthFailure catch (e) {
      return e.errorId;
    } catch (_) {
      return 'ERR-SEC-005';
    }
  }
}
