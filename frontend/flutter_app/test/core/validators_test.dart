import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/utils/validators.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('full name accepts Bangla and English, rejects empty and digits', () {
    expect(Validators.fullName('মোঃ রহিম'), isNull);
    expect(Validators.fullName("Md. Rahim O'Neil-Khan"), isNull);
    expect(Validators.fullName('  '), 'ERR-AUTH-001');
    expect(Validators.fullName('Rahim123'), 'ERR-AUTH-002');
  });

  test('mobile follows ^01[3-9]\\d{8}\$', () {
    expect(Validators.mobile('01712345678'), isNull);
    expect(Validators.mobile(''), 'ERR-AUTH-003');
    expect(Validators.mobile('01212345678'), 'ERR-AUTH-004');
    expect(Validators.mobile('0171234567'), 'ERR-AUTH-004');
  });

  test('email optional but validated', () {
    expect(Validators.optionalEmail(''), isNull);
    expect(Validators.optionalEmail('rahim@gmail.com'), isNull);
    expect(Validators.optionalEmail('rahim@'), 'ERR-AUTH-006');
  });

  test('identifier accepts mobile or email', () {
    expect(Validators.identifier('01712345678'), isNull);
    expect(Validators.identifier('rahim@gmail.com'), isNull);
    expect(Validators.identifier(''), 'ERR-AUTH-003');
    expect(Validators.identifier('rahim'), 'ERR-AUTH-004');
  });

  test('password policy (SRS field table, AMB-06)', () {
    expect(Validators.password('Rahim@123'), isNull);
    expect(Validators.password(''), 'ERR-AUTH-008');
    expect(Validators.password('Ra@1'), 'ERR-AUTH-009');
    expect(Validators.password('rahim@123'), 'ERR-AUTH-010'); // no uppercase
    expect(Validators.password('Rahim1234'), 'ERR-AUTH-010'); // no special
    expect(
      Validators.password('Aa1@${'x' * 125}'),
      'ERR-AUTH-010',
    ); // 129 chars
    expect(Validators.confirmPassword('a', 'b'), 'ERR-AUTH-011');
  });

  test('shop fields', () {
    expect(Validators.shopName('রহিম জেনারেল স্টোর ২'), isNull);
    expect(Validators.shopName('Rahim General Store (Main)'), isNull);
    expect(Validators.shopName(''), 'ERR-SHOP-001');
    expect(Validators.shopName('Shop#1'), 'ERR-SHOP-002');
    expect(Validators.shopName('a' * 101), 'ERR-SHOP-003');
    expect(Validators.ownerName(''), 'ERR-SHOP-004');
    expect(Validators.shopMobile('123'), 'ERR-SHOP-005');
    expect(Validators.shopEmail('x@'), 'ERR-SHOP-006');
    expect(Validators.shopAddress(''), 'ERR-SHOP-007');
    expect(Validators.shopAddress('a' * 256), 'ERR-SHOP-008');
    expect(Validators.businessType(null), 'ERR-SHOP-009');
    expect(Validators.shopDescription('a' * 501), 'ERR-SHOP-015');
  });

  test('business hours: closing must be after opening', () {
    const open = TimeOfDay(hour: 8, minute: 0);
    expect(Validators.openingTime(null), 'ERR-SHOP-012');
    expect(Validators.closingTime(open, null), 'ERR-SHOP-013');
    expect(
      Validators.closingTime(open, const TimeOfDay(hour: 8, minute: 0)),
      'ERR-SHOP-014',
    );
    expect(
      Validators.closingTime(open, const TimeOfDay(hour: 7, minute: 59)),
      'ERR-SHOP-014',
    );
    expect(
      Validators.closingTime(open, const TimeOfDay(hour: 22, minute: 0)),
      isNull,
    );
  });
}
