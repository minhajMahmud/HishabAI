import '../../../../core/routing/role_navigation.dart';

/// Authenticated account (User Account fields 1.1) with its portal role.
class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.mobile,
    this.email,
    this.role = AppRole.shopOwner,
    this.phoneVerified = true,
  });

  final String id;
  final String fullName;
  final String mobile;
  final String? email;
  final AppRole role;

  /// Customer portal data is matched by mobile number, so it stays hidden until this is true.
  final bool phoneVerified;

  AppUser copyWith({bool? phoneVerified}) => AppUser(
    id: id,
    fullName: fullName,
    mobile: mobile,
    email: email,
    role: role,
    phoneVerified: phoneVerified ?? this.phoneVerified,
  );
}
