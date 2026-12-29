import '../../../../core/routing/role_navigation.dart';
import '../entities/app_user.dart';

/// Thrown with an SRS error ID (e.g. ERR-AUTH-012).
class AuthFailure implements Exception {
  const AuthFailure(this.errorId);
  final String errorId;
}

/// Authentication contract (FR-AUTH-01..04). Mock now, API in P06.
abstract class AuthRepository {
  Future<AppUser> register({
    required String fullName,
    required String mobile,
    String? email,
    required String password,
    AppRole role = AppRole.shopOwner,
  });

  /// [identifier] is a mobile number or email.
  Future<AppUser> login(String identifier, String password);

  /// Worker sets their own password with the shop owner's one-time invitation code, and is signed in.
  /// Throws AuthFailure('ERR-INVITE-001') for a wrong or expired code.
  Future<AppUser> acceptInvitation({
    required String mobile,
    required String code,
    required String password,
  });

  Future<void> requestPasswordReset(String identifier);

  Future<void> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  });

  Future<void> logout();

  /// The session kept from before a reload or restart, or null (log in again).
  Future<AppUser?> restore();

  /// Customer portal: sends a code to the account's mobile number (SMS provider pending, Q-05).
  Future<void> requestPhoneVerification();

  /// Returns the account with `phoneVerified: true`; throws AuthFailure('ERR-PHONE-002') on a bad code.
  Future<AppUser> confirmPhoneVerification(String code);
}
