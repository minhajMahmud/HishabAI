import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/features/dashboard/domain/business_type_profile.dart';
import 'package:hishab_ai/features/finance/domain/usecases/dashboard_calculator.dart';
import 'package:hishab_ai/features/finance/domain/usecases/profit_loss_calculator.dart';
import 'package:hishab_ai/features/reports/domain/usecases/report_calculator.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:hishab_ai/shared/services/merchant_notification_generator.dart';

void main() {
  final today = DateTime(2026, 12, 2, 12);

  test(
    'dashboard totals use payment methods and exclude cancelled records',
    () {
      final summary = DashboardCalculator.calculate(
        now: today,
        openingCashPaisa: 10000,
        transactions: [
          _transaction(
            id: 'sale',
            kind: TransactionKind.sale,
            total: 10000,
            paid: 4000,
            due: 6000,
            method: 'CASH',
            at: today,
          ),
          _transaction(
            id: 'purchase',
            kind: TransactionKind.purchase,
            total: 3000,
            paid: 1000,
            due: 2000,
            method: 'CASH',
            at: today,
          ),
          _transaction(
            id: 'expense',
            kind: TransactionKind.expense,
            total: 500,
            paid: 500,
            due: 0,
            method: 'CASH',
            at: today,
          ),
          _transaction(
            id: 'cancelled',
            kind: TransactionKind.sale,
            total: 5000,
            paid: 5000,
            due: 0,
            method: 'CASH',
            at: today,
            cancelled: true,
          ),
        ],
        payments: [
          _payment(
            direction: PaymentDirection.customerReceipt,
            amount: 500,
            method: 'CASH',
            at: today,
          ),
          _payment(
            direction: PaymentDirection.supplierPayment,
            amount: 200,
            method: 'CASH',
            at: today,
          ),
        ],
        customers: const [Customer(name: 'Nadia', duePaisa: 6000)],
        suppliers: const [Supplier(name: 'Wholesaler', outstandingPaisa: 2000)],
      );

      expect(summary.todaySalesPaisa, 10000);
      expect(summary.todayExpensesPaisa, 500);
      expect(summary.cashReceivedTodayPaisa, 4500);
      expect(summary.creditSalesTodayPaisa, 6000);
      expect(summary.customerDuesPaisa, 6000);
      expect(summary.supplierOutstandingPaisa, 2000);
      expect(summary.cashBalancePaisa, 12800);
      expect(summary.cashBalanceKnown, isTrue);
    },
  );

  test('legacy unknown payment methods make cash figures unavailable', () {
    final summary = DashboardCalculator.calculate(
      now: today,
      openingCashPaisa: 0,
      transactions: [
        _transaction(
          id: 'legacy',
          kind: TransactionKind.sale,
          total: 1000,
          paid: 500,
          due: 500,
          method: 'UNKNOWN',
          at: today,
        ),
      ],
      payments: const [],
      customers: const [],
      suppliers: const [],
    );

    expect(summary.cashReceivedKnown, isFalse);
    expect(summary.cashBalanceKnown, isFalse);
  });

  test('cash balance subtracts only the amount paid for an expense', () {
    final summary = DashboardCalculator.calculate(
      now: today,
      openingCashPaisa: 10000,
      transactions: [
        _transaction(
          id: 'partial-expense',
          kind: TransactionKind.expense,
          total: 5000,
          paid: 2000,
          due: 3000,
          method: 'CASH',
          at: today,
        ),
      ],
      payments: const [],
      customers: const [],
      suppliers: const [],
    );

    expect(summary.cashBalancePaisa, 8000);
    expect(summary.todayExpensesPaisa, 5000);
  });

  test('P&L uses the most recent purchase price effective at sale time', () {
    final summary = ProfitLossCalculator.calculate(
      transactions: [
        _transaction(
          id: 'sale',
          kind: TransactionKind.sale,
          total: 2000,
          paid: 2000,
          due: 0,
          method: 'CASH',
          at: today,
          items: const [
            TransactionItemDraft(
              productId: 'rice',
              quantity: 2,
              unitPricePaisa: 1000,
            ),
          ],
        ),
        _transaction(
          id: 'expense',
          kind: TransactionKind.expense,
          total: 300,
          paid: 300,
          due: 0,
          method: 'CASH',
          at: today,
        ),
      ],
      products: const [
        Product(
          id: 'rice',
          name: 'Rice',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 900,
          sellingPricePaisa: 1000,
          minimumStock: 1,
        ),
      ],
      priceHistory: {
        'rice': [
          ProductPriceChange(
            purchasePricePaisa: 800,
            sellingPricePaisa: 1000,
            effectiveAt: today.add(const Duration(days: 1)),
          ),
          ProductPriceChange(
            purchasePricePaisa: 600,
            sellingPricePaisa: 900,
            effectiveAt: today.subtract(const Duration(days: 10)),
          ),
        ],
      },
      from: today,
      through: today,
    );

    expect(summary.revenuePaisa, 2000);
    expect(summary.costOfGoodsSoldPaisa, 1200);
    expect(summary.expensesPaisa, 300);
    expect(summary.grossProfitPaisa, 800);
    expect(summary.netProfitPaisa, 500);
  });

  test('report date range validation uses the SRS error identifiers', () {
    expect(ReportCalculator.validateRange(null, today), 'ERR-REPORT-001');
    expect(ReportCalculator.validateRange(today, null), 'ERR-REPORT-002');
    expect(
      ReportCalculator.validateRange(
        today,
        today.subtract(const Duration(days: 1)),
      ),
      'ERR-REPORT-003',
    );
    expect(ReportCalculator.validateRange(today, today), isNull);
  });

  test('low-stock reminder includes stock exactly at the minimum', () {
    final notifications = MerchantNotificationGenerator.generate(
      now: today,
      products: const [
        Product(
          id: 'low',
          name: 'Low',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 10,
          sellingPricePaisa: 20,
          minimumStock: 2,
          stock: 2,
        ),
        Product(
          id: 'normal',
          name: 'Normal',
          category: 'Grocery',
          unit: 'kg',
          purchasePricePaisa: 10,
          sellingPricePaisa: 20,
          minimumStock: 2,
          stock: 3,
        ),
      ],
      customers: const [
        Customer(id: 'due', name: 'Due customer', duePaisa: 1),
        Customer(id: 'paid', name: 'Paid customer'),
      ],
      suppliers: const [
        Supplier(id: 'outstanding', name: 'Supplier', outstandingPaisa: 1),
      ],
    );

    expect(
      notifications.map((item) => item.id),
      containsAll([
        'lowStock:low',
        'customerDue:due',
        'supplierOutstanding:outstanding',
      ]),
    );
    expect(notifications, hasLength(3));
  });

  test(
    'daily sales are zero-filled per day and skip cancelled and non-sales',
    () {
      final days = ReportCalculator.dailySales(
        from: DateTime(2026, 12, 1),
        through: DateTime(2026, 12, 3),
        transactions: [
          _transaction(
            id: 'a',
            kind: TransactionKind.sale,
            total: 500,
            paid: 500,
            due: 0,
            method: 'CASH',
            at: DateTime(2026, 12, 1, 9),
          ),
          _transaction(
            id: 'b',
            kind: TransactionKind.sale,
            total: 300,
            paid: 0,
            due: 300,
            method: 'CASH',
            at: DateTime(2026, 12, 1, 18),
          ),
          _transaction(
            id: 'c',
            kind: TransactionKind.sale,
            total: 999,
            paid: 999,
            due: 0,
            method: 'CASH',
            at: DateTime(2026, 12, 3),
            cancelled: true,
          ),
          _transaction(
            id: 'd',
            kind: TransactionKind.expense,
            total: 700,
            paid: 700,
            due: 0,
            method: 'CASH',
            at: DateTime(2026, 12, 3),
          ),
          _transaction(
            id: 'e',
            kind: TransactionKind.sale,
            total: 100,
            paid: 100,
            due: 0,
            method: 'CASH',
            at: DateTime(2026, 12, 4),
          ),
        ],
      );
      expect(days.map((d) => d.$2), [800, 0, 0]);
      expect(days.map((d) => d.$1.day), [1, 2, 3]);
    },
  );

  test('every business type keeps every quick action; only order changes', () {
    for (final type in [
      'grocery',
      'pharmacy',
      'clothing',
      'electronics',
      'hardware',
      'stationery',
      'restaurant',
      'other',
      'unknown',
    ]) {
      final profile = BusinessTypeProfile.of(type);
      expect(
        profile.quickActions.toSet(),
        QuickAction.values.toSet(),
        reason: type,
      );
      expect(profile.quickActions.first, QuickAction.sale, reason: type);
    }
    expect(BusinessTypeProfile.of('pharmacy').stockFirst, isTrue);
    expect(
      BusinessTypeProfile.of('pharmacy').quickActions[1],
      QuickAction.inventory,
    );
    expect(BusinessTypeProfile.of('grocery').stockFirst, isFalse);
  });
}

TransactionRecord _transaction({
  required String id,
  required TransactionKind kind,
  required int total,
  required int paid,
  required int due,
  required String method,
  required DateTime at,
  bool cancelled = false,
  List<TransactionItemDraft> items = const [],
}) => TransactionRecord(
  id: id,
  kind: kind,
  totalPaisa: total,
  paidPaisa: paid,
  duePaisa: due,
  occurredAt: at,
  syncStatus: 'SYNCED',
  items: items,
  paymentMethod: method,
  isCancelled: cancelled,
);

PaymentRecord _payment({
  required PaymentDirection direction,
  required int amount,
  required String method,
  required DateTime at,
}) => PaymentRecord(
  id: direction.name,
  direction: direction,
  partyId: 'party',
  partyName: 'Party',
  amountPaisa: amount,
  method: method,
  occurredAt: at,
  syncStatus: 'SYNCED',
);
