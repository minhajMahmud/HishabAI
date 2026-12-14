import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import 'transaction_confirmation_screen.dart';
import '../providers/merchant_operations_controller.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-TRANS-02 — FR-TRANS-02, FR-SYNC-01, NFR-03.1, NFR-06.1.
class ManualTransactionScreen extends StatefulWidget {
  const ManualTransactionScreen({
    super.key,
    required this.operations,
    this.initialKind,
    this.initialCustomerId,
    this.initialSupplierId,
    this.initialProductId,
    this.initialQuantity,
    this.initialUnitPricePaisa,
    this.initialPaidPaisa,
    this.initialPaymentMethod,
  });

  final MerchantOperationsController operations;
  final TransactionKind? initialKind;
  final String? initialCustomerId;
  final String? initialSupplierId;
  final String? initialProductId;
  final double? initialQuantity;
  final int? initialUnitPricePaisa;
  final int? initialPaidPaisa;
  final String? initialPaymentMethod;

  @override
  State<ManualTransactionScreen> createState() =>
      _ManualTransactionScreenState();
}

class _ManualTransactionScreenState extends State<ManualTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _quantity = TextEditingController(
    text: (widget.initialQuantity ?? 1).toString(),
  );
  late final _unitPrice = TextEditingController(
    text: widget.initialUnitPricePaisa == null
        ? ''
        : (widget.initialUnitPricePaisa! / 100).toStringAsFixed(2),
  );
  late final _paid = TextEditingController(
    text: ((widget.initialPaidPaisa ?? 0) / 100).toStringAsFixed(2),
  );
  final _expenseAmount = TextEditingController();
  final _category = TextEditingController();
  final _note = TextEditingController();
  late TransactionKind _kind =
      widget.initialKind ??
      (widget.operations.can(ShopPermission.sales)
          ? TransactionKind.sale
          : TransactionKind.purchase);
  late String? _partyId = widget.initialCustomerId ?? widget.initialSupplierId;
  late String? _productId = widget.initialProductId;
  late String _paymentMethod = widget.initialPaymentMethod ?? 'CASH';
  final _clientId = newClientId();

  @override
  void dispose() {
    _quantity.dispose();
    _unitPrice.dispose();
    _paid.dispose();
    _expenseAmount.dispose();
    _category.dispose();
    _note.dispose();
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
    final partyNames = _kind == TransactionKind.sale
        ? {for (final party in customers) party.id: party.name}
        : {for (final party in suppliers) party.id: party.name};
    final productNames = {
      for (final product in products) product.id: product.name,
    };
    final selectedProducts = products.where(
      (product) => product.id == _productId,
    );
    final Product? selectedProduct = selectedProducts.isEmpty
        ? null
        : selectedProducts.first;
    final total = _kind == TransactionKind.expense
        ? parseMoneyPaisa(_expenseAmount.text) ?? 0
        : ((parseQuantity(_quantity.text) ?? 0) *
                  (parseMoneyPaisa(_unitPrice.text) ?? 0))
              .round();

    return Scaffold(
      appBar: AppBar(title: Text(s.newTransaction)),
      body: Form(
        key: _formKey,
        child: HxPage(
          spacing: 14,
          children: [
            // Only kinds the user may record (worker permissions; the server checks too).
            HxChipBar(
              chips: [
                for (final (kind, label, allowed) in [
                  (
                    TransactionKind.sale,
                    s.sale,
                    widget.operations.can(ShopPermission.sales),
                  ),
                  (
                    TransactionKind.purchase,
                    s.purchase,
                    widget.operations.can(ShopPermission.purchases),
                  ),
                  (
                    TransactionKind.expense,
                    s.expense,
                    widget.operations.can(ShopPermission.purchases),
                  ),
                ])
                  if (allowed)
                    HxChip(
                      label: label,
                      selected: _kind == kind,
                      onTap: () => setState(() {
                        _kind = kind;
                        _partyId = null;
                        _productId = null;
                      }),
                    ),
              ],
            ),
            if (_kind != TransactionKind.expense) ...[
              DropdownButtonFormField<String>(
                initialValue: partyNames.containsKey(_partyId)
                    ? _partyId
                    : null,
                decoration: InputDecoration(
                  labelText: _kind == TransactionKind.sale
                      ? s.customer
                      : s.supplier,
                  helperText: _kind == TransactionKind.sale
                      ? s.walkInSale
                      : null,
                ),
                items: partyNames.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _partyId = value),
              ),
              DropdownButtonFormField<String>(
                initialValue: productNames.containsKey(_productId)
                    ? _productId
                    : null,
                decoration: InputDecoration(labelText: s.productName),
                items: productNames.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    _productId = value;
                    final matches = products.where((item) => item.id == value);
                    final Product? product = matches.isEmpty
                        ? null
                        : matches.first;
                    if (product != null) {
                      _unitPrice.text =
                          ((_kind == TransactionKind.sale
                                      ? product.sellingPricePaisa
                                      : product.purchasePricePaisa) /
                                  100)
                              .toStringAsFixed(2);
                    }
                  });
                },
                validator: (value) => value == null ? s.productName : null,
              ),
              if (selectedProduct != null && _kind == TransactionKind.sale)
                HxNotice(
                  tone: HxTone.info,
                  icon: Icons.inventory_2_outlined,
                  title: s.inStockNow(
                    '${selectedProduct.stock} ${selectedProduct.unit}',
                  ),
                ),
              TextFormField(
                controller: _quantity,
                decoration: InputDecoration(labelText: s.quantity),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  final quantity = parseQuantity(value ?? '');
                  if (quantity == null || quantity <= 0) return s.quantity;
                  if (_kind == TransactionKind.sale &&
                      selectedProduct != null &&
                      quantity > selectedProduct.stock) {
                    return s.currentStock;
                  }
                  return null;
                },
              ),
              TextFormField(
                controller: _unitPrice,
                decoration: InputDecoration(
                  labelText: _kind == TransactionKind.purchase
                      ? s.purchasePrice
                      : s.sellingPrice,
                  prefixText: '৳ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) => parseMoneyPaisa(value ?? '') == null
                    ? (_kind == TransactionKind.purchase
                          ? s.purchasePrice
                          : s.sellingPrice)
                    : null,
              ),
            ] else ...[
              TextFormField(
                controller: _expenseAmount,
                decoration: InputDecoration(
                  labelText: s.amount,
                  prefixText: '৳ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  final amount = parseMoneyPaisa(value ?? '');
                  return amount == null || amount == 0 ? s.amount : null;
                },
              ),
              TextFormField(
                controller: _category,
                decoration: InputDecoration(labelText: s.expenseCategory),
                validator: (value) => (value?.trim().isNotEmpty ?? false)
                    ? null
                    : s.expenseCategory,
              ),
            ],
            TextFormField(
              controller: _paid,
              decoration: InputDecoration(
                labelText: s.cashPaid,
                prefixText: '৳ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              validator: (value) {
                final paid = parseMoneyPaisa(value ?? '');
                return paid == null || paid > total ? s.paid : null;
              },
            ),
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
            HxCard(
              children: [
                HxKeyValue(s.total, formatMoney(total)),
                HxKeyValue(
                  s.due,
                  formatMoney(total - (parseMoneyPaisa(_paid.text) ?? 0)),
                  valueColor: AppColors.due,
                ),
              ],
            ),
            TextFormField(
              controller: _note,
              decoration: InputDecoration(labelText: s.noteOptional),
            ),
            HxButton(
              kind: HxButtonKind.filled,
              label: s.verifyAction,
              onPressed: _continue,
            ),
          ],
        ),
      ),
    );
  }

  void _continue() {
    if (!_formKey.currentState!.validate()) return;
    final draft = TransactionDraft(
      kind: _kind,
      items: _kind == TransactionKind.expense
          ? const []
          : [
              TransactionItemDraft(
                productId: _productId!,
                quantity: parseQuantity(_quantity.text)!,
                unitPricePaisa: parseMoneyPaisa(_unitPrice.text)!,
              ),
            ],
      paidPaisa: parseMoneyPaisa(_paid.text)!,
      paymentMethod: _paymentMethod,
      clientId: _clientId,
      customerId: _kind == TransactionKind.sale ? _partyId : null,
      supplierId: _kind == TransactionKind.purchase ? _partyId : null,
      expenseCategory: _category.text.trim(),
      expenseAmountPaisa: parseMoneyPaisa(_expenseAmount.text) ?? 0,
      note: _note.text.trim(),
    );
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
