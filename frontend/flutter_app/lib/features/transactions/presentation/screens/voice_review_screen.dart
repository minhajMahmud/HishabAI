import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../transactions/domain/usecases/transaction_calculator.dart';
import '../providers/merchant_operations_controller.dart';
import 'manual_transaction_screen.dart';
import 'transaction_confirmation_screen.dart';
import '../../data/models/voice_transaction_response.dart';

/// SCR-AI-02 — FR-TRANS-01, FR-TRANS-06, RA-05. Review remains separate from transaction confirmation.
class VoiceReviewScreen extends StatefulWidget {
  const VoiceReviewScreen({
    super.key,
    required this.operations,
    required this.response,
  });

  final MerchantOperationsController operations;
  final VoiceTransactionResponse response;

  @override
  State<VoiceReviewScreen> createState() => _VoiceReviewScreenState();
}

class _VoiceReviewScreenState extends State<VoiceReviewScreen> {
  late final TextEditingController _quantity = TextEditingController(
    text: widget.response.quantity?.toString() ?? '',
  );
  late final TextEditingController _unitPrice = TextEditingController(
    text: widget.response.unitPricePaisa == null
        ? ''
        : (widget.response.unitPricePaisa! / 100).toStringAsFixed(2),
  );
  late final TextEditingController _paid = TextEditingController(
    text: widget.response.paidPaisa == null
        ? ''
        : (widget.response.paidPaisa! / 100).toStringAsFixed(2),
  );
  late TransactionKind _kind = widget.response.kind ?? TransactionKind.sale;
  late String? _customerId = _findCustomerId(widget.response.customerName);
  late String? _supplierId = _findSupplierId(widget.response.customerName);
  late String? _productId = _findProductId(widget.response.productName);
  String _paymentMethod = 'CASH';
  bool _lowConfidenceReviewed = false;
  // Stable per review so a retried save cannot create a second record.
  final _clientId = newClientId();

  @override
  void dispose() {
    _quantity.dispose();
    _unitPrice.dispose();
    _paid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final customers = widget.operations.customers
        .where((item) => item.isActive)
        .toList();
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive)
        .toList();
    final products = widget.operations.products
        .where((item) => item.isActive)
        .toList();
    final quantity = parseQuantity(_quantity.text);
    final unitPrice = parseMoneyPaisa(_unitPrice.text);
    final paid = parseMoneyPaisa(_paid.text);
    final total = quantity == null || unitPrice == null
        ? null
        : (quantity * unitPrice).round();
    final due = total == null || paid == null ? null : total - paid;
    final isPurchase = _kind == TransactionKind.purchase;
    final selectedPartyId = isPurchase ? _supplierId : _customerId;
    final hasParty =
        selectedPartyId != null &&
        (isPurchase
            ? suppliers.any((item) => item.id == selectedPartyId)
            : customers.any((item) => item.id == selectedPartyId));
    final needsParty = isPurchase || (due != null && due > 0);
    final validAmounts =
        quantity != null &&
        quantity > 0 &&
        unitPrice != null &&
        unitPrice > 0 &&
        paid != null &&
        total != null &&
        paid >= 0 &&
        paid <= total;
    final lowConfidence = widget.response.confidence < 0.7;
    final canContinue =
        validAmounts &&
        _productId != null &&
        products.any((item) => item.id == _productId) &&
        (!needsParty || hasParty) &&
        (!lowConfidence || _lowConfidenceReviewed);
    final missing = _missingField(s, quantity, unitPrice, paid);
    final unknownProduct = _productId == null;
    final unknownCustomer =
        !isPurchase &&
        (_customerId == null &&
            (widget.response.customerName != null || (due != null && due > 0)));

