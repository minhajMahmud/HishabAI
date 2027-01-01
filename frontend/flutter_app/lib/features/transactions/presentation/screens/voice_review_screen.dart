import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../transactions/domain/usecases/transaction_calculator.dart';
import '../../../inventory/presentation/widgets/product_row.dart';
import '../providers/merchant_operations_controller.dart';
import '../widgets/product_picker_sheet.dart';
import 'manual_transaction_screen.dart';
import 'transaction_confirmation_screen.dart';
import '../../data/datasources/voice_transaction_data_source.dart';
import '../../data/models/voice_transaction_response.dart';

/// SCR-AI-02 — FR-TRANS-01, FR-TRANS-06, RA-05. Review remains separate from transaction confirmation.
class VoiceReviewScreen extends StatefulWidget {
  const VoiceReviewScreen({
    super.key,
    required this.operations,
    required this.response,
    this.dataSource,
  });

  final MerchantOperationsController operations;
  final VoiceTransactionResponse response;
  final VoiceTransactionDataSource? dataSource;

  @override
  State<VoiceReviewScreen> createState() => _VoiceReviewScreenState();
}

/// "ID 1a2b3c4d · 01811111111": tells apart customers or suppliers with the same name.
String _partyLine(String id, String phone) => [
  'ID ${id.length > 8 ? id.substring(0, 8) : id}',
  if (phone.isNotEmpty) phone,
].join(' · ');

class _VoiceReviewScreenState extends State<VoiceReviewScreen> {
  late final TextEditingController _transcript = TextEditingController(
    text: widget.response.transcript,
  );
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
  // The spoken words name the expense; the shopkeeper can shorten them.
  late final TextEditingController _expenseCategory = TextEditingController(
    text: widget.response.transcript.trim(),
  );
  late String _rawKind =
      widget.response.rawKind ?? (widget.response.kind?.name ?? 'sale');
  late TransactionKind _kind = widget.response.kind ?? TransactionKind.sale;
  late double _confidence = widget.response.confidence;
  late String? _customerId = _findCustomerId(widget.response.customerName);
  late String? _supplierId = _findSupplierId(widget.response.customerName);
  late String? _spokenCustomer =
      widget.response.customerName ?? widget.response.spokenCustomerName;
  late String? _spokenProduct = widget.response.spokenProductName;
  late String? _productId =
      _findProductId(widget.response.productName) ??
      _soleCandidate(widget.response);
  late String _paymentMethod = widget.response.paymentMethod ?? 'CASH';
  // Spoken unit (code or label); shown and billed in it, converted to the stock unit on save.
  late String? _unit = widget.response.unit;
  bool _priceChecked = false;
  late bool _totalFromPaid = widget.response.totalFromPaid;
  bool _lowConfidenceReviewed = false;
  bool _reverifying = false;
  bool _savingDirect = false;
  // Stable per review so a retried save cannot create a second record.
  final _clientId = newClientId();

  @override
  void initState() {
    super.initState();
    _fillFromProduct();
  }

