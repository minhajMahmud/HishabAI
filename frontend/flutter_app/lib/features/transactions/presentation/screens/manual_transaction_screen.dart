import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/payment_methods.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../../shared/widgets/party_picker.dart';
import '../../../inventory/presentation/widgets/product_row.dart';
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
    this.saleOnly = false,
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

  /// Opened from a customer's account: no purchase or expense tabs.
  final bool saleOnly;

  @override
  State<ManualTransactionScreen> createState() =>
      _ManualTransactionScreenState();
}

class _ManualTransactionScreenState extends State<ManualTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _quantity = TextEditingController(
    text: formatQuantity(widget.initialQuantity ?? 1),
  );
  late final _unitPrice = TextEditingController(
    text: widget.initialUnitPricePaisa == null
        ? ''
        : moneyInput(widget.initialUnitPricePaisa!),
  );
  late final _paid = TextEditingController(
    // Empty means nothing was paid yet.
    text: (widget.initialPaidPaisa ?? 0) == 0
        ? ''
        : moneyInput(widget.initialPaidPaisa!),
  );
  final _expenseAmount = TextEditingController();
  final _discount = TextEditingController(); // empty = no discount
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
    _discount.dispose();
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
    final itemsTotal = ((parseQuantity(_quantity.text) ?? 0) *
            (parseMoneyPaisa(_unitPrice.text) ?? 0))
        .round();
    final total = _kind == TransactionKind.expense
        ? parseMoneyPaisa(_expenseAmount.text) ?? 0
        : itemsTotal - (parseMoneyPaisa(_discount.text) ?? 0);

    final price = _kind == TransactionKind.purchase
        ? s.purchasePrice
        : s.sellingPrice;
    return Scaffold(
      appBar: HxAppBar(widget.saleOnly ? s.gaveOnCredit : s.newTransaction),
      body: Form(
        key: _formKey,
        child: HxPage(
          spacing: 14,
          children: [
            // Only kinds the user may record (worker permissions; the server checks too).
            if (!widget.saleOnly)
              HxSegments<TransactionKind>(
                icons: const {
                  TransactionKind.sale: Icons.shopping_cart_outlined,
                  TransactionKind.purchase: Icons.shopping_bag_outlined,
                  TransactionKind.expense:
                      Icons.account_balance_wallet_outlined,
                },
                options: [
                  if (widget.operations.can(ShopPermission.sales))
                    (TransactionKind.sale, s.sale),
                  if (widget.operations.can(ShopPermission.purchases)) ...[
                    (TransactionKind.purchase, s.purchase),
                    (TransactionKind.expense, s.expense),
                  ],
                ],
                selected: _kind,
                onSelected: (kind) => setState(() {
                  if (kind == _kind) return;
                  _kind = kind;
                  _partyId = null;
                  _productId = null;
                  _unitPrice.clear();
                }),
              ),
            if (_kind != TransactionKind.expense)
              PartyPicker(
                label: _kind == TransactionKind.sale ? s.customer : s.supplier,
                hint: _kind == TransactionKind.sale
                    ? s.selectCustomer
                    : s.selectSupplier,
                noneLabel: _kind == TransactionKind.sale
                    ? s.walkInSale
                    : s.noSupplier,
                emptyIcon: _kind == TransactionKind.sale
                    ? Icons.person_outline
                    : Icons.local_shipping_outlined,
                names: partyNames,
                selected: _partyId,
                onChanged: (value) => setState(() => _partyId = value),
              ),
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(14),
              children: [
                if (_kind != TransactionKind.expense) ...[
                  HxLabeled(
                    s.productName,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(_kind),
                      isExpanded: true,
                      initialValue: productNames.containsKey(_productId)
                          ? _productId
                          : null,
                      decoration: hxInput(
                        icon: Icons.inventory_2_outlined,
                        iconColor: AppColors.primary,
                        hint: s.selectProduct,
                      ),
                      items: [
                        for (final entry in productNames.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(
                              entry.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        _productId = value;
                        final product = products
                            .where((item) => item.id == value)
                            .firstOrNull;
                        if (product != null) {
                          _unitPrice.text = moneyInput(
                            _kind == TransactionKind.sale
                                ? product.sellingPricePaisa
                                : product.purchasePricePaisa,
                          );
                        }
                      }),
                      validator: (value) =>
                          value == null ? s.selectProduct : null,
                    ),
                  ),
                  if (selectedProduct != null && _kind == TransactionKind.sale)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        s.inStockNow(
                          '${formatQuantity(selectedProduct.stock)} ${selectedProduct.unit}',
                        ),
                        style: Hx.body.copyWith(color: AppColors.primary),
                      ),
                    ),
                  const SizedBox(height: 14),
                  HxPair(
                    HxLabeled(
                      s.quantity,
                      merge: false,
                      child: TextFormField(
                        controller: _quantity,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                        decoration: InputDecoration(
                          errorMaxLines: 2,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                          prefixIcon: _step(Icons.remove, s.decrease, -1),
                          suffixIcon: _step(Icons.add, s.increase, 1),
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (value) {
                          final quantity = parseQuantity(value ?? '');
                          if (quantity == null || quantity <= 0) {
                            return s.quantity;
                          }
                          if (_kind == TransactionKind.sale &&
                              selectedProduct != null &&
                              quantity > selectedProduct.stock) {
                            return s.stockLeft(
                              '${formatQuantity(selectedProduct.stock)} ${selectedProduct.unit}',
                            );
                          }
                          return null;
                        },
                      ),
                    ),
                    HxLabeled(
                      price,
                      child: _money(
                        _unitPrice,
                        (value) =>
                            parseMoneyPaisa(value) == null ? price : null,
                      ),
                    ),
                  ),
                ] else ...[
                  HxLabeled(
                    s.expenseAmount,
                    child: _money(
                      _expenseAmount,
                      (value) => (parseMoneyPaisa(value) ?? 0) == 0
                          ? s.expenseAmount
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  HxLabeled(
                    s.expenseCategory,
                    child: TextFormField(
                      controller: _category,
                      decoration: hxInput(
                        icon: Icons.sell_outlined,
                        hint: s.expenseCategoryHint,
                      ),
                      validator: (value) => (value?.trim().isNotEmpty ?? false)
                          ? null
                          : s.expenseCategoryHint,
                    ),
                  ),
                ],
                if (_kind != TransactionKind.expense) ...[
                  const SizedBox(height: 14),
                  HxLabeled(
                    s.discount,
                    child: _money(_discount, (value) {
                      if (value.trim().isEmpty) return null;
                      final discount = parseMoneyPaisa(value);
                      return discount == null || discount >= itemsTotal
                          ? s.discount
                          : null;
                    }),
                  ),
                ],
                const SizedBox(height: 14),
                HxPair(
                  HxLabeled(
                    s.cashPaid,
                    child: _money(_paid, (value) {
                      final paid = value.trim().isEmpty
                          ? 0
                          : parseMoneyPaisa(value);
                      return paid == null || paid > total ? s.paid : null;
                    }),
                  ),
                  HxLabeled(
                    s.paymentMethod,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _paymentMethod,
                      decoration: hxInput(
                        icon: paymentMethodIcon(_paymentMethod),
                        iconColor: AppColors.success,
                      ),
                      items: [
                        for (final method in paymentMethods)
                          DropdownMenuItem(
                            value: method,
                            child: Text(
                              s.paymentMethodLabel(method),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _paymentMethod = value ?? 'CASH'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                HxTotals(
                  (s.total, formatMoney(total)),
                  (
                    s.due,
                    formatMoney(total - (parseMoneyPaisa(_paid.text) ?? 0)),
                  ),
                ),
                const SizedBox(height: 14),
                HxLabeled(
                  s.noteOptional,
                  child: TextFormField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 4,
                    decoration: hxInput(
                      icon: Icons.edit_outlined,
                      hint: s.noteHint,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                HxButton(
                  kind: HxButtonKind.filled,
                  height: 54,
                  icon: Icons.check_circle,
                  label: s.verifyAction,
                  onPressed: _continue,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Plus or minus button inside the quantity box; never goes below zero.
  Widget _step(IconData icon, String tooltip, int by) => Padding(
    padding: const EdgeInsets.all(6),
    child: IconButton(
      tooltip: tooltip,
      color: AppColors.primary,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.primaryLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () {
        final next = (parseQuantity(_quantity.text) ?? 0) + by;
        if (next > 0) setState(() => _quantity.text = formatQuantity(next));
      },
      icon: Icon(icon),
    ),
  );

  Widget _money(
    TextEditingController controller,
    String? Function(String value) validator,
  ) => TextFormField(
    controller: controller,
    decoration: hxInput(hint: '0.00', money: true),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: (_) => setState(() {}),
    validator: (value) => validator(value ?? ''),
  );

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
      paidPaisa: parseMoneyPaisa(_paid.text) ?? 0,
      discountPaisa: _kind == TransactionKind.expense
          ? 0
          : parseMoneyPaisa(_discount.text) ?? 0,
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
