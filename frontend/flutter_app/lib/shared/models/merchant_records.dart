import 'dart:convert';
import 'dart:typed_data';

enum TransactionKind {
  sale,
  purchase,
  expense,
  saleReturn,
  purchaseReturn;

  bool get isReturn => this == saleReturn || this == purchaseReturn;

  /// The kind a return gives back (sale for saleReturn); other kinds are their own base.
  TransactionKind get base => switch (this) {
    saleReturn => sale,
    purchaseReturn => purchase,
    _ => this,
  };
}

enum PaymentDirection { customerReceipt, supplierPayment }

class Customer {
  const Customer({
    this.id = '',
    required this.name,
    this.phone = '',
    this.address = '',
    this.duePaisa = 0,
    this.isActive = true,
    this.accountName = '',
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final int duePaisa;
  final bool isActive;

  /// The customer's own verified account name; [name] is only what this shop saved them as.
  final String accountName;

  /// The account name wins; the shop's name shows as an alias via [alias].
  String get displayName => accountName.isEmpty ? name : accountName;

  /// The shop's own name, when it differs from the account name; else ''.
  String get alias =>
      accountName.isEmpty || accountName == name ? '' : name;
}

/// One supplier name per shop: case and extra spaces do not make a different name ("Karim  traders" = "Karim Traders").
String supplierNameKey(String name) =>
    name.trim().split(RegExp(r'\s+')).join(' ').toLowerCase();

class Supplier {
  const Supplier({
    this.id = '',
    required this.name,
    this.contactPerson = '',
    this.phone = '',
    this.email = '',
    this.address = '',
    this.outstandingPaisa = 0,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String contactPerson;
  final String phone;
  final String email;
  final String address;
  final int outstandingPaisa;
  final bool isActive;
}

/// One owner-defined unit of a product: 1 [name] = [factor] stock units (1 হালি = 4 পিস).
/// A selling/buying unit only: stock stays one number in the stock unit.
class ProductUnit {
  const ProductUnit({
    required this.name,
    required this.factor,
    this.nameBn = '',
    this.of = '',
    this.pricePaisa = 0,
    this.fractional = false,
    this.purchase = true,
    this.sale = true,
    this.active = true,
    this.sealed = false,
  });

  final String name;
  final String nameBn;
  final double factor;

  /// Shown only ("1 কার্টন = 12 ট্রে"); [factor] is the truth.
  final String of;

  /// Price of one, not tied to [factor] (৳58 a হালি while a পিস is ৳15); 0 = calculated.
  final int pricePaisa;
  final bool fractional;
  final bool purchase;
  final bool sale;
  final bool active;

  /// A closed package whose count is kept (বস্তা ২৫ কেজি): sold whole, opened, or broken for loose sales.
  final bool sealed;

  String label(bool bn) => bn && nameBn.isNotEmpty ? nameBn : name;
  bool named(String unit) {
    final u = unit.trim().toLowerCase();
    return u.isNotEmpty &&
        (u == name.toLowerCase() || u == nameBn.toLowerCase());
  }

  factory ProductUnit.fromJson(Map<String, dynamic> j) => ProductUnit(
    name: j['name'] as String? ?? '',
    nameBn: j['name_bn'] as String? ?? '',
    factor: double.tryParse('${j['factor']}') ?? 0,
    of: j['of'] as String? ?? '',
    pricePaisa: (j['price_paisa'] as num? ?? 0).toInt(),
    fractional: j['fractional'] == true,
    purchase: j['purchase'] != false,
    sale: j['sale'] != false,
    active: j['active'] != false,
    sealed: j['sealed'] == true,
  );

  Map<String, Object> toJson() => {
    'name': name,
    'name_bn': nameBn,
    'factor': factor,
    'of': of,
    'price_paisa': pricePaisa,
    'fractional': fractional,
    'purchase': purchase,
    'sale': sale,
    'active': active,
    'sealed': sealed,
  };
}

/// A product's own units and how they are used (backend schemas.business.UnitConfig).
class UnitConfig {
  const UnitConfig({
    this.units = const [],
    this.whole = false,
    this.displayUnit = '',
    this.defaultSaleUnit = '',
    this.defaultPurchaseUnit = '',
  });

  final List<ProductUnit> units;

  /// The stock unit sells only whole (no half egg).
  final bool whole;
  final String displayUnit;
  final String defaultSaleUnit;
  final String defaultPurchaseUnit;

  bool get isEmpty =>
      units.isEmpty &&
      !whole &&
      displayUnit.isEmpty &&
      defaultSaleUnit.isEmpty &&
      defaultPurchaseUnit.isEmpty;

  ProductUnit? unit(String name) {
    for (final u in units) {
      if (u.named(name)) return u;
    }
    return null;
  }

  factory UnitConfig.fromJson(Object? raw) {
    final j = raw is String
        ? (raw.isEmpty ? null : jsonDecode(raw))
        : raw;
    if (j is! Map) return const UnitConfig();
    return UnitConfig(
      units: [
        for (final u in (j['units'] as List? ?? const []))
          ProductUnit.fromJson((u as Map).cast<String, dynamic>()),
      ],
      whole: j['whole'] == true,
      displayUnit: j['display_unit'] as String? ?? '',
      defaultSaleUnit: j['default_sale_unit'] as String? ?? '',
      defaultPurchaseUnit: j['default_purchase_unit'] as String? ?? '',
    );
  }

  Map<String, Object> toJson() => {
    'units': [for (final u in units) u.toJson()],
    'whole': whole,
    'display_unit': displayUnit,
    'default_sale_unit': defaultSaleUnit,
    'default_purchase_unit': defaultPurchaseUnit,
  };
}

class Product {
  const Product({
    this.id = '',
    required this.name,
    required this.category,
    required this.unit,
    required this.purchasePricePaisa,
    required this.sellingPricePaisa,
    required this.minimumStock,
    this.stock = 0,
    this.isActive = true,
    this.createdAt,
    this.supplierId,
    this.imageId,
    this.image,
    this.baseName = '',
    this.variant = '',
    this.brand = '',
    this.packUnit = '',
    this.packQuantity = 0,
    this.packSellingPricePaisa = 0,
    this.sealedPacks = 0,
    this.unitConfig = const UnitConfig(),
    this.sealedUnits = const {},
  });

  final String id;
  final String name;
  final String category;
  final String unit;
  final int purchasePricePaisa;
  final int sellingPricePaisa;
  final double minimumStock;
  final double stock;
  final bool isActive;
  final DateTime? createdAt;

  /// Supplier this product is usually bought from.
  final String? supplierId;

  /// Changes with every new photo; [image] is null until that photo is on this device.
  final String? imageId;
  final Uint8List? image;

  /// "চাল" for the variant "মিনিকেট"; empty for a stand-alone product.
  final String baseName;
  final String variant;
  final String brand;

  /// Bought in packs: 1 [packUnit] (বস্তা) = [packQuantity] [unit] (25 কেজি). Empty = no pack.
  final String packUnit;
  final double packQuantity;

  bool get hasPack => packUnit.isNotEmpty && packQuantity > 0;

  /// Price of one whole pack when it is not [packQuantity] x [sellingPricePaisa]; 0 = no separate price.
  final int packSellingPricePaisa;

  /// Unopened packs on hand. They are part of [stock], not extra: the rest of [stock] is loose.
  final double sealedPacks;

  /// Not in a closed pack of any size.
  double get looseStock {
    final sizes = packSizes;
    var closed = hasPack ? sealedPacks * packQuantity : 0.0;
    sealedUnits.forEach((name, n) => closed += n * (sizes[name] ?? 0));
    return stock - closed;
  }

  /// Owner-defined units (হালি, ডজন, ট্রে ...).
  final UnitConfig unitConfig;

  /// Closed packs per owner pack size on hand: {"Sack 25": 4, "Sack 10": 2}.
  final Map<String, double> sealedUnits;

  /// Every pack whose closed count is kept, by name: the pack and the owner's sealed units.
  Map<String, double> get packSizes =>
      packSizesOf(packUnit, packQuantity, unitConfig);

  /// Group shown on stock and price screens: the base product, or the product itself.
  String get group => baseName.isEmpty ? name : baseName;

  /// Name inside its group: the variant, or the full name for a stand-alone product.
  String get variantLabel => variant.isEmpty ? name : variant;

  /// Same product with new prices; every other field, photo and variant data included, is kept.
  Product withPrices(int purchasePaisa, int sellingPaisa) =>
      _copy(purchasePaisa: purchasePaisa, sellingPaisa: sellingPaisa);

  /// Same product turned on or off for sale.
  Product withActive(bool active) => _copy(active: active);

  Product _copy({int? purchasePaisa, int? sellingPaisa, bool? active}) => Product(
    id: id,
    name: name,
    category: category,
    unit: unit,
    purchasePricePaisa: purchasePaisa ?? purchasePricePaisa,
    sellingPricePaisa: sellingPaisa ?? sellingPricePaisa,
    minimumStock: minimumStock,
    stock: stock,
    isActive: active ?? isActive,
    createdAt: createdAt,
    supplierId: supplierId,
    imageId: imageId,
    image: image,
    baseName: baseName,
    variant: variant,
    brand: brand,
    packUnit: packUnit,
    packQuantity: packQuantity,
    packSellingPricePaisa: packSellingPricePaisa,
    sealedPacks: sealedPacks,
    unitConfig: unitConfig,
    sealedUnits: sealedUnits,
  );
}

class ProductPriceChange {
  const ProductPriceChange({
    required this.purchasePricePaisa,
    required this.sellingPricePaisa,
    required this.effectiveAt,
  });

  final int purchasePricePaisa;
  final int sellingPricePaisa;
  final DateTime effectiveAt;
}

class InventoryMovement {
  const InventoryMovement({
    required this.quantityChange,
    required this.reason,
    required this.note,
    required this.occurredAt,
    this.packChange = 0,
    this.unitPacks = const {},
    this.enteredQuantity,
    this.enteredUnit = '',
    this.stockAfter,
  });

  final double quantityChange;
  final String reason;
  final String note;
  final DateTime occurredAt;

  /// Change in sealed packs (not stock): -1 when a pack is opened or sold as a pack.
  final double packChange;

  /// Same for the owner's pack sizes: {"Sack 25": -1}.
  final Map<String, double> unitPacks;

  /// As typed on the bill line ("1 বস্তা"); null when typed in the stock unit.
  final double? enteredQuantity;
  final String enteredUnit;

  /// Stock right after this movement (null when unknown).
  final double? stockAfter;
  double? get stockBefore =>
      stockAfter == null ? null : stockAfter! - quantityChange;
}

class TransactionItemDraft {
  const TransactionItemDraft({
    required this.productId,
    required this.quantity,
    required this.unitPricePaisa,
    this.sellingPricePaisa,
    this.enteredQuantity,
    this.enteredUnit = '',
    this.unitFactor,
    this.enteredPricePaisa,
  });

  final String productId;

  /// Always in the product's stock unit; [enteredQuantity] x [unitFactor] is what was typed.
  final double quantity;
  final int unitPricePaisa;
  final int? sellingPricePaisa;

  /// What was typed when not in the stock unit ("1 বস্তা", factor 25); kept so history shows it as typed.
  final double? enteredQuantity;
  final String enteredUnit;
  final double? unitFactor;

  /// Price of one typed unit (৳58 a হালি); when set the line is [enteredQuantity] x this (as the server).
  final int? enteredPricePaisa;

  int get totalPaisa => enteredPricePaisa != null && enteredQuantity != null
      ? (enteredQuantity! * enteredPricePaisa!).round()
      : (quantity * unitPricePaisa).round();
}

class TransactionDraft {
  const TransactionDraft({
    required this.kind,
    required this.items,
    required this.paidPaisa,
    this.paymentMethod = 'CASH',
    this.clientId = '',
    this.customerId,
    this.supplierId,
    this.expenseCategory = '',
    this.expenseAmountPaisa = 0,
    this.note = '',
    this.occurredAt,
    this.discountPaisa = 0,
    this.taxPaisa = 0,
    this.chargesPaisa = 0,
  });

  final TransactionKind kind;
  final List<TransactionItemDraft> items;

  /// Purchase memo adjustments: total = item lines - discount + tax (VAT) + charges. Stock moves by the items.
  final int discountPaisa;
  final int taxPaisa;
  final int chargesPaisa;
  final int paidPaisa;
  final String paymentMethod;
  final String clientId;
  final String? customerId;
  final String? supplierId;
  final String expenseCategory;
  final int expenseAmountPaisa;
  final String note;
  final DateTime? occurredAt;

  int get itemsTotalPaisa =>
      items.fold(0, (total, item) => total + item.totalPaisa);
  bool get hasAdjustments =>
      discountPaisa != 0 || taxPaisa != 0 || chargesPaisa != 0;
  int get totalPaisa => kind == TransactionKind.expense
      ? expenseAmountPaisa
      : itemsTotalPaisa - discountPaisa + taxPaisa + chargesPaisa;
  int get duePaisa => totalPaisa - paidPaisa;
}

class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.kind,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.duePaisa,
    required this.occurredAt,
    required this.syncStatus,
    required this.items,
    this.paymentMethod = 'CASH',
    this.partyId,
    this.partyName,
    this.note = '',
    this.isCancelled = false,
    this.returnsId,
  });

  final String id;
  final TransactionKind kind;
  final int totalPaisa;
  final int paidPaisa;
  final int duePaisa;
  final DateTime occurredAt;
  final String syncStatus;
  final List<TransactionItemDraft> items;
  final String paymentMethod;
  final String? partyId;
  final String? partyName;
  final String note;
  final bool isCancelled;

  /// Returns only: the sale or purchase this record gives back.
  final String? returnsId;
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.direction,
    required this.partyId,
    required this.partyName,
    required this.amountPaisa,
    required this.method,
    required this.occurredAt,
    required this.syncStatus,
    this.reference = '',
    this.note = '',
  });

  final String id;
  final PaymentDirection direction;
  final String partyId;
  final String partyName;
  final int amountPaisa;
  final String method;
  final DateTime occurredAt;
  final String syncStatus;
  final String reference;
  final String note;
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.description,
    required this.deltaPaisa,
    required this.balancePaisa,
    required this.occurredAt,
    required this.syncStatus,
  });

  final String id;
  final String description;
  final int deltaPaisa;
  final int balancePaisa;
  final DateTime occurredAt;
  final String syncStatus;
}