  @override
  void dispose() {
    _transcript.dispose();
    _quantity.dispose();
    _unitPrice.dispose();
    _paid.dispose();
    _expenseCategory.dispose();
    for (final c in _linePrices.values) {
      c.dispose();
    }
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
    // Off-sale products too: "ডাল কিনলাম" must find the same ডাল, not add a new one.
    final products = widget.operations.products.toList();
    final quantity = parseQuantity(_quantity.text);
    final unitPrice = parseMoneyPaisa(_unitPrice.text);
    final paid = parseMoneyPaisa(_paid.text);
    final total = quantity == null || unitPrice == null
        ? null
        : (quantity * unitPrice).round();
    final due = total == null || paid == null ? null : total - paid;
    // More handed over than the goods cost: the rest goes back to the customer, nothing is due.
    final change = due != null && due < 0 ? -due : 0;
    final isPaymentCmd =
        _rawKind == 'customer_payment' || _rawKind == 'supplier_payment';
    final isStockCmd = _rawKind == 'stock_adjust';
    final isExpense = _rawKind == 'expense';
    final isPurchase = _rawKind == 'purchase' || _rawKind == 'supplier_payment';
    final selectedPartyId = isPurchase ? _supplierId : _customerId;
    final hasParty =
        selectedPartyId != null &&
        (isPurchase
            ? suppliers.any((item) => item.id == selectedPartyId)
            : customers.any((item) => item.id == selectedPartyId));
    final needsParty =
        !isExpense && (isPurchase || isPaymentCmd || (due != null && due > 0));
    final validAmounts = isPaymentCmd
        ? (paid != null && paid > 0)
        : isExpense
        ? (paid != null && paid > 0 && _expenseCategory.text.trim().isNotEmpty)
        : isStockCmd
        ? (quantity != null && quantity > 0)
        : (quantity != null &&
              quantity > 0 &&
              unitPrice != null &&
              unitPrice > 0 &&
              paid != null &&
              total != null &&
              paid >= 0);
    final lowConfidence = _confidence < 0.7;
    final needsProduct = !isPaymentCmd && !isExpense;
    final isTrade = _rawKind == 'sale' || _rawKind == 'purchase';
    // Said but not in the shop yet: added when the merchant continues.
    final newProduct =
        isTrade && _productId == null && (_spokenProduct ?? '').isNotEmpty;
    final newParty =
        (isTrade || isPaymentCmd) &&
        !hasParty &&
        (_spokenCustomer ?? '').trim().isNotEmpty;
    final product = _product;
    final unitLabel = _labelFor(product, _unit);
    // Said in a unit the product cannot be converted from (কেজি of a product counted in বস্তা).
    final unitMismatch =
        product != null && !_multi && unitFactor(product, unitLabel) == null;
    // Off for sale: a sale waits until it is turned on; a purchase turns it back on.
    final offProduct = product != null && !_multi && !product.isActive;
    final offSale = offProduct && _rawKind != 'purchase';
    final multiReady = widget.response.items.every(
      (i) =>
          _itemPrice(i) != null &&
          (_itemProduct(i) != null ||
              (i.spokenProductName ?? '').trim().isNotEmpty),
    );
    final canContinue = _multi
        ? multiReady &&
              // A line that cannot be saved (off-sale product, unit mismatch) holds the whole bill.
              !widget.response.items.any((i) => _itemNote(s, i)?.$2 ?? false) &&
              (!isPurchase || hasParty || newParty) &&
              (!lowConfidence || _lowConfidenceReviewed)
        : !unitMismatch &&
              !offSale &&
              validAmounts &&
              (!needsProduct ||
                  newProduct ||
                  (_productId != null &&
                      products.any((item) => item.id == _productId))) &&
              (!needsParty || hasParty || newParty) &&
              (!lowConfidence || _lowConfidenceReviewed);
    final missing = isPaymentCmd || isStockCmd || isExpense
        ? null
        : _missingField(s, quantity, unitPrice, paid);
    final unknownProduct =
        !_multi && needsProduct && _productId == null && !newProduct;
    final unknownCustomer =
        !newParty &&
        !isPurchase &&
        !isStockCmd &&
        !isExpense &&
        (_customerId == null &&
            (widget.response.customerName != null ||
                isPaymentCmd ||
                (due != null && due > 0)));

    // Several active customers fit what was said: the shopkeeper must pick one.
    final spoken = widget.response.customerName?.trim().toLowerCase() ?? '';
    final candidates = {
      for (final n in widget.response.customerCandidates)
        n.trim().toLowerCase(),
    };
    final sameName = isPurchase || (spoken.isEmpty && candidates.isEmpty)
        ? const <Customer>[]
        : customers.where((c) {
            final n = c.name.trim().toLowerCase();
            return n == spoken || candidates.contains(n);
          }).toList();
    return Scaffold(
      appBar: AppBar(title: Text(s.voiceReview)),
      body: HxPage(
        children: [
          if (widget.dataSource?.isDemo ?? true) ...[
            HxNotice(tone: HxTone.info, title: s.demoAiNotice),
            Hx.gap,
          ],
          HxCard(
            divided: false,
            padding: const EdgeInsets.all(15),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.youSaid((_confidence * 100).round()),
                    style: Hx.section,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _transcript,
                    maxLines: 2,
                    style: Hx.body.copyWith(fontSize: 14),
                    decoration: InputDecoration(
                      labelText: s.transcript,
                      isDense: true,
                    ),
                  ),
                  if (widget.dataSource != null && !widget.dataSource!.isDemo)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _reverifying ? null : _reverifyTranscript,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(s.reverify),
                      ),
                    ),
                ],
              ),
            ],
          ),
          Hx.gap,
          if (widget.response.occurredAt case final day?) ...[
            HxNotice(
              tone: HxTone.info,
              title: s.spokenDate(
                '${day.day.toString().padLeft(2, '0')}/'
                '${day.month.toString().padLeft(2, '0')}/${day.year}',
              ),
            ),
            Hx.gap,
          ],
          if (lowConfidence) ...[
            _warning(context, s.aiNotSure, s.aiNotSureBody),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _lowConfidenceReviewed,
              onChanged: (value) =>
                  setState(() => _lowConfidenceReviewed = value ?? false),
              title: Text(s.lowConfidenceReview, style: Hx.title),
            ),
          ],
          if (unitMismatch)
            _warning(
              context,
              s.unitMismatch(product.unit, unitLabel),
              s.notSavedPick,
              danger: true,
            ),
          if (_multi) ...[
            HxSection(s.itemsInBill(widget.response.items.length)),
            HxCard(
              children: [
                for (final item in widget.response.items) ...[
                  HxRow(
                    title:
                        _itemProduct(item)?.name ??
                        s.newWillBeAdded(item.spokenProductName ?? '?'),
                    subtitle:
                        '${formatQuantity(item.quantity)} ${_labelFor(null, item.unit)}'
                        '${_itemPrice(item) == null ? '' : ' × ${formatMoney(_itemPrice(item)!)}'}',
                    trailingText: _itemPrice(item) == null
                        ? null
                        : formatMoney(
                            (item.quantity * _itemPrice(item)!).round(),
                          ),
                  ),
                  // No price said and none in stock (a new product): asked here, so the bill can total.
                  if (_canTypePrice(item))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: _linePriceCtrl(item),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${isPurchase ? s.purchasePrice : s.sellingPrice} '
                              '(${s.pricePerUnit(_labelFor(null, item.unit))})',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                ],
              ],
            ),
            Hx.gap,
            // Lines the bill cannot price, or that sell more than the shelf holds, are named here.
            for (final item in widget.response.items)
              if (_itemNote(s, item) case final note?)
                _warning(
                  context,
                  '${_itemProduct(item)!.name}: ${note.$1}',
                  note.$2
                      ? s.notSavedPick
                      : _itemProduct(item)!.isActive
                      ? s.lowStock
                      : s.productOff,
                  danger: note.$2,
                ),
            if (_multiTotal() case final billTotal? when billTotal > 0) ...[
              HxCard(
                children: [
                  HxKeyValue(s.total, formatMoney(billTotal)),
                  if (paid != null) ...[
                    HxKeyValue(s.cash, formatMoney(paid)),
                    if (paid > billTotal)
                      HxKeyValue(
                        s.changeToReturn,
                        formatMoney(paid - billTotal),
                        valueColor: AppColors.due,
                      )
                    else
                      HxKeyValue(
                        s.due,
                        formatMoney(billTotal - paid),
                        valueColor: billTotal > paid
                            ? AppColors.due
                            : AppColors.success,
                      ),
                  ],
                ],
              ),
              Hx.gap,
            ],
          ],
          if (!_multi && (newProduct || newParty))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HxNotice(
                tone: HxTone.info,
                icon: Icons.add_circle_outline,
                title: [
                  if (newParty)
                    isPurchase
                        ? s.newSupplierWillBeAdded(_spokenCustomer!.trim())
                        : s.newCustomerWillBeAdded(_spokenCustomer!.trim()),
                  if (newProduct) s.newProductWillBeAdded(_spokenProduct!),
                ].join('\n'),
              ),
            ),
          if (unknownProduct)
            _warning(context, s.productNotFound, s.notSavedPick, danger: true),
          if (offProduct)
            _warning(
              context,
              '${product.name}: ${s.productOff}',
              offSale ? s.productOffForSale : s.turnsOnWhenBought,
              danger: offSale,
            ),
          if (unknownCustomer)
            _warning(context, s.customerNotFound, s.notSavedPick, danger: true),
          if (missing != null)
            _warning(
              context,
              '${s.clarifyMissing} $missing',
              s.error('ERR-VOICE-005'),
            ),
          if (sameName.length > 1 ||
              (candidates.isNotEmpty && sameName.isNotEmpty)) ...[
            HxSection(s.chooseRightCustomer),
            Text(
              candidates.isEmpty
                  ? s.sameNameCustomers(sameName.length)
                  : s.error('ERR-VOICE-011'),
              style: Hx.body,
            ),
            const SizedBox(height: 8),
            HxCard(
              children: [
                for (final customer in sameName)
                  HxRow(
                    leading: HxAvatar(customer.name),
                    title: customer.name,
                    subtitle: _partyLine(customer.id, customer.phone),
                    trailing: Icon(
                      _customerId == customer.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: _customerId == customer.id
                          ? AppColors.primary
                          : AppColors.textMuted,
                    ),
                    onTap: () => setState(() => _customerId = customer.id),
                  ),
              ],
            ),
            Hx.gap,
          ],
          HxCard(
            divided: false,
            padding: const EdgeInsets.fromLTRB(15, 18, 15, 4),
            children: [
              HxField(
                child: DropdownButtonFormField<String>(
                  initialValue: _rawKind,
                  decoration: InputDecoration(labelText: s.transactionType),
                  items: [
                    DropdownMenuItem(value: 'sale', child: Text(s.sale)),
                    DropdownMenuItem(
                      value: 'purchase',
                      child: Text(s.purchase),
                    ),
                    DropdownMenuItem(value: 'expense', child: Text(s.expense)),
                    DropdownMenuItem(
                      value: 'customer_payment',
                      child: Text(
                        s.isBn ? 'কাস্টমার বাকি আদায়' : 'Customer Payment',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'supplier_payment',
                      child: Text(
                        s.isBn ? 'সাপ্লায়ার পরিশোধ' : 'Supplier Payment',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'stock_adjust',
                      child: Text(
                        s.isBn ? 'স্টক নষ্ট/আপডেট' : 'Stock Adjustment',
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    _rawKind = value ?? 'sale';
                    _kind = switch (_rawKind) {
                      'purchase' => TransactionKind.purchase,
                      'expense' => TransactionKind.expense,
                      _ => TransactionKind.sale,
                    };
                    _customerId = _findCustomerId(widget.response.customerName);
                    _supplierId = _findSupplierId(widget.response.customerName);
                  }),
                ),
              ),
              if (needsProduct && !_multi) ...[
                HxField(
                  child: DropdownButtonFormField<String>(
                    // Rebuilt when a record is added, so the box shows it.
                    isExpanded: true,
                    key: ValueKey('_productId-$_productId'),
                    initialValue: _productId,
                    hint: (_spokenProduct ?? '').trim().isEmpty
                        ? null
                        : Text(
                            s.newWillBeAdded(_spokenProduct!.trim()),
                            overflow: TextOverflow.ellipsis,
                          ),
                    decoration: InputDecoration(
                      labelText: s.productName,
                      helperText:
                          _productId == null &&
                              (_spokenProduct ?? '').isNotEmpty
                          ? 'Voice: $_spokenProduct'
                          : null,
                    ),
                    items: [
                      for (final product in products)
                        DropdownMenuItem(
                          value: product.id,
                          child: Text(
                            product.isActive
                                ? product.name
                                : '${product.name} (${s.productOff})',
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _productId = value;
                      _fillFromProduct();
                    }),
                  ),
                ),
                for (final p in products.where((p) => p.id == _productId))
                  _VoiceProductCard(
                    product: p,
                    quantity: parseQuantity(_quantity.text),
                    unitPricePaisa: parseMoneyPaisa(_unitPrice.text),
                  ),
                if (_productId == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _quickAddProductDialog,
                      icon: const Icon(Icons.add_box_outlined, size: 18),
                      label: Text('+ ${s.addNewProduct}'),
                    ),
                  ),
              ],
              if (isExpense)
                HxField(
                  child: TextFormField(
                    controller: _expenseCategory,
                    decoration: InputDecoration(labelText: s.expenseCategory),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              if (!isStockCmd && !isExpense)
                if (isPurchase)
                  HxField(
                    child: DropdownButtonFormField<String>(
                      // Rebuilt when a record is added, so the box shows it.
                      isExpanded: true,
                      key: ValueKey('_supplierId-$_supplierId'),
                      initialValue: _supplierId,
                      hint: (_spokenCustomer ?? '').trim().isEmpty
                          ? null
                          : Text(
                              s.newWillBeAdded(_spokenCustomer!.trim()),
                              overflow: TextOverflow.ellipsis,
                            ),
                      decoration: InputDecoration(
                        labelText: s.supplier,
                        helperText:
                            _supplierId == null &&
                                (_spokenCustomer ?? '').isNotEmpty
                            ? 'Voice: $_spokenCustomer'
                            : null,
                      ),
                      items: [
                        for (final supplier in suppliers)
                          DropdownMenuItem(
                            value: supplier.id,
                            child: Text(
                              '${supplier.name} · ${_partyLine(supplier.id, supplier.phone)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _supplierId = value),
                    ),
                  )
                else ...[
                  HxField(
                    child: DropdownButtonFormField<String>(
                      // Rebuilt when a record is added, so the box shows it.
                      isExpanded: true,
                      key: ValueKey('_customerId-$_customerId'),
                      initialValue: _customerId,
                      hint: (_spokenCustomer ?? '').trim().isEmpty
                          ? null
                          : Text(
                              s.newWillBeAdded(_spokenCustomer!.trim()),
                              overflow: TextOverflow.ellipsis,
                            ),
                      decoration: InputDecoration(
                        labelText: s.customer,
                        helperText:
                            _customerId == null &&
                                (_spokenCustomer ?? '').isNotEmpty
                            ? 'Voice: $_spokenCustomer'
                            : null,
                      ),
                      items: [
                        for (final customer in customers)
                          DropdownMenuItem(
                            value: customer.id,
                            child: Text(
                              '${customer.name} · ${_partyLine(customer.id, customer.phone)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _customerId = value),
                    ),
                  ),
                  if (_customerId == null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _quickAddCustomerDialog,
                        icon: const Icon(Icons.person_add_outlined, size: 18),
                        label: Text('+ ${s.addNewCustomer}'),
                      ),
                    ),
                ],
              if (!isPaymentCmd && !isExpense && !_multi)
                HxField(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: QuantityStepper(
                          label: s.quantity,
                          controller: _quantity,
                          onChanged: () => setState(() {}),
                          validator: (_) => null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('unit-$_productId-$unitLabel'),
                          isExpanded: true,
                          initialValue: unitLabel,
                          decoration: InputDecoration(labelText: s.unit),
                          items: [
                            for (final u in {
                              ...(product == null
                                  ? (s.isBn
                                        ? bnUnitLabels.values
                                        : bnUnitLabels.keys)
                                  : unitChoicesFor(product)),
                              unitLabel,
                            })
                              DropdownMenuItem(value: u, child: Text(u)),
                          ],
                          // The typed price follows the unit (per কেজি ↔ per গ্রাম).
                          onChanged: (next) => setState(() {
                            if (next == null) return;
                            final before = product == null
                                ? null
                                : unitFactor(product, unitLabel);
                            final after = product == null
                                ? null
                                : unitFactor(product, next);
                            final price = parseMoneyPaisa(_unitPrice.text);
                            if (before != null &&
                                after != null &&
                                price != null) {
                              _unitPrice.text = (price / before * after / 100)
                                  .toStringAsFixed(2);
                            }
                            _unit = next;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!isPaymentCmd && !isStockCmd && !isExpense && !_multi) ...[
                HxField(
                  child: TextFormField(
                    controller: _unitPrice,
                    decoration: InputDecoration(
                      labelText:
                          '${isPurchase ? s.purchasePrice : s.sellingPrice} '
                          '(${s.pricePerUnit(unitLabel)})',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
              if (!isStockCmd)
                HxField(
                  child: TextFormField(
                    controller: _paid,
                    decoration: InputDecoration(
                      labelText: isExpense ? s.amount : s.cashPaid,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              HxField(
                child: DropdownButtonFormField<String>(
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
              ),
            ],
          ),
          if (!isPaymentCmd &&
              !isStockCmd &&
              !isExpense &&
              !_multi &&
              total != null) ...[
            Hx.gap,
            HxCard(
              children: [
                HxKeyValue(s.total, formatMoney(total)),
                if (paid != null) HxKeyValue(s.cash, formatMoney(paid)),
                if (change > 0)
                  HxKeyValue(
                    s.changeToReturn,
                    formatMoney(change),
                    valueColor: AppColors.due,
                  ),
                if (due != null && due >= 0)
                  HxKeyValue(
                    s.due,
                    formatMoney(due),
                    valueColor: due > 0 ? AppColors.due : AppColors.success,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          HxButton(
            kind: HxButtonKind.filled,
            height: 52,
            label: (isPaymentCmd || isStockCmd) ? s.save : s.continueLabel,
            busy: _savingDirect,
            onPressed: (canContinue && !_savingDirect)
                ? () => (isPaymentCmd || isStockCmd)
                      ? _saveDirectOperation()
                      : _multi
                      ? _continueMulti()
                      : _continueToConfirmation()
                : null,
          ),
          const SizedBox(height: 10),
          HxPair(
            HxButton(
              icon: Icons.mic_none,
              label: s.sayAgain,
              onPressed: () => Navigator.pop(context),
            ),
            HxButton(
              kind: HxButtonKind.white,
              icon: Icons.edit_note,
              label: s.fixYourself,
              // Several products: the bill opens with every line, ready to edit.
              onPressed: _multi
                  ? (_savingDirect ? null : _continueMulti)
                  : () => Navigator.push(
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
                          initialUnitPricePaisa: parseMoneyPaisa(
                            _unitPrice.text,
                          ),
                          initialPaidPaisa: parseMoneyPaisa(_paid.text),
                          initialPaymentMethod: _paymentMethod,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _warning(
    BuildContext context,
    String title,
    String body, {
    bool danger = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: HxNotice(
      tone: danger ? HxTone.danger : HxTone.warning,
      icon: Icons.priority_high,
      title: title,
      body: body,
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
    if (name == null || name.trim().isEmpty) return null;
    final target = name.trim().toLowerCase();
    final active = widget.operations.customers.where((item) => item.isActive);
    return active
            .where((item) => item.name.toLowerCase() == target)
            .firstOrNull
            ?.id ??
        active
            .where((item) {
              final n = item.name.toLowerCase();
              return target.contains(n) || n.contains(target);
            })
            .firstOrNull
            ?.id;
  }

  String? _findSupplierId(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final target = name.trim().toLowerCase();
    final active = widget.operations.suppliers.where((item) => item.isActive);
    return active
            .where((item) => item.name.toLowerCase() == target)
            .firstOrNull
            ?.id ??
        active
            .where((item) {
              final n = item.name.toLowerCase();
              return target.contains(n) || n.contains(target);
            })
            .firstOrNull
            ?.id;
  }

  String? _findProductId(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final target = name.trim().toLowerCase();
    final active = widget.operations.products;
    return active
            .where((item) => item.name.toLowerCase() == target)
            .firstOrNull
            ?.id ??
        active
            .where((item) {
              final n = item.name.toLowerCase();
              return target.contains(n) || n.contains(target);
            })
            .firstOrNull
            ?.id;
  }

  /// One weak match and a one-word name ("চাল" for "Test Rice") is preselected; the card shows it.
  /// Not when the spoken unit cannot be converted (৫০ কেজি into a product counted in বস্তা).
  String? _soleCandidate(VoiceTransactionResponse r) => _soleFor(
    [for (final c in r.productCandidates) c.id],
    r.spokenProductName,
    r.unit,
  );

  String? _soleFor(List<String> ids, String? spoken, String? unit) {
    if (ids.length != 1 || (spoken ?? '').trim().contains(' ')) return null;
    final product = widget.operations.products
        .where((p) => p.id == ids.single)
        .firstOrNull;
    if (product == null) return null;
    return unit == null || unitFactor(product, unit) != null
        ? product.id
        : null;
  }

  Product? get _product =>
      widget.operations.products.where((p) => p.id == _productId).firstOrNull;

  /// The unit as shown: the product's own name for it when they match ("kg" said, "কেজি" stocked).
  String _labelFor(Product? product, String? unit) {
    if (unit == null || unit.isEmpty) {
      return product?.unit ?? (AppStrings.of(context).isBn ? 'পিস' : 'piece');
    }
    if (product != null) {
      for (final choice in unitChoicesFor(product)) {
        if (unitCode(choice) == unitCode(unit)) return choice;
      }
    }
    final code = unitCode(unit);
    return AppStrings.of(context).isBn ? (bnUnitLabels[code] ?? unit) : code;
  }

  bool get _multi => widget.response.items.length > 1;

  /// The shop's product for a spoken line, if any.
  Product? _itemProduct(VoiceItem item) {
    final id =
        item.productId ??
        _soleFor(item.candidateIds, item.spokenProductName, item.unit);
    return widget.operations.products.where((p) => p.id == id).firstOrNull;
  }

  /// Sum of the priced lines; null while any line still has no price.
  int? _multiTotal() {
    var sum = 0;
    for (final item in widget.response.items) {
      final price = _itemPrice(item);
      if (price == null) return null;
      sum += (item.quantity * price).round();
    }
    return sum;
  }

  /// (message, blocks saving): the spoken unit cannot be converted to the stock unit, or a sale needs
  /// more than is in stock.
  (String, bool)? _itemNote(AppStrings s, VoiceItem item) {
    final product = _itemProduct(item);
    if (product == null) return null;
    if (!product.isActive) {
      return _rawKind == 'purchase'
          ? (s.turnsOnWhenBought, false)
          : (s.productOffForSale, true);
    }
    final spoken = _labelFor(product, item.unit);
    final factor = unitFactor(product, spoken);
    if (factor == null) return (s.unitMismatch(product.unit, spoken), true);
    if (_rawKind == 'sale' && item.quantity * factor > product.stock) {
      return (s.lowStockBody('${formatQuantity(product.stock)} ${product.unit}'), false);
    }
    return null;
  }

  /// Typed prices for bill lines that have none, by line.
  final Map<VoiceItem, TextEditingController> _linePrices = {};

  TextEditingController _linePriceCtrl(VoiceItem item) =>
      _linePrices.putIfAbsent(item, TextEditingController.new);

  /// A line can take a typed price when it has none and its unit is not the blocking mismatch.
  bool _canTypePrice(VoiceItem item) {
    if (_spokenOrStockPrice(item) != null) return false;
    final product = _itemProduct(item);
    return product == null || unitFactor(product, item.unit ?? product.unit) != null;
  }

  /// Spoken price, else the stock price, else what the shopkeeper typed on the line.
  int? _itemPrice(VoiceItem item) {
    final known = _spokenOrStockPrice(item);
    if (known != null) return known;
    final typed = parseMoneyPaisa(_linePrices[item]?.text ?? '');
    return _canTypePrice(item) && (typed ?? 0) > 0 ? typed : null;
  }

  /// Spoken price, else the stock price in the spoken unit (বিক্রয় মূল্য for a sale, ক্রয় মূল্য for a purchase).
  int? _spokenOrStockPrice(VoiceItem item) {
    if ((item.unitPricePaisa ?? 0) > 0) return item.unitPricePaisa;
    final product = _itemProduct(item);
    if (product == null) return null;
    final factor = unitFactor(product, item.unit ?? product.unit);
    final price = _rawKind == 'purchase'
        ? product.purchasePricePaisa
        : product.sellingPricePaisa;
    return factor == null || price <= 0 ? null : (price * factor).round();
  }

  /// Unspoken price comes from the product; unspoken payment means paid in full.
  void _fillFromProduct() {
    final product = _product;
    final factor = product == null
        ? null
        : unitFactor(product, _labelFor(product, _unit));
    final known = product == null || factor == null
        ? 0
        : ((_rawKind == 'purchase'
                      ? product.purchasePricePaisa
                      : product.sellingPricePaisa) *
                  factor)
              .round();
    if (known > 0 && _unitPrice.text.trim().isEmpty) {
      _unitPrice.text = (known / 100).toStringAsFixed(2);
    }
    // "২ কেজি চাল নিল ২০০ টাকা দিল": 200 is the money handed over; the goods cost the stock price.
    if (!_priceChecked && known > 0 && _totalFromPaid) {
      _priceChecked = true;
      _unitPrice.text = (known / 100).toStringAsFixed(2);
    }
    final quantity = parseQuantity(_quantity.text);
    final unitPrice = parseMoneyPaisa(_unitPrice.text);
    // "৫ কেজি ডাল ১০০ টাকায়": 100 in all or 100 a kg? Take whichever is nearer the product's price.
    if (!_priceChecked &&
        known > 0 &&
        widget.response.priceFromTotal &&
        quantity != null &&
        quantity > 1 &&
        unitPrice != null) {
      _priceChecked = true;
      final spoken = (unitPrice * quantity).round();
      double off(num x) => x > known ? x / known : known / x;
      if (off(spoken) < off(unitPrice)) {
        _unitPrice.text = (spoken / 100).toStringAsFixed(2);
        _paid.clear(); // was filled for the old reading; refilled below
      }
    }
    final price = parseMoneyPaisa(_unitPrice.text);
    if (!_multi &&
        _paid.text.trim().isEmpty &&
        (_rawKind == 'sale' || _rawKind == 'purchase') &&
        quantity != null &&
        price != null) {
      _paid.text = ((quantity * price).round() / 100).toStringAsFixed(2);
    }
  }

  /// Adds what was said but is not in the shop yet. A sold new product gets the sold
  /// quantity as opening stock (it was on the shelf, never entered); a bought one starts at 0
  /// and the purchase adds the stock.
  Future<void> _addSpokenRecords() async {
    await _addSpokenParty();
    final ops = widget.operations;
    final name = (_spokenProduct ?? '').trim();
    if ((_rawKind == 'sale' || _rawKind == 'purchase') &&
        _productId == null &&
        name.isNotEmpty) {
      final quantity = parseQuantity(_quantity.text)!;
      final price = parseMoneyPaisa(_unitPrice.text)!;
      _productId = (await ops.saveProduct(
        Product(
          id: newClientId(),
          name: name,
          category: 'General',
          unit: _labelFor(null, _unit),
          purchasePricePaisa: price,
          sellingPricePaisa: price,
          minimumStock: 0,
        ),
        openingStock: _rawKind == 'sale' ? quantity : 0,
      )).id;
    }
  }

  Future<void> _addSpokenParty() async {
    final ops = widget.operations;
    final party = (_spokenCustomer ?? '').trim();
    final toCustomer = _rawKind == 'sale' || _rawKind == 'customer_payment';
    final toSupplier = _rawKind == 'purchase' || _rawKind == 'supplier_payment';
    if (toCustomer && _customerId == null && party.isNotEmpty) {
      _customerId = (await ops.saveCustomer(
        Customer(id: newClientId(), name: party),
      )).id;
    }
    if (toSupplier && _supplierId == null && party.isNotEmpty) {
      _supplierId = (await ops.supplierNamed(party)).id;
    }
  }

  Future<void> _quickAddProductDialog() async {
    final s = AppStrings.of(context);
    final nameCtrl = TextEditingController(
      text: widget.response.productName ?? '',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.isBn ? 'নতুন পণ্য যোগ করুন' : 'Add Product'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(labelText: s.productName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: Text(s.save),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (name == null || name.isEmpty) return;
    final price = parseMoneyPaisa(_unitPrice.text) ?? 0;
    final stored = await widget.operations.saveProduct(
      Product(
        id: newClientId(),
        name: name,
        category: 'General',
        unit: 'kg',
        purchasePricePaisa: price,
        sellingPricePaisa: price > 0 ? price : 100,
        minimumStock: 0,
      ),
    );
    if (mounted) {
      setState(() {
        _productId = stored.id;
        _fillFromProduct();
      });
    }
  }

  Future<void> _quickAddCustomerDialog() async {
    final s = AppStrings.of(context);
    final nameCtrl = TextEditingController(text: _spokenCustomer ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.isBn ? 'নতুন গ্রাহক যোগ করুন' : 'Add Customer'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(labelText: s.customer),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: Text(s.save),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (name == null || name.isEmpty) return;
    final stored = await widget.operations.saveCustomer(
      Customer(id: newClientId(), name: name),
    );
    if (mounted) setState(() => _customerId = stored.id);
  }

  Future<void> _reverifyTranscript() async {
    final text = _transcript.text.trim();
    if (text.isEmpty || widget.dataSource == null) return;
    setState(() => _reverifying = true);
    try {
      final parsed = await widget.dataSource!.parseText(text);
      if (!mounted) return;
      setState(() {
        _rawKind = parsed.rawKind ?? (parsed.kind?.name ?? 'sale');
        _kind = parsed.kind ?? TransactionKind.sale;
        _confidence = parsed.confidence;
        _lowConfidenceReviewed = false;
        _customerId = _findCustomerId(parsed.customerName);
        _supplierId = _findSupplierId(parsed.customerName);
        _spokenCustomer = parsed.customerName ?? parsed.spokenCustomerName;
        _spokenProduct = parsed.spokenProductName;
        _unit = parsed.unit;
        _priceChecked = false;
        _totalFromPaid = parsed.totalFromPaid;
        _productId =
            _findProductId(parsed.productName) ?? _soleCandidate(parsed);
        _quantity.text = parsed.quantity?.toString() ?? '';
        _expenseCategory.text = text;
        _unitPrice.text = parsed.unitPricePaisa == null
            ? ''
            : (parsed.unitPricePaisa! / 100).toStringAsFixed(2);
        _paid.text = parsed.paidPaisa == null
            ? ''
            : (parsed.paidPaisa! / 100).toStringAsFixed(2);
        _fillFromProduct();
      });
    } finally {
      if (mounted) setState(() => _reverifying = false);
    }
  }

  Future<void> _saveDirectOperation() async {
    setState(() => _savingDirect = true);
    try {
      if (_rawKind == 'customer_payment' || _rawKind == 'supplier_payment') {
        await _addSpokenParty();
        final direction = _rawKind == 'supplier_payment'
            ? PaymentDirection.supplierPayment
            : PaymentDirection.customerReceipt;
        final partyId = _rawKind == 'supplier_payment'
            ? _supplierId!
            : _customerId!;
        final amount = parseMoneyPaisa(_paid.text)!;
        await widget.operations.recordPayment(
          direction: direction,
          partyId: partyId,
          amountPaisa: amount,
          method: _paymentMethod,
          reference: '',
          note: _transcript.text.trim(),
        );
      } else if (_rawKind == 'stock_adjust') {
        final product = widget.operations.products.firstWhere(
          (p) => p.id == _productId,
        );
        final delta = parseQuantity(_quantity.text)!;
        final nextStock = (product.stock - delta).clamp(0.0, double.infinity);
        await widget.operations.adjustStock(
          product.id,
          actualStock: nextStock,
          reason: 'wastage',
          note: _transcript.text.trim(),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).isBn ? 'সংরক্ষিত হয়েছে' : 'Saved',
          ),
        ),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _savingDirect = false);
    }
  }

  /// Said in any unit the product converts to; stock and prices are kept in the product's unit.
  TransactionItemDraft _itemInStockUnits() {
    final product = _product!;
    final factor = unitFactor(product, _labelFor(product, _unit)) ?? 1;
    return TransactionItemDraft(
      productId: product.id,
      quantity: parseQuantity(_quantity.text)! * factor,
      unitPricePaisa: (parseMoneyPaisa(_unitPrice.text)! / factor).round(),
    );
  }

  /// Several products in one entry: add what is new, then open the bill with one line each.
  Future<void> _continueMulti() async {
    final ops = widget.operations;
    final isBn = AppStrings.of(context).isBn;
    setState(() => _savingDirect = true);
    final lines = <BillLine>[];
    try {
      await _addSpokenParty();
      for (final item in widget.response.items) {
        final price = _itemPrice(item) ?? 0;
        var product = _itemProduct(item);
        // Unknown and unpriced: left for the shopkeeper to add on the bill.
        if (product == null && price <= 0) continue;
        if (product == null) {
          final code = unitCode(item.unit ?? 'piece');
          product = await ops.saveProduct(
            Product(
              id: newClientId(),
              name: item.spokenProductName!.trim(),
              category: 'General',
              unit: isBn ? (bnUnitLabels[code] ?? code) : code,
              purchasePricePaisa: price,
              sellingPricePaisa: price,
              minimumStock: 0,
            ),
            openingStock: _rawKind == 'sale' ? item.quantity : 0,
          );
        }
        String label = product.unit;
        for (final choice in unitChoicesFor(product)) {
          if (unitCode(choice) == unitCode(item.unit ?? product.unit)) {
            label = choice;
          }
        }
        lines.add(
          BillLine(
            product,
            quantity: item.quantity,
            pricePaisa: price > 0 ? price : null,
            unit: label,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingDirect = false);
    }
    if (!mounted) {
      for (final line in lines) {
        line.dispose();
      }
      return;
    }
    final total = lines.fold(0, (sum, l) => sum + l.totalPaisa);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ManualTransactionScreen(
          operations: ops,
          initialKind: _kind,
          initialCustomerId: _kind == TransactionKind.sale ? _customerId : null,
          initialSupplierId: _kind == TransactionKind.purchase
              ? _supplierId
              : null,
          // Change handed back is not income: at most the bill total counts as paid; less leaves a due.
          initialPaidPaisa: (parseMoneyPaisa(_paid.text) ?? total).clamp(0, total),
          initialPaymentMethod: _paymentMethod,
          initialLines: lines,
        ),
      ),
    );
  }

  Future<void> _continueToConfirmation() async {
    setState(() => _savingDirect = true);
    try {
      await _addSpokenRecords();
    } finally {
      if (mounted) setState(() => _savingDirect = false);
    }
    if (!mounted) return;
    final isExpense = _rawKind == 'expense';
    final handed = parseMoneyPaisa(_paid.text)!;
    final quantity = parseQuantity(_quantity.text);
    final price = parseMoneyPaisa(_unitPrice.text);
    // Change given back is not income: only the goods' value is recorded as paid.
    final paid = isExpense || quantity == null || price == null
        ? handed
        : handed.clamp(0, (quantity * price).round());
    final draft = TransactionDraft(
      clientId: _clientId,
      kind: _kind,
      items: [if (!isExpense) _itemInStockUnits()],
      expenseCategory: isExpense ? _expenseCategory.text.trim() : '',
      expenseAmountPaisa: isExpense ? paid : 0,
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

/// The matched product as it will be billed: picture, "চাল › মিনিকেট", stock and line total.
class _VoiceProductCard extends StatelessWidget {
  const _VoiceProductCard({
    required this.product,
    required this.quantity,
    required this.unitPricePaisa,
  });

  final Product product;
  final double? quantity;
  final int? unitPricePaisa;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = product;
    final total = quantity == null || unitPricePaisa == null
        ? null
        : (quantity! * unitPricePaisa!).round();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ProductThumb(p, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: p.baseName.isEmpty
                    ? p.name
                    : '${p.baseName} › ${p.variant}',
                style: Hx.section.copyWith(fontSize: 16),
                children: [
                  TextSpan(
                    text:
                        '  ${s.inStockNow('${formatQuantity(p.stock)} ${p.unit}')}',
                    style: Hx.body.copyWith(fontSize: 13),
                  ),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (total != null)
            Text(
              formatMoney(total),
              style: Hx.amount.copyWith(fontSize: 18, color: AppColors.primary),
            ),
        ],
      ),
    );
  }
}
