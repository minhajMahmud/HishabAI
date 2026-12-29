import '../../../../shared/models/merchant_records.dart';

class ProfitLossSummary {
  const ProfitLossSummary({
    required this.revenuePaisa,
    required this.costOfGoodsSoldPaisa,
    required this.expensesPaisa,
    required this.costOfGoodsSoldComplete,
  });

  final int revenuePaisa;
  final int costOfGoodsSoldPaisa;
  final int expensesPaisa;
  final bool costOfGoodsSoldComplete;

  int? get grossProfitPaisa =>
      costOfGoodsSoldComplete ? revenuePaisa - costOfGoodsSoldPaisa : null;

  int? get netProfitPaisa {
    final gross = grossProfitPaisa;
    return gross == null ? null : gross - expensesPaisa;
  }
}

abstract final class ProfitLossCalculator {
  static ProfitLossSummary calculate({
    required List<TransactionRecord> transactions,
    required List<Product> products,
    required Map<String, List<ProductPriceChange>> priceHistory,
    required DateTime from,
    required DateTime through,
  }) {
    final start = DateTime(from.year, from.month, from.day);
    final endExclusive = DateTime(
      through.year,
      through.month,
      through.day,
    ).add(const Duration(days: 1));
    var revenue = 0;
    var cogs = 0;
    var expenses = 0;
    var costsComplete = true;
    final productById = {for (final product in products) product.id: product};
    final byId = {for (final t in transactions) t.id: t};

    for (final transaction in transactions) {
      if (transaction.isCancelled ||
          transaction.occurredAt.isBefore(start) ||
          !transaction.occurredAt.isBefore(endExclusive)) {
        continue;
      }
      switch (transaction.kind) {
        case TransactionKind.sale || TransactionKind.saleReturn:
          final sign = transaction.kind == TransactionKind.sale ? 1 : -1;
          // A returned item comes back at the cost it left with: the original sale's time.
          final soldAt =
              byId[transaction.returnsId]?.occurredAt ?? transaction.occurredAt;
          revenue += sign * transaction.totalPaisa;
          for (final item in transaction.items) {
            final price = _purchasePriceAt(
              priceHistory[item.productId] ?? const [],
              soldAt,
            );
            if (price == null || !productById.containsKey(item.productId)) {
              costsComplete = false;
            } else {
              cogs += sign * (item.quantity * price).round();
            }
          }
        case TransactionKind.expense:
          expenses += transaction.totalPaisa;
        case TransactionKind.purchase || TransactionKind.purchaseReturn:
          break;
      }
    }

    return ProfitLossSummary(
      revenuePaisa: revenue,
      costOfGoodsSoldPaisa: cogs,
      expensesPaisa: expenses,
      costOfGoodsSoldComplete: costsComplete,
    );
  }

  static int? _purchasePriceAt(
    List<ProductPriceChange> history,
    DateTime saleAt,
  ) {
    ProductPriceChange? latest;
    for (final change in history) {
      if (change.effectiveAt.isAfter(saleAt)) continue;
      if (latest == null || change.effectiveAt.isAfter(latest.effectiveAt)) {
        latest = change;
      }
    }
    return latest?.purchasePricePaisa;
  }
}