    return Scaffold(
      appBar: AppBar(title: Text(s.voiceReview)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MaterialBanner(
            content: Text(s.demoAiNotice),
            leading: const Icon(Icons.info_outline),
            actions: [const SizedBox.shrink()],
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.format_quote),
              title: Text(s.transcript),
              subtitle: Text(widget.response.transcript),
            ),
          ),
          ListTile(
            title: Text(s.confidence),
            trailing: Text('${(widget.response.confidence * 100).round()}%'),
          ),
          if (missing != null)
            _warning(context, '${s.clarifyMissing} $missing', 'ERR-VOICE-005'),
          if (lowConfidence) ...[
            _warning(context, s.error('ERR-VOICE-006'), 'ERR-VOICE-006'),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _lowConfidenceReviewed,
              onChanged: (value) =>
                  setState(() => _lowConfidenceReviewed = value ?? false),
              title: Text(s.lowConfidenceReview),
            ),
          ],
          if (unknownProduct)
            _warning(context, s.unknownProduct, 'ERR-VOICE-007'),
          if (unknownCustomer)
            _warning(context, s.unknownCustomer, 'ERR-VOICE-008'),
          DropdownButtonFormField<TransactionKind>(
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.transactionType),
            items: [
              DropdownMenuItem(
                value: TransactionKind.sale,
                child: Text(s.sale),
              ),
              DropdownMenuItem(
                value: TransactionKind.purchase,
                child: Text(s.purchase),
              ),
            ],
            onChanged: (value) => setState(() {
              _kind = value ?? TransactionKind.sale;
              _customerId = _findCustomerId(widget.response.customerName);
              _supplierId = _findSupplierId(widget.response.customerName);
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _productId,
            decoration: InputDecoration(labelText: s.productName),
            items: [
              for (final product in products)
                DropdownMenuItem(value: product.id, child: Text(product.name)),
            ],
            onChanged: (value) => setState(() => _productId = value),
          ),
          if (isPurchase)
            DropdownButtonFormField<String>(
              initialValue: _supplierId,
              decoration: InputDecoration(labelText: s.supplier),
              items: [
                for (final supplier in suppliers)
                  DropdownMenuItem(
                    value: supplier.id,
                    child: Text(supplier.name),
                  ),
              ],
              onChanged: (value) => setState(() => _supplierId = value),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _customerId,
              decoration: InputDecoration(labelText: s.customer),
              items: [
                for (final customer in customers)
                  DropdownMenuItem(
                    value: customer.id,
                    child: Text(customer.name),
                  ),
              ],
              onChanged: (value) => setState(() => _customerId = value),
            ),
          TextFormField(
            controller: _quantity,
            decoration: InputDecoration(labelText: s.quantity),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: _unitPrice,
            decoration: InputDecoration(
              labelText: isPurchase ? s.purchasePrice : s.sellingPrice,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (total != null)
            ListTile(title: Text(s.total), trailing: MoneyText(total)),
          TextFormField(
            controller: _paid,
            decoration: InputDecoration(labelText: s.paid),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (due != null && due >= 0)
            ListTile(title: Text(s.due), trailing: MoneyText(due)),
          DropdownButtonFormField<String>(
            initialValue: _paymentMethod,
            decoration: InputDecoration(labelText: s.paymentMethod),
            items: [
              DropdownMenuItem(value: 'CASH', child: Text(s.cash)),
              DropdownMenuItem(value: 'BANK', child: Text(s.bank)),
              DropdownMenuItem(
                value: 'MOBILE_BANKING',
                child: Text(s.mobileBanking),
              ),
              DropdownMenuItem(value: 'OTHER', child: Text(s.other)),
            ],
            onChanged: (value) =>
                setState(() => _paymentMethod = value ?? 'CASH'),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: s.continueLabel,
            onPressed: canContinue ? () => _continueToConfirmation() : null,
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.sayAgain),
          ),
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ManualTransactionScreen(
                  operations: widget.operations,
                  initialKind: _kind,
                  initialCustomerId: _kind == TransactionKind.sale
                      ? _customerId
                      : null,
                  initialSupplierId: _kind == TransactionKind.purchase
                      ? _supplierId
                      : null,
                  initialProductId: _productId,
                  initialQuantity: parseQuantity(_quantity.text),
                  initialUnitPricePaisa: parseMoneyPaisa(_unitPrice.text),
                  initialPaidPaisa: parseMoneyPaisa(_paid.text),
                  initialPaymentMethod: _paymentMethod,
                ),
              ),
            ),
            child: Text(s.enterManually),
          ),
        ],
      ),
    );
  }

  Widget _warning(BuildContext context, String message, String errorId) => Card(
    color: Theme.of(context).colorScheme.errorContainer,
    child: ListTile(
      leading: const Icon(Icons.warning_amber_outlined),
      title: Text(message),
      subtitle: Text(AppStrings.of(context).error(errorId)),
    ),
  );

  String? _missingField(
    AppStrings s,
    double? quantity,
    int? unitPrice,
    int? paid,
  ) {
    if (quantity == null || quantity <= 0) return s.quantity;
    if (unitPrice == null || unitPrice <= 0) {
      return _kind == TransactionKind.purchase
          ? s.purchasePrice
          : s.sellingPrice;
    }
    if (paid == null) return s.paid;
    return null;
  }

  String? _findCustomerId(String? name) {
    if (name == null) return null;
    return widget.operations.customers
        .where(
          (item) =>
              item.isActive && item.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull
        ?.id;
  }

  String? _findSupplierId(String? name) {
    if (name == null) return null;
    return widget.operations.suppliers
        .where(
          (item) =>
              item.isActive && item.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull
        ?.id;
  }

  String? _findProductId(String? name) {
    if (name == null) return null;
    return widget.operations.products
        .where(
          (item) =>
              item.isActive && item.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull
        ?.id;
  }

  void _continueToConfirmation() {
    final quantity = parseQuantity(_quantity.text)!;
    final unitPrice = parseMoneyPaisa(_unitPrice.text)!;
    final paid = parseMoneyPaisa(_paid.text)!;
    final draft = TransactionDraft(
      clientId: _clientId,
      kind: _kind,
      items: [
        TransactionItemDraft(
          productId: _productId!,
          quantity: quantity,
          unitPricePaisa: unitPrice,
        ),
      ],
      paidPaisa: paid,
      paymentMethod: _paymentMethod,
      customerId: _kind == TransactionKind.sale ? _customerId : null,
      supplierId: _kind == TransactionKind.purchase ? _supplierId : null,
      occurredAt: widget.response.occurredAt,
    );
    try {
      TransactionCalculator.validate(draft);
    } on TransactionValidationFailure {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).error('ERR-VOICE-009'))),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransactionConfirmationScreen(
          draft: draft,
          operations: widget.operations,
        ),
      ),
    );
  }
}
