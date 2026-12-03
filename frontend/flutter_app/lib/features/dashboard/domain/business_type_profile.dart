/// Dashboard shortcuts on the owner home screen.
enum QuickAction { sale, purchase, expense, customerDue, inventory }

/// Presentation-only dashboard priorities per shop business type (FR-SHOP-01 field).
/// Every type keeps every SRS feature; only order and emphasis change. Never use this for authorization.
class BusinessTypeProfile {
  const BusinessTypeProfile._(this.quickActions, {this.stockFirst = false});

  /// All [QuickAction] values, most-used first for this type.
  final List<QuickAction> quickActions;

  /// Show low-stock products above today's figures (stock-critical shops).
  final bool stockFirst;

  static const _general = BusinessTypeProfile._([
    QuickAction.sale,
    QuickAction.expense,
    QuickAction.customerDue,
    QuickAction.inventory,
    QuickAction.purchase,
  ]);

  static const _catalog = BusinessTypeProfile._([
    QuickAction.sale,
    QuickAction.inventory,
    QuickAction.purchase,
    QuickAction.customerDue,
    QuickAction.expense,
  ]);

  /// [type] is a backend business_type key (services/shops.py BUSINESS_TYPES); unknown keys get the general profile.
  static BusinessTypeProfile of(String type) => switch (type) {
    'pharmacy' => const BusinessTypeProfile._([
      QuickAction.sale,
      QuickAction.inventory,
      QuickAction.purchase,
      QuickAction.customerDue,
      QuickAction.expense,
    ], stockFirst: true),
    'restaurant' => const BusinessTypeProfile._([
      QuickAction.sale,
      QuickAction.expense,
      QuickAction.purchase,
      QuickAction.customerDue,
      QuickAction.inventory,
    ]),
    'clothing' || 'electronics' || 'hardware' || 'stationery' => _catalog,
    _ => _general,
  };
}
