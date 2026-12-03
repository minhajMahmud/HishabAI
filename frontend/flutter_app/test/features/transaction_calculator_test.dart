import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/features/transactions/domain/usecases/transaction_calculator.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';

void main() {
  test('calculates credit due in integer paisa', () {
    const draft = TransactionDraft(
      kind: TransactionKind.sale,
      items: [
        TransactionItemDraft(
          productId: 'oil',
          quantity: 3,
          unitPricePaisa: 25000,
        ),
      ],
      paidPaisa: 40000,
      customerId: 'customer-1',
    );

    expect(TransactionCalculator.totalPaisa(draft), 75000);
    expect(TransactionCalculator.duePaisa(draft), 35000);
    expect(() => TransactionCalculator.validate(draft), returnsNormally);
  });

  test('rejects unpaid walk-in sales and paid amounts above total', () {
    const walkInDue = TransactionDraft(
      kind: TransactionKind.sale,
      items: [
        TransactionItemDraft(
          productId: 'oil',
          quantity: 1,
          unitPricePaisa: 10000,
        ),
      ],
      paidPaisa: 0,
    );
    const overpaid = TransactionDraft(
      kind: TransactionKind.sale,
      items: [
        TransactionItemDraft(
          productId: 'oil',
          quantity: 1,
          unitPricePaisa: 10000,
        ),
      ],
      paidPaisa: 10001,
      customerId: 'customer-1',
    );

    expect(
      () => TransactionCalculator.validate(walkInDue),
      throwsA(isA<TransactionValidationFailure>()),
    );
    expect(
      () => TransactionCalculator.validate(overpaid),
      throwsA(isA<TransactionValidationFailure>()),
    );
  });
}
