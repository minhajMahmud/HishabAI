import '../models/merchant_records.dart';

abstract final class MerchantNotificationGenerator {
  static List<MerchantNotification> generate({
    required List<Product> products,
    required List<Customer> customers,
    required List<Supplier> suppliers,
    DateTime? now,
  }) {
    final createdAt = now ?? DateTime.now();
    return [
      for (final product in products)
        if (product.isActive && product.stock <= product.minimumStock)
          MerchantNotification(
            id: 'lowStock:${product.id}',
            type: MerchantNotificationType.lowStock,
            targetId: product.id,
            targetName: product.name,
            createdAt: createdAt,
          ),
      for (final customer in customers)
        if (customer.isActive && customer.duePaisa > 0)
          MerchantNotification(
            id: 'customerDue:${customer.id}',
            type: MerchantNotificationType.customerDue,
            targetId: customer.id,
            targetName: customer.name,
            createdAt: createdAt,
          ),
      for (final supplier in suppliers)
        if (supplier.isActive && supplier.outstandingPaisa > 0)
          MerchantNotification(
            id: 'supplierOutstanding:${supplier.id}',
            type: MerchantNotificationType.supplierOutstanding,
            targetId: supplier.id,
            targetName: supplier.name,
            createdAt: createdAt,
          ),
    ];
  }
}
