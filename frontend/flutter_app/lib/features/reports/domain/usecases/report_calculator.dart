import '../../../../core/utils/formatters.dart';
import '../../../../shared/models/merchant_records.dart';

enum ReportType {
  sales,
  expensesAndPurchases,
  inventory,
  customerDues,
  supplierOutstanding,
}

class ReportRow {
  const ReportRow({
    required this.title,
    required this.detail,
    this.amountPaisa,
    this.stock,
    this.stockStatus,
  });

  final String title;
  final String detail;
  final int? amountPaisa;
  final double? stock;
  final InventoryReportStatus? stockStatus;
}

enum InventoryReportStatus { low, dead, normal }

abstract final class ReportCalculator {
  static String? validateRange(DateTime? from, DateTime? through) {
    if (from == null) return 'ERR-REPORT-001';
    if (through == null) return 'ERR-REPORT-002';
    if (through.isBefore(DateTime(from.year, from.month, from.day))) {
      return 'ERR-REPORT-003';
    }
    return null;
  }

  static List<ReportRow> rows({
    required ReportType type,
    required DateTime from,
    required DateTime through,
    required List<TransactionRecord> transactions,
    required List<Product> products,
    required List<Customer> customers,
    required List<Supplier> suppliers,
    DateTime? now,
  }) {
    final start = DateTime(from.year, from.month, from.day);
    final endExclusive = DateTime(
      through.year,
      through.month,
      through.day,
    ).add(const Duration(days: 1));
    final periodTransactions = transactions.where(
      (transaction) =>
          !transaction.isCancelled &&
          !transaction.occurredAt.isBefore(start) &&
          transaction.occurredAt.isBefore(endExclusive),
    );

    switch (type) {
      case ReportType.sales:
        return periodTransactions
            .where(
              (transaction) => transaction.kind.base == TransactionKind.sale,
            )
            .map(
              (transaction) => ReportRow(
                title: transaction.partyName ?? '',
                detail: formatDateTime(transaction.occurredAt),
                // Returns count against the total, so the report shows net sales.
                amountPaisa: transaction.kind.isReturn
                    ? -transaction.totalPaisa
                    : transaction.totalPaisa,
              ),
            )
            .toList();
      case ReportType.expensesAndPurchases:
        return periodTransactions
            .where(
              (transaction) => transaction.kind.base != TransactionKind.sale,
            )
            .map(
              (transaction) => ReportRow(
                title: transaction.kind.name,
                detail: transaction.note.isEmpty
                    ? formatDateTime(transaction.occurredAt)
                    : transaction.note,
                amountPaisa: transaction.kind.isReturn
                    ? -transaction.totalPaisa
                    : transaction.totalPaisa,
              ),
            )
            .toList();
      case ReportType.inventory:
        final latestSaleByProduct = <String, DateTime>{};
        for (final transaction in transactions.where(
          (item) => !item.isCancelled && item.kind == TransactionKind.sale,
        )) {
          for (final item in transaction.items) {
            final latest = latestSaleByProduct[item.productId];
            if (latest == null || transaction.occurredAt.isAfter(latest)) {
              latestSaleByProduct[item.productId] = transaction.occurredAt;
            }
          }
        }
        final nowDate = now ?? DateTime.now();
        return products.where((product) => product.isActive).map((product) {
          final lastSale = latestSaleByProduct[product.id];
          final dead =
              product.stock > 0 &&
              (lastSale == null
                  ? nowDate.difference(product.createdAt ?? nowDate).inDays >=
                        21
                  : nowDate.difference(lastSale).inDays >= 21);
          final status = product.stock <= product.minimumStock
              ? InventoryReportStatus.low
              : dead
              ? InventoryReportStatus.dead
              : InventoryReportStatus.normal;
          return ReportRow(
            title: product.name,
            detail: product.category,
            stock: product.stock,
            stockStatus: status,
          );
        }).toList();
      case ReportType.customerDues:
        return customers
            .where((customer) => customer.duePaisa > 0)
            .map(
              (customer) => ReportRow(
                title: customer.name,
                detail: customer.phone,
                amountPaisa: customer.duePaisa,
              ),
            )
            .toList();
      case ReportType.supplierOutstanding:
        return suppliers
            .where((supplier) => supplier.outstandingPaisa > 0)
            .map(
              (supplier) => ReportRow(
                title: supplier.name,
                detail: supplier.phone,
                amountPaisa: supplier.outstandingPaisa,
              ),
            )
            .toList();
    }
  }

  /// Sales total per calendar day from [from] through [through], zero-filled; cancelled sales excluded.
  static List<(DateTime, int)> dailySales({
    required DateTime from,
    required DateTime through,
    required List<TransactionRecord> transactions,
  }) {
    final start = DateTime(from.year, from.month, from.day);
    final days = [
      for (
        var d = start;
        !d.isAfter(through);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
    final totals = {for (final d in days) d: 0};
    for (final t in transactions) {
      if (t.isCancelled || t.kind.base != TransactionKind.sale) continue;
      final local = t.occurredAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      final amount = t.kind.isReturn ? -t.totalPaisa : t.totalPaisa;
      if (totals.containsKey(day)) totals[day] = totals[day]! + amount;
    }
    return [for (final d in days) (d, totals[d]!)];
  }

  static int total(ReportType type, List<ReportRow> rows) {
    if (type == ReportType.inventory) return rows.length;
    return rows.fold(0, (sum, row) => sum + (row.amountPaisa ?? 0));
  }
}
