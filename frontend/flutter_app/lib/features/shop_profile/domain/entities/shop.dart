import 'shop_member.dart';

/// Shop profile (Shop fields 2.1). Times are 24-hour "HH:mm". Logo upload deferred (needs an image picker).
class Shop {
  const Shop({
    this.id = '',
    required this.ownerUserId,
    this.shopName = '',
    this.ownerName = '',
    this.mobile = '',
    this.email,
    this.address = '',
    this.district,
    this.area,
    this.businessType,
    this.openingTime = '08:00',
    this.closingTime = '22:00',
    this.description,
    this.currency = 'BDT',
    this.openingCashPaisa = 0,
    this.booksClosedUntil,
    this.permissions = const {...ShopPermission.all},
  });

  /// Empty until saved.
  final String id;
  final String ownerUserId;
  final String shopName;
  final String ownerName;
  final String mobile;
  final String? email;
  final String address;
  final String? district;

  /// Upazila, thana or area.
  final String? area;
  final String? businessType;
  final String openingTime;
  final String closingTime;
  final String? description;
  final String currency;
  final int openingCashPaisa;

  /// Books closed up to and including this day (date only); null = open. Entries on or before it are refused.
  final DateTime? booksClosedUntil;

  /// The signed-in user's permissions in this shop (owner: all; worker: what the owner granted).
  final Set<String> permissions;

  /// Proposed seed list (GAP-05); labels in AppStrings.businessTypeLabel.
  static const businessTypes = [
    'grocery',
    'pharmacy',
    'clothing',
    'electronics',
    'hardware',
    'stationery',
    'restaurant',
    'other',
  ];
}
