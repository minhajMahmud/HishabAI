import '../../../../shared/models/merchant_records.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.todaySalesPaisa,
    required this.todayExpensesPaisa,
    required this.cashReceivedTodayPaisa,
    required this.creditSalesTodayPaisa,
    required this.customerDuesPaisa,
    required this.cashBalancePaisa,
    required this.supplierOutstandingPaisa,
    required this.cashReceivedKnown,
    required this.cashBalanceKnown,
  });

  final int todaySalesPaisa;
  final int todayExpensesPaisa;
  final int cashReceivedTodayPaisa;
  final int creditSalesTodayPaisa;
  final int customerDuesPaisa;
  final int cashBalancePaisa;
  final int supplierOutstandingPaisa;
  final bool cashReceivedKnown;
  final bool cashBalanceKnown;
}

abstract final class DashboardCalculator {
  static DashboardSummary calculate({
    required List<TransactionRecord> transactions,
    required List<PaymentRecord> payments,
    required List<Customer> customers,
    required List<Supplier> suppliers,
    required int openingCashPaisa,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = start.add(const Duration(days: 1));
    final activeTransactions = transactions.where(
      (record) => !record.isCancelled,
    );
    var todaySales = 0;
    var todayExpenses = 0;
    var todayCashReceived = 0;
    var todayCreditSales = 0;
    var cashBalance = openingCashPaisa;
    var cashReceivedKnown = true;
    var cashBalanceKnown = true;

    for (final record in activeTransactions) {
      switch (record.kind) {
        case TransactionKind.sale:
          if (record.paymentMethod == 'UNKNOWN' && record.paidPaisa > 0) {
            cashBalanceKnown = false;
          } else if (record.paymentMethod == 'CASH') {
            cashBalance += record.paidPaisa;
          }
          if (!record.occurredAt.isBefore(start) &&
              record.occurredAt.isBefore(end)) {
            todaySales += record.totalPaisa;
            todayCreditSales += record.duePaisa;
            if (record.paymentMethod == 'UNKNOWN' && record.paidPaisa > 0) {
              cashReceivedKnown = false;
            } else if (record.paymentMethod == 'CASH') {
              todayCashReceived += record.paidPaisa;
            }
          }
        case TransactionKind.purchase:
          if (record.paymentMethod == 'UNKNOWN' && record.paidPaisa > 0) {
            cashBalanceKnown = false;
          } else if (record.paymentMethod == 'CASH') {
            cashBalance -= record.paidPaisa;
          }
        case TransactionKind.expense:
          if (record.paymentMethod == 'UNKNOWN' && record.paidPaisa > 0) {
            cashBalanceKnown = false;
          } else if (record.paymentMethod == 'CASH') {
            cashBalance -= record.paidPaisa;
          }
          if (!record.occurredAt.isBefore(start) &&
              record.occurredAt.isBefore(end)) {
            todayExpenses += record.totalPaisa;
          }
        // A sale refund is cash out and lowers today's sales; a supplier refund is cash in.
        case TransactionKind.saleReturn:
          if (record.paymentMethod == 'CASH') cashBalance -= record.paidPaisa;
          if (!record.occurredAt.isBefore(start) &&
              record.occurredAt.isBefore(end)) {
            todaySales -= record.totalPaisa;
          }
        case TransactionKind.purchaseReturn:
          if (record.paymentMethod == 'CASH') cashBalance += record.paidPaisa;
      }
    }

    for (final payment in payments) {
      if (payment.method != 'CASH') continue;
      if (payment.direction == PaymentDirection.customerReceipt) {
        cashBalance += payment.amountPaisa;
        if (!payment.occurredAt.isBefore(start) &&
            payment.occurredAt.isBefore(end)) {
          todayCashReceived += payment.amountPaisa;
        }
      } else {
        cashBalance -= payment.amountPaisa;
      }
    }

    return DashboardSummary(
      todaySalesPaisa: todaySales,
      todayExpensesPaisa: todayExpenses,
      cashReceivedTodayPaisa: todayCashReceived,
      creditSalesTodayPaisa: todayCreditSales,
      customerDuesPaisa: customers.fold(
        0,
        (total, customer) => total + customer.duePaisa,
      ),
      cashBalancePaisa: cashBalance,
      supplierOutstandingPaisa: suppliers.fold(
        0,
        (total, supplier) => total + supplier.outstandingPaisa,
      ),
      cashReceivedKnown: cashReceivedKnown,
      cashBalanceKnown: cashBalanceKnown,
    );
  }
}
