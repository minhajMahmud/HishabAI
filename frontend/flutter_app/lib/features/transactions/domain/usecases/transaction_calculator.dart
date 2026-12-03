import '../../../../shared/models/merchant_records.dart';

class TransactionValidationFailure implements Exception {
  const TransactionValidationFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract final class TransactionCalculator {
  static int totalPaisa(TransactionDraft draft) => draft.totalPaisa;

  static int duePaisa(TransactionDraft draft) {
    final total = totalPaisa(draft);
    if (draft.paidPaisa < 0 || draft.paidPaisa > total) {
      throw const TransactionValidationFailure(
        'Paid amount must be between zero and the total.',
      );
    }
    return total - draft.paidPaisa;
  }

  static void validate(TransactionDraft draft) {
    if (draft.kind == TransactionKind.expense) {
      if (draft.expenseAmountPaisa <= 0 ||
          draft.expenseCategory.trim().isEmpty) {
        throw const TransactionValidationFailure(
          'Enter an expense amount and category.',
        );
      }
      if (draft.duePaisa > 0) {
        throw const TransactionValidationFailure(
          'Expenses must be paid in full.',
        );
      }
    } else if (draft.items.isEmpty ||
        draft.items.any(
          (item) =>
              item.quantity <= 0 ||
              item.unitPricePaisa < 0 ||
              (item.sellingPricePaisa != null && item.sellingPricePaisa! <= 0),
        )) {
      throw const TransactionValidationFailure(
        'Add valid products and quantities.',
      );
    }

    duePaisa(draft);
    if (draft.kind == TransactionKind.purchase && draft.supplierId == null) {
      throw const TransactionValidationFailure(
        'Choose a supplier for a purchase.',
      );
    }
    if (draft.duePaisa > 0) {
      final hasParty = draft.kind == TransactionKind.sale
          ? draft.customerId != null
          : draft.kind == TransactionKind.purchase && draft.supplierId != null;
      if (!hasParty) {
        throw const TransactionValidationFailure(
          'Choose a customer or supplier for an unpaid balance.',
        );
      }
    }
  }
}
