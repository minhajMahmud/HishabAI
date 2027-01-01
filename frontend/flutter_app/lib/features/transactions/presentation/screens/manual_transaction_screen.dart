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
import '../widgets/product_picker_sheet.dart';
import 'transaction_confirmation_screen.dart';
import '../providers/merchant_operations_controller.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-TRANS-02 — FR-TRANS-02, FR-SYNC-01, NFR-03.1, NFR-06.1.
/// A sale or purchase is a bill of several products; each line can be typed per stock unit or per pack.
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
    this.initialLines = const [],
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

  /// Lines prepared elsewhere (several products said in one voice entry); owned by this screen.
  final List<BillLine> initialLines;

  /// Opened from a customer's account: no purchase or expense tabs.
  final bool saleOnly;

  @override
  State<ManualTransactionScreen> createState() =>
      _ManualTransactionScreenState();
}

class _ManualTransactionScreenState extends State<ManualTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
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
  late String _paymentMethod = widget.initialPaymentMethod ?? 'CASH';
  late final List<BillLine> _lines = [
    ...widget.initialLines,
    for (final p in widget.operations.products)
      if (p.id == widget.initialProductId)
        BillLine(
          p,
          quantity: widget.initialQuantity ?? 1,
          pricePaisa:
              widget.initialUnitPricePaisa ??
              (_kind == TransactionKind.purchase
                  ? p.purchasePricePaisa
                  : p.sellingPricePaisa),
        ),
  ];
  bool _showEmptyError = false;
  final _clientId = newClientId();

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    _paid.dispose();
    _discount.dispose();
    _expenseAmount.dispose();
    _category.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _isExpense => _kind == TransactionKind.expense;

  int get _itemsTotal => _lines.fold(0, (sum, line) => sum + line.totalPaisa);

  int get _total => _isExpense
      ? parseMoneyPaisa(_expenseAmount.text) ?? 0
      : _itemsTotal - (parseMoneyPaisa(_discount.text) ?? 0);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final customers = widget.operations.customers
        .where((item) => item.isActive)
        .toList();
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive)
        .toList();
    final partyNames = _kind == TransactionKind.sale
        ? {for (final party in customers) party.id: party.name}
        : {for (final party in suppliers) party.id: party.name};
    final total = _total;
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
                  for (final line in _lines) {
                    line.dispose();
                  }
                  _lines.clear();
                }),
              ),
            if (!_isExpense)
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
                if (!_isExpense) ...[
                  for (final line in _lines) ...[
                    _LineCard(
                      key: ObjectKey(line),
                      line: line,
                      purchase: _kind == TransactionKind.purchase,
                      stockLimit: _kind == TransactionKind.sale
                          ? _stockLimit(line)
                          : null,
                      onChanged: () => setState(() {}),
                      onRemove: () => setState(() {
                        _lines.remove(line);
                        line.dispose();
                      }),
                      // Same product in another unit (1 ডজন + 2 হালি): one more line, one stock.
                      onAddUnit: () => setState(
                        () => _lines.insert(
                          _lines.indexOf(line) + 1,
                          BillLine.start(
                            line.product,
                            sale: _kind != TransactionKind.purchase,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_lines.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        s.noItemsYet,
                        textAlign: TextAlign.center,
                        style: Hx.body.copyWith(
                          color: _showEmptyError ? AppColors.due : null,
                        ),
                      ),
                    ),
                  HxButton(
                    height: 50,
                    icon: Icons.add_circle,
                    label: _lines.isEmpty
                        ? s.addProductToBill
                        : s.addMoreProducts,
                    onPressed: _addProducts,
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
                      return discount == null || discount >= _itemsTotal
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
                      // Over the bill is fine on a sale or purchase: the rest is change.
                      return paid == null || (_isExpense && paid > _total)
                          ? s.paid
                          : null;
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
                Builder(
                  builder: (_) {
                    final due = total - (parseMoneyPaisa(_paid.text) ?? 0);
                    // Paid more than the bill: the difference is change to give back, not a negative due.
                    return HxTotals(
                      (s.total, formatMoney(total)),
                      due < 0
                          ? (s.changeToGive, formatMoney(-due))
                          : (s.due, formatMoney(due)),
                    );
                  },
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

  /// Stock this line may still take: the product's stock minus the same product on other lines.
  double _stockLimit(BillLine line) =>
      line.product.stock -
      _lines
          .where((l) => l != line && l.product.id == line.product.id)
          .fold(0.0, (sum, l) => sum + (l.stockQuantity ?? 0));

  Future<void> _addProducts() async {
    final picked = await pickBillProducts(
      context,
      operations: widget.operations,
      kind: _kind,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lines.addAll(picked);
      _showEmptyError = false;
    });
  }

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
    final valid = _formKey.currentState!.validate();
    if (!_isExpense && _lines.isEmpty) {
      setState(() => _showEmptyError = true);
      return;
    }
    if (!valid) {
      // The field error can sit off screen: name the line that blocks the bill (often stock).
      final s = AppStrings.of(context);
      final short = _kind == TransactionKind.sale
          ? _lines
                .where((l) => (l.stockQuantity ?? 0) > _stockLimit(l))
                .firstOrNull
          : null;
      showHxToast(
        context,
        short == null
            ? s.fixHighlightedFields
            : '${short.product.name}: ${s.inStockNow('${formatQuantity(_stockLimit(short))} ${short.product.unit}')}',
        error: true,
      );
      return;
    }
    final draft = TransactionDraft(
      kind: _kind,
      items: _isExpense ? const [] : [
              for (final l in _lines)
                l.toDraft(purchase: _kind == TransactionKind.purchase),
            ],
      // Change given back is not part of the bill.
      paidPaisa: (parseMoneyPaisa(_paid.text) ?? 0).clamp(0, _total),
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

/// One bill line: picture, "চাল › মিনিকেট", badge, line total, delete; quantity, unit, price.
class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.line,
    required this.purchase,
    required this.onChanged,
    required this.onRemove,
    required this.onAddUnit,
    this.stockLimit,
  });

  final BillLine line;
  final bool purchase;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  final VoidCallback onAddUnit;

  /// Sales only: the most this line may sell, in the stock unit.
  final double? stockLimit;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = line.product;
    final title = p.baseName.isEmpty ? p.name : '${p.baseName} › ${p.variant}';
    final priceLabel = purchase ? s.pricePerUnit(line.unit) : s.unitPriceLabel;
    final quantity = HxLabeled(
      s.quantity,
      merge: false,
      child: QuantityStepper(
        controller: line.quantity,
        onChanged: onChanged,
        validator: (value) {
          final q = parseQuantity(value ?? '');
          if (q == null || q <= 0) return s.quantity;
          if (line.wholeOnlyBroken) return s.wholeOnly;
          final limit = stockLimit;
          if (limit != null && (line.stockQuantity ?? 0) > limit) {
            return s.stockLeft('${formatQuantity(limit)} ${p.unit}');
          }
          return null;
        },
      ),
    );
    final unit = HxLabeled(
      s.unit,
      child: unitDropdown(p, line.unit, (next) {
        line.switchUnit(next, sale: !purchase);
        onChanged();
      }, purchase: purchase),
    );
    final price = HxLabeled(
      priceLabel,
      child: TextFormField(
        controller: line.price,
        decoration: hxInput(hint: '0.00', money: true),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => onChanged(),
        validator: (value) =>
            parseMoneyPaisa(value ?? '') == null ? priceLabel : null,
      ),
    );
    final sellLabel = '${s.sellingPrice} (${s.pricePerUnit(p.unit)})';
    final sell = HxLabeled(
      sellLabel,
      child: TextFormField(
        controller: line.sell,
        decoration: hxInput(hint: '0.00', money: true),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) {
          final v = parseMoneyPaisa(value ?? '');
          return (value ?? '').trim().isNotEmpty && (v == null || v <= 0)
              ? sellLabel
              : null;
        },
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              ProductThumb(p, size: 60),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hx.section.copyWith(fontSize: 17),
                    ),
                    if (purchase)
                      _Badge(
                        line.isNew ? s.newVariant : s.addedBefore,
                        fresh: line.isNew,
                      ),
                  ],
                ),
              ),
              Text(
                formatMoney(line.totalPaisa),
                style: Hx.amount.copyWith(
                  fontSize: 18,
                  color: AppColors.primary,
                ),
              ),
              IconButton(
                tooltip: s.removeItem,
                color: AppColors.due,
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 440
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Expanded(flex: 5, child: quantity),
                      Expanded(flex: 4, child: unit),
                      Expanded(flex: 5, child: price),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [HxPair(quantity, unit), price],
                  ),
          ),
          if (purchase) ...[
            sell,
            Text(s.checkPricesHint, style: Hx.body.copyWith(fontSize: 13)),
          ],
          if (line.converted || stockLimit != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.shopping_bag_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if (line.converted)
                          s.unitConversion(
                            formatQuantity(
                              parseQuantity(line.quantity.text) ?? 0,
                            ),
                            line.unit,
                            formatQuantity(line.stockQuantity ?? 0),
                            p.unit,
                            purchase,
                          ),
                        // No price set for this unit: say the price was worked out, never pass it off as set.
                        if (line.converted &&
                            !purchase &&
                            line.setPriceFor(line.unit, sale: true) == null)
                          s.calculatedPrice,
                        // Selling a closed sack size: how many of that size are still closed.
                        if (!purchase)
                          if (packNameFor(
                                p.packUnit,
                                p.packSizes,
                                p.unitConfig,
                                line.unit,
                              )
                              case final pack?)
                            s.closedNow(
                              formatQuantity(
                                pack == p.packUnit
                                    ? p.sealedPacks
                                    : p.sealedUnits[pack] ?? 0,
                              ),
                              line.unit,
                            ),
                        if (stockLimit != null)
                          s.stockAfterSale(
                            stockText(
                              s,
                              p,
                              stockLimit! - (line.stockQuantity ?? 0),
                            ),
                          ),
                      ].join('\n'),
                      style: Hx.body.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (unitChoicesFor(p, purchase: purchase).length > 1)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onAddUnit,
                icon: const Icon(Icons.add),
                label: Text(s.addOtherUnit),
              ),
            ),
        ],
      ),
    );
  }
}

/// "✓ আগে যোগ করা" (green) or "নতুন ধরন" (purple).
class _Badge extends StatelessWidget {
  const _Badge(this.label, {required this.fresh});

  final String label;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final color = fresh ? AppColors.primary : AppColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: fresh ? AppColors.primaryLight : Hx.successTint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (!fresh) Icon(Icons.check, size: 14, color: color),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