class PendingSyncItem {
  const PendingSyncItem({
    required this.id,
    required this.entityType,
    required this.createdAt,
    required this.status,
  });

  final String id;
  final String entityType;
  final DateTime createdAt;
  final String status;
}

enum MerchantNotificationType { lowStock, customerDue, supplierOutstanding }

class MerchantNotification {
  const MerchantNotification({
    required this.id,
    required this.type,
    required this.targetId,
    required this.targetName,
    required this.createdAt,
    this.readAt,
  });

  final String id;
  final MerchantNotificationType type;
  final String targetId;
  final String targetName;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;
}

/// Pack name -> count (or change). The product's own pack is under its [Product.packUnit].
typedef Packs = Map<String, double>;

Packs packSizesOf(String packUnit, double packQuantity, UnitConfig config) => {
  if (packUnit.isNotEmpty && packQuantity > 0) packUnit: packQuantity,
  for (final u in config.units)
    if (u.sealed && u.factor > 0) u.name: u.factor,
};

/// The pack a typed unit names (by name or Bangla name), when its count is kept; null otherwise.
String? packNameFor(
  String packUnit,
  Packs sizes,
  UnitConfig config,
  String unit,
) {
  final key = unit.trim().toLowerCase();
  if (key.isEmpty) return null;
  if (packUnit.isNotEmpty &&
      key == packUnit.toLowerCase() &&
      sizes.containsKey(packUnit)) {
    return packUnit;
  }
  final own = config.unit(unit);
  return own != null && own.sealed ? own.name : null;
}

