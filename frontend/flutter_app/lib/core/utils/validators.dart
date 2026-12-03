import 'package:material_ui/material_ui.dart';

/// Field validators. Each returns an SRS error ID (Error Message Mapping Matrix) or null.
/// Limits follow the SRS field tables (AMB-05/06/07).
abstract final class Validators {
  // SRS regex is ^[\p{L} .'-]{1,100}$; \p{M} added so Bangla vowel signs (e.g. "রহিম") pass.
  static final _name = RegExp(r"^[\p{L}\p{M} .'-]{1,100}$", unicode: true);
  static final _shopName = RegExp(
    r"^[\p{L}\p{M}\p{N} .,&'()/-]{1,100}$",
    unicode: true,
  );
  static final _mobile = RegExp(r'^01[3-9]\d{8}$');
  static final _email = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static bool isMobile(String v) => _mobile.hasMatch(v.trim());
  static bool isEmail(String v) {
    final t = v.trim();
    return t.length >= 5 && t.length <= 150 && _email.hasMatch(t);
  }

  static String? fullName(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-AUTH-001';
    return _name.hasMatch(t) ? null : 'ERR-AUTH-002';
  }

  static String? mobile(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-AUTH-003';
    return isMobile(t) ? null : 'ERR-AUTH-004';
  }

  static String? optionalEmail(String? v) {
    final t = v?.trim() ?? '';
    return t.isEmpty || isEmail(t) ? null : 'ERR-AUTH-006';
  }

  /// Login / reset identifier: mobile or email.
  static String? identifier(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-AUTH-003';
    return isMobile(t) || isEmail(t) ? null : 'ERR-AUTH-004';
  }

  /// 8–128 chars, at least one upper, lower, digit and special character.
  static String? password(String? v) {
    final p = v ?? '';
    if (p.isEmpty) return 'ERR-AUTH-008';
    if (p.length < 8) return 'ERR-AUTH-009';
    final ok =
        p.length <= 128 &&
        p.contains(RegExp('[A-Z]')) &&
        p.contains(RegExp('[a-z]')) &&
        p.contains(RegExp('[0-9]')) &&
        p.contains(RegExp('[^A-Za-z0-9]'));
    return ok ? null : 'ERR-AUTH-010';
  }

  static String? loginPassword(String? v) =>
      (v ?? '').isEmpty ? 'ERR-AUTH-008' : null;

  static String? confirmPassword(String? v, String original) =>
      v == original ? null : 'ERR-AUTH-011';

  static String? shopName(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-SHOP-001';
    if (t.length > 100) return 'ERR-SHOP-003';
    return _shopName.hasMatch(t) ? null : 'ERR-SHOP-002';
  }

  static String? ownerName(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-SHOP-004';
    return _name.hasMatch(t) ? null : 'ERR-AUTH-002';
  }

  static String? shopMobile(String? v) =>
      isMobile(v ?? '') ? null : 'ERR-SHOP-005';

  static String? shopEmail(String? v) {
    final t = v?.trim() ?? '';
    return t.isEmpty || isEmail(t) ? null : 'ERR-SHOP-006';
  }

  static String? shopAddress(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'ERR-SHOP-007';
    return t.length > 255 ? 'ERR-SHOP-008' : null;
  }

  /// Optional district or area; the server limits each to 60 characters.
  static String? shopLocation(String? v) =>
      (v?.trim().length ?? 0) > 60 ? 'ERR-SHOP-016' : null;

  static String? businessType(String? v) => v == null ? 'ERR-SHOP-009' : null;

  static String? openingTime(TimeOfDay? t) => t == null ? 'ERR-SHOP-012' : null;

  static String? closingTime(TimeOfDay? open, TimeOfDay? close) {
    if (close == null) return 'ERR-SHOP-013';
    if (open != null &&
        close.hour * 60 + close.minute <= open.hour * 60 + open.minute) {
      return 'ERR-SHOP-014';
    }
    return null;
  }

  static String? shopDescription(String? v) =>
      (v?.trim().length ?? 0) > 500 ? 'ERR-SHOP-015' : null;
}
