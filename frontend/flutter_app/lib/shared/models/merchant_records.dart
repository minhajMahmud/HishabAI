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
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final int duePaisa;
  final bool isActive;
}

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

  /// Group shown on stock and price screens: the base product, or the product itself.
  String get group => baseName.isEmpty ? name : baseName;

  /// Name inside its group: the variant, or the full name for a stand-alone product.
  String get variantLabel => variant.isEmpty ? name : variant;

  /// Same product with new prices; every other field, photo and variant data included, is kept.
  Product withPrices(int purchasePaisa, int sellingPaisa) => Product(
    id: id,
    name: name,
    category: category,
    unit: unit,
    purchasePricePaisa: purchasePaisa,
    sellingPricePaisa: sellingPaisa,
    minimumStock: minimumStock,
    stock: stock,
    isActive: isActive,
    createdAt: createdAt,
    supplierId: supplierId,
    imageId: imageId,
    image: image,
    baseName: baseName,
    variant: variant,
    brand: brand,
    packUnit: packUnit,
    packQuantity: packQuantity,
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
  });

  final double quantityChange;
  final String reason;
  final String note;
  final DateTime occurredAt;
}

class TransactionItemDraft {
  const TransactionItemDraft({
    required this.productId,
    required this.quantity,
    required this.unitPricePaisa,
    this.sellingPricePaisa,
  });

  final String productId;
  final double quantity;
  final int unitPricePaisa;
  final int? sellingPricePaisa;

  int get totalPaisa => (quantity * unitPricePaisa).round();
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