/// Closed packs that can really be there: together never more than the stock; bigger kept first
/// (server: inventory.on_hand_packs).
Packs onHandPacksFor(Packs sizes, double stock, Packs counts) {
  var left = stock;
  final result = <String, double>{};
  for (final e in sizes.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value))) {
    final fit = (left / e.value + 1e-9).floorToDouble();
    final have = counts[e.key] ?? 0;
    final n = have < fit ? have : fit;
    if (n > 0) {
      result[e.key] = n;
      left -= n * e.value;
    }
  }
  return result;
}

/// Closed-pack changes for a stock change (server: inventory.pack_plan). In: packs typed as packs stay
/// closed. Out: packs typed as packs leave closed, the rest comes from loose, and when loose runs short
/// whole packs are opened, smallest first.
Packs packPlanFor(
  Packs sizes,
  double stock,
  Packs counts,
  double change, {
  Packs typed = const {},
}) {
  final whole = {
    for (final e in typed.entries)
      if (sizes.containsKey(e.key)) e.key: (e.value + 1e-9).floorToDouble(),
  };
  if (change > 0) return {...whole}..removeWhere((_, v) => v == 0);
  final closed = onHandPacksFor(sizes, stock, counts);
  final plan = {
    for (final e in whole.entries)
      e.key: -(e.value < (closed[e.key] ?? 0) ? e.value : closed[e.key] ?? 0),
  };
  var need = -change;
  plan.forEach((k, n) => need += n * sizes[k]!);
  var loose = stock;
  closed.forEach((k, n) => loose -= n * sizes[k]!);
  for (final e in sizes.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value))) {
    while (need > loose + 1e-9 &&
        (closed[e.key] ?? 0) + (plan[e.key] ?? 0) > 0) {
      plan[e.key] = (plan[e.key] ?? 0) - 1;
      loose += e.value;
    }
  }
  return plan..removeWhere((_, v) => v == 0);
}
