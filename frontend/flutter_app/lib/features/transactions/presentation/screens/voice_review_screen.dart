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
              paid >= 0 &&
              paid <= total);
    final lowConfidence = _confidence < 0.7;
    final needsProduct = !isPaymentCmd && !isExpense;
    final isTrade = _rawKind == 'sale' || _rawKind == 'purchase';
    // Said but not in the shop yet: added when the merchant continues.
    final newProduct =
        isTrade && _productId == null && (_spokenProduct ?? '').isNotEmpty;
    final newParty =
        isTrade && !hasParty && (_spokenCustomer ?? '').trim().isNotEmpty;
    final canContinue =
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
    final unknownProduct = needsProduct && _productId == null && !newProduct;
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
          if (newProduct || newParty)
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
                    subtitle: [
                      'ID ${customer.id.length > 8 ? customer.id.substring(0, 8) : customer.id}',
                      if (customer.phone.isNotEmpty) customer.phone,
                    ].join(' · '),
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
              if (needsProduct) ...[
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
                          child: Text(product.name),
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
                            child: Text(supplier.name),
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
                            child: Text(customer.name),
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
              if (!isPaymentCmd && !isExpense)
                HxField(
                  child: QuantityStepper(
                    label: s.quantity,
                    controller: _quantity,
                    onChanged: () => setState(() {}),
                    validator: (_) => null,
                  ),
                ),
              if (!isPaymentCmd && !isStockCmd && !isExpense) ...[
                HxField(
                  child: TextFormField(
                    controller: _unitPrice,
                    decoration: InputDecoration(
                      labelText: isPurchase ? s.purchasePrice : s.sellingPrice,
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
          if (!isPaymentCmd && !isStockCmd && !isExpense && total != null) ...[
            Hx.gap,
            HxCard(
              children: [
                HxKeyValue(s.total, formatMoney(total)),
                if (paid != null) HxKeyValue(s.cash, formatMoney(paid)),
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
    final active = widget.operations.products.where((item) => item.isActive);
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
  /// Not when the spoken unit differs (50 কেজি into a product counted in বস্তা would corrupt stock).
  String? _soleCandidate(VoiceTransactionResponse r) {
    if (r.productCandidates.length != 1 ||
        (r.spokenProductName ?? '').trim().contains(' ')) {
      return null;
    }
    final id = r.productCandidates.single.id;
    final unit = widget.operations.products
        .where((p) => p.id == id)
        .firstOrNull
        ?.unit
        .trim()
        .toLowerCase();
    const codes = {
      'কেজি': 'kg',
      'লিটার': 'litre',
      'পিস': 'piece',
      'টি': 'piece',
      'বস্তা': 'sack',
      'প্যাকেট': 'packet',
      'ডজন': 'dozen',
      'বক্স': 'box',
    };
    final sameUnit =
        r.unit == null || unit == null || (codes[unit] ?? unit) == r.unit;
    return sameUnit ? id : null;
  }

  /// Unspoken price comes from the product; unspoken payment means paid in full.
  void _fillFromProduct() {
    final product = widget.operations.products
        .where((p) => p.id == _productId)
        .firstOrNull;
    if (product != null && _unitPrice.text.trim().isEmpty) {
      final price = _rawKind == 'purchase'
          ? product.purchasePricePaisa
          : product.sellingPricePaisa;
      if (price > 0) _unitPrice.text = (price / 100).toStringAsFixed(2);
    }
    final quantity = parseQuantity(_quantity.text);
    final unitPrice = parseMoneyPaisa(_unitPrice.text);
    if (_paid.text.trim().isEmpty &&
        (_rawKind == 'sale' || _rawKind == 'purchase') &&
        quantity != null &&
        unitPrice != null) {
      _paid.text = ((quantity * unitPrice).round() / 100).toStringAsFixed(2);
    }
  }

  /// Adds what was said but is not in the shop yet. A sold new product gets the sold
  /// quantity as opening stock (it was on the shelf, never entered); a bought one starts at 0
  /// and the purchase adds the stock.
  Future<void> _addSpokenRecords() async {
    final ops = widget.operations;
    final party = (_spokenCustomer ?? '').trim();
    if (_rawKind == 'sale' && _customerId == null && party.isNotEmpty) {
      _customerId = (await ops.saveCustomer(
        Customer(id: newClientId(), name: party),
      )).id;
    }
    if (_rawKind == 'purchase' && _supplierId == null && party.isNotEmpty) {
      _supplierId = (await ops.saveSupplier(
        Supplier(id: newClientId(), name: party),
      )).id;
    }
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
          unit: widget.response.unit ?? 'piece',
          purchasePricePaisa: price,
          sellingPricePaisa: price,
          minimumStock: 0,
        ),
        openingStock: _rawKind == 'sale' ? quantity : 0,
      )).id;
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

  Future<void> _continueToConfirmation() async {
    setState(() => _savingDirect = true);
    try {
      await _addSpokenRecords();
    } finally {
      if (mounted) setState(() => _savingDirect = false);
    }
    if (!mounted) return;
    final isExpense = _rawKind == 'expense';
    final paid = parseMoneyPaisa(_paid.text)!;
    final draft = TransactionDraft(
      clientId: _clientId,
      kind: _kind,
      items: [
        if (!isExpense)
          TransactionItemDraft(
            productId: _productId!,
            quantity: parseQuantity(_quantity.text)!,
            unitPricePaisa: parseMoneyPaisa(_unitPrice.text)!,
          ),
      ],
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
