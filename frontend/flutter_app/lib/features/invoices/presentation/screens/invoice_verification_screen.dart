import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/data/services/voice_recorder.dart';
import '../../../transactions/presentation/widgets/product_picker_sheet.dart';
import '../../data/datasources/invoice_ocr_data_source.dart';
import '../../data/models/invoice_extraction.dart';

/// Opens the final confirmation for [draft]; [beforeSave] books it on the server invoice record first.
typedef ConfirmInvoiceDraft = void Function(
  TransactionDraft draft,
  Future<void> Function()? beforeSave,
);

/// Server refusals that must stop the save; anything else (offline, unsynced product) saves locally.
const _blockingErrors = {'ERR-OCR-013', 'ERR-OCR-016', 'ERR-TRANS-018'};

/// SCR-AI-04 — FR-OCR-02, FR-OCR-03, RA-09. No inventory or purchase write occurs before confirmation.
class InvoiceVerificationScreen extends StatefulWidget {
  const InvoiceVerificationScreen({
    super.key,
    required this.operations,
    required this.extraction,
    required this.onConfirmDraft,
    this.dataSource = const DemoInvoiceOcrDataSource(),
    this.recorder,
  });

  final MerchantOperationsController operations;
  final InvoiceExtraction extraction;
  final ConfirmInvoiceDraft onConfirmDraft;
  final InvoiceOcrDataSource dataSource;
  final VoiceRecorder? recorder;

  @override
  State<InvoiceVerificationScreen> createState() =>
      _InvoiceVerificationScreenState();
}

class _InvoiceVerificationScreenState extends State<InvoiceVerificationScreen> {
  late final TextEditingController _invoiceNumber = TextEditingController(
    text: widget.extraction.invoiceNumber,
  );
  late final TextEditingController _invoiceDate = TextEditingController(
    text: _dateText(widget.extraction.invoiceDate),
  );
  late final List<_InvoiceLineFields> _lines = [
    for (final (i, line) in widget.extraction.lines.indexed)
      _InvoiceLineFields(
        ocrIndex: i,
        ocrName: line.productName,
        quantity: line.quantity.toString(),
        purchasePrice: (line.purchasePricePaisa / 100).toStringAsFixed(2),
        sellingPrice: '',
        // The server's catalogue match first; when it saw several fits, the merchant picks (no local guess).
        productId:
            line.matchedProductId ??
            (line.candidates.isEmpty ? _findProductId(line.productName) : null),
        writtenUnit: line.unit,
        candidates: line.candidates,
        calculatedTotal: line.calculatedTotal,
        writtenTotalPaisa: line.expectedTotalPaisa == null
            ? null
            : line.writtenTotalPaisa,
      ),
  ];
  late String? _supplierId = _findSupplierId(widget.extraction.supplierName);
  // Sale mode (the shop's own memo to a customer): null = not chosen yet, '' = walk-in.
  late String? _customerId = _findCustomerId(
    widget.extraction.customerName,
    widget.extraction.customerPhone,
  );
  late final bool _customerByPhone =
      _customerId != null &&
      _customerId!.isNotEmpty &&
      _phoneOf(widget.extraction.customerPhone).isNotEmpty &&
      _findCustomerId('', widget.extraction.customerPhone) == _customerId &&
      _findCustomerId(widget.extraction.customerName, '') != _customerId;
  static const _walkIn = '';
  bool get _isSale => _documentType == 'SALES_INVOICE';
  late String _paymentMethod = switch (widget.extraction.paymentMethod) {
    'BANK' || 'MOBILE_BANKING' => widget.extraction.paymentMethod!,
    'CARD' => 'OTHER',
    _ => 'CASH',
  };
  late String _documentType = widget.extraction.documentType;
  // Prefilled only from a printed amount: an unknown paid amount stays empty, never 0.
  late final TextEditingController _paid = TextEditingController(
    text: widget.extraction.paidPaisa == null
        ? ''
        : (widget.extraction.paidPaisa! / 100).toStringAsFixed(2),
  );
  late InvoiceExtraction _extraction = widget.extraction;
  late final _discount = _moneyField(widget.extraction.discountPaisa);
  late final _tax = _moneyField(widget.extraction.taxPaisa);
  late final _charges = _moneyField(widget.extraction.chargesPaisa);

  static TextEditingController _moneyField(int? paisa) => TextEditingController(
    text: paisa == null ? '' : (paisa / 100).toStringAsFixed(2),
  );

  /// Empty means none printed; anything else must be a valid amount.
  int? _adjustment(TextEditingController c) =>
      c.text.trim().isEmpty ? 0 : parseMoneyPaisa(c.text);
  Map<String, dynamic>? _shownRegion;
  final _voiceText = TextEditingController();
  late final VoiceRecorder _mic = widget.recorder ?? RecordVoiceRecorder();
  bool _recording = false;
  bool _explaining = false;
  String? _voiceError;
  // Stable per review so a retried save cannot create a second record.
  final _clientId = newClientId();

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _invoiceDate.dispose();
    _paid.dispose();
    _voiceText.dispose();
    _discount.dispose();
    _tax.dispose();
    _charges.dispose();
    if (_recording) _mic.cancel();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final products = widget.operations.products
        .where((item) => item.isActive)
        .toList();
    final suppliers = widget.operations.suppliers
        .where((item) => item.isActive)
        .toList();
    final total = _totalPaisa();
    final paid = parseMoneyPaisa(_paid.text);
    final due = total == null || paid == null ? null : total - paid;
    final customers = widget.operations.customers
        .where((item) => item.isActive)
        .toList();
    final errorId = _validate(products, suppliers, customers, total, paid);

    return Scaffold(
      appBar: AppBar(title: Text(s.invoiceReview)),
      body: HxPage(
        spacing: 12,
        children: [
          HxNotice(
            tone: HxTone.info,
            icon: Icons.smart_toy_outlined,
            title: s.aiReadThis((widget.extraction.confidence * 100).round()),
          ),
          if (widget.dataSource.isDemonstration)
            HxNotice(tone: HxTone.info, title: s.demoExtractionNotice),
          for (final code in widget.extraction.warnings)
            HxNotice(tone: HxTone.warning, title: s.ocrWarning(code)),
          for (final code in _extraction.voice?['warnings'] as List? ?? [])
            HxNotice(tone: HxTone.warning, title: s.ocrWarning('$code')),
          for (final c
              in (_extraction.voice?['conflicts'] as List? ?? []).cast<Map>())
            HxNotice(
              tone: HxTone.danger,
              title: s.voiceConflict(
                '${c['field']}',
                _show(c['document']),
                _show(c['voice']),
              ),
            ),
          if (_extraction.imageBytes != null &&
              !_extraction.isPdf &&
              _extraction.imageWidth != null &&
              _extraction.imageHeight != null)
            _pageWithRegion()
          else if (widget.extraction.imagePath != null && !_extraction.isPdf)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: kIsWeb
                  ? Image.network(
                      widget.extraction.imagePath!,
                      height: 220,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => SizedBox(
                        height: 160,
                        child: Center(child: Text(s.error('ERR-OCR-001'))),
                      ),
                    )
                  : Image.file(
                      File(widget.extraction.imagePath!),
                      height: 220,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => SizedBox(
                        height: 160,
                        child: Center(child: Text(s.error('ERR-OCR-001'))),
                      ),
                    ),
            ),
          if (_shownRegion != null)
            Text(
              s.readFromLine('${_shownRegion!['text']}'),
              style: Hx.subtitle,
            ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _documentType,
            decoration: InputDecoration(labelText: s.documentTypeLabel),
            items: [
              for (final code in {
                _documentType,
                widget.extraction.documentType,
                ...widget.extraction.documentTypeCandidates,
                'PURCHASE_INVOICE',
                'SALES_INVOICE',
              })
                DropdownMenuItem(
                  value: code,
                  child: Text(
                    s.documentTypeName(code),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) =>
                setState(() => _documentType = value ?? _documentType),
          ),
          HxSection(s.invoiceInfo),
          TextFormField(
            controller: _invoiceNumber,
            decoration: InputDecoration(
              labelText: s.invoiceNumber,
              suffixIcon: _sourceButton(s, 'invoice_number'),
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: _invoiceDate,
            decoration: InputDecoration(
              labelText: s.invoiceDate,
              hintText: s.enterInvoiceDateHint,
              suffixIcon: _sourceButton(s, 'invoice_date'),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_isSale)
            ..._customerSection(s, customers)
          else ...[
            DropdownButtonFormField<String>(
              key: ValueKey(_supplierId),
              initialValue: _supplierId,
              decoration: InputDecoration(
                labelText: s.supplier,
                suffixIcon: _sourceButton(s, 'supplier_name'),
                helperText:
                    _supplierId == null &&
                        widget.extraction.supplierName.isNotEmpty
                    ? 'OCR: ${widget.extraction.supplierName}'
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
            if (_supplierId == null) ...[
              _warning(context, s.chooseSupplier, 'ERR-OCR-011'),
              if (widget.extraction.supplierName.trim().isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _quickAddSupplier(
                      widget.extraction.supplierName.trim(),
                    ),
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: Text(
                      s.isBn
                          ? '+ "${widget.extraction.supplierName.trim()}" সরবরাহকারী যোগ করুন'
                          : '+ Add "${widget.extraction.supplierName.trim()}"',
                    ),
                  ),
                ),
            ],
          ],
          HxSection(s.invoiceLines),
          for (var i = 0; i < _lines.length; i++)
            _lineCard(context, s, products, i, _lines[i]),
          if (_lines.isEmpty)
            _warning(context, s.error('ERR-OCR-011'), 'ERR-OCR-011'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _lines.add(
                  _InvoiceLineFields(
                    quantity: '1',
                    purchasePrice: '',
                    sellingPrice: '',
                    productId: null,
                  ),
                );
              }),
              icon: const Icon(Icons.add),
              label: Text(s.addItem),
            ),
          ),
          for (final (controller, label, field) in [
            (_discount, s.discount, 'discount_paisa'),
            (_tax, s.vatTax, 'tax_paisa'),
            (_charges, s.otherCharges, 'charges_paisa'),
          ])
            TextFormField(
              controller: controller,
              decoration: InputDecoration(
                labelText: label,
                suffixIcon: _sourceButton(s, field),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          TextFormField(
            controller: _paid,
            decoration: InputDecoration(
              labelText: s.invoicePaidAmount,
              suffixIcon: _sourceButton(s, 'paid_paisa'),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (total != null)
            HxCard(
              children: [
                if (total != _itemsPaisa())
                  HxKeyValue(s.itemsTotal, formatMoney(_itemsPaisa() ?? 0)),
                HxKeyValue(s.total, formatMoney(total)),
                if (widget.extraction.totalPaisa != null)
                  HxKeyValue(
                    s.memoGrandTotal,
                    formatMoney(widget.extraction.totalPaisa!),
                  ),
                if (due != null && due >= 0)
                  HxKeyValue(
                    _isSale ? s.customerDueForMemo : s.totalDueForInvoice,
                    formatMoney(due),
                    valueColor: due > 0 ? AppColors.due : AppColors.success,
                  ),
              ],
            ),
          DropdownButtonFormField<String>(
            key: ValueKey(_paymentMethod),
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
          if (!widget.dataSource.isDemonstration && _extraction.id != null)
            ..._explainSection(s),
          if (total != null &&
              widget.extraction.totalPaisa != null &&
              total != widget.extraction.totalPaisa)
            HxNotice(
              tone: HxTone.warning,
              title: s.memoTotalDiffers(
                formatMoney(widget.extraction.totalPaisa!),
              ),
            ),
          if (_isSale &&
              widget.extraction.previousDuePaisa != null &&
              _customerId != null &&
              _customerId!.isNotEmpty)
            HxNotice(
              tone: HxTone.info,
              title: s.memoOldBalance(
                formatMoney(widget.extraction.previousDuePaisa!),
                formatMoney(
                  customers
                          .where((c) => c.id == _customerId)
                          .firstOrNull
                          ?.duePaisa ??
                      0,
                ),
              ),
            ),
          if (errorId != null) _warning(context, s.error(errorId), errorId),
          Text(
            _isSale ? s.confirmSaleNote : s.confirmUpdatesNote,
            style: Hx.subtitle,
          ),
          HxButton(
            kind: HxButtonKind.filled,
            label: _isSale ? s.confirmSale : s.confirmToStock,
            onPressed: errorId == null ? _confirm : null,
          ),
          HxButton(
            icon: Icons.photo_camera_outlined,
            label: s.rejectInvoice,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _lineCard(
    BuildContext context,
    AppStrings s,
    List<Product> products,
    int index,
    _InvoiceLineFields line,
  ) => HxCard(
    // Keyed so a removed row does not leave its dropdown state on the next one.
    key: ObjectKey(line),
    divided: false,
    padding: const EdgeInsets.all(14),
    children: [
      Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  s.productNumber(index + 1),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const Spacer(),
              if (line.ocrIndex != null)
                ?_sourceButton(s, 'lines', line: line.ocrIndex),
              IconButton(
                tooltip: s.remove,
                icon: const Icon(Icons.delete_outline, size: 20),
                color: AppColors.due,
                onPressed: () {
                  setState(() => _lines.remove(line));
                  // Dispose after the frame: the removed fields still hold these controllers until then.
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => line.dispose(),
                  );
                },
              ),
            ],
          ),
          DropdownButtonFormField<String>(
            initialValue: line.productId,
            decoration: InputDecoration(
              labelText: s.productName,
              helperText: line.productId == null && line.ocrName.isNotEmpty
                  ? 'OCR: ${line.ocrName}'
                  : null,
            ),
            items: [
              for (final product in products)
                DropdownMenuItem(value: product.id, child: Text(product.name)),
            ],
            onChanged: (value) => setState(() {
              line.productId = value;
              line.chosenUnit = null;
            }),
          ),
          if (line.productId == null && line.candidates.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final (id, name) in line.candidates)
                  if (products.any((p) => p.id == id))
                    ActionChip(
                      label: Text(name),
                      onPressed: () => setState(() => line.productId = id),
                    ),
              ],
            ),
          if (line.productId == null && line.ocrName.trim().isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _quickAddProduct(line),
                icon: const Icon(Icons.add_box_outlined, size: 18),
                label: Text(
                  s.isBn
                      ? '+ "${line.ocrName.trim()}" পণ্য যোগ করুন'
                      : '+ Add "${line.ocrName.trim()}"',
                ),
              ),
            ),
          if (line.productId == null)
            _warning(context, s.chooseProduct, 'ERR-OCR-008'),
          ?_unitField(s, products, line),
          TextFormField(
            controller: line.quantity,
            decoration: InputDecoration(
              labelText: s.quantity,
              helperText: _baseText(products, line),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: line.purchasePrice,
            decoration: InputDecoration(
              labelText: _isSale ? s.unitPrice : s.purchasePrice,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          // A sale books the memo's price; the product's selling price is left as it is.
          if (!_isSale)
            TextFormField(
              controller: line.sellingPrice,
              decoration: InputDecoration(labelText: s.sellingPrice),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          if (_isSale) ?_stockNotice(s, products, line),
          HxKeyValue(
            _isSale ? s.total : '${s.total} · ${s.purchasePrice}',
            formatMoney(_lineTotal(line) ?? 0),
          ),
          if (line.calculatedTotal && line.ocrIndex != null)
            Text(s.totalNotWritten, style: Hx.subtitle),
          if (line.writtenTotalPaisa case final written?
              when written != _lineTotal(line))
            HxNotice(
              tone: HxTone.warning,
              icon: Icons.calculate_outlined,
              title: s.memoAmountDiffers(
                formatMoney(written),
                formatMoney(_lineTotal(line) ?? 0),
              ),
            ),
          Text(s.selectExistingEntity, style: Hx.subtitle),
        ],
      ),
    ],
  );

  Product? _productOf(List<Product> products, _InvoiceLineFields line) =>
      products.where((p) => p.id == line.productId).firstOrNull;

  /// The unit the line is typed in: the merchant's choice, else the memo's unit when this product has it.
  String _unitOf(Product product, _InvoiceLineFields line) {
    final written = line.writtenUnit;
    return line.chosenUnit ??
        (written != null && unitFactor(product, written) != null
            ? written
            : product.unit);
  }

  /// Stock units for the typed quantity (৫ ডজন = 60 পিস); null while it cannot be worked out.
  double? _baseQuantity(Product product, _InvoiceLineFields line) {
    final quantity = parseQuantity(line.quantity.text);
    final factor = unitFactor(product, _unitOf(product, line));
    return quantity == null || factor == null ? null : quantity * factor;
  }

  String? _baseText(List<Product> products, _InvoiceLineFields line) {
    final product = _productOf(products, line);
    if (product == null || unitFactor(product, _unitOf(product, line)) == 1) {
      return null;
    }
    final base = _baseQuantity(product, line);
    return base == null ? null : '= ${_trim(base)} ${product.unit}';
  }

  static String _trim(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

  Widget? _unitField(
    AppStrings s,
    List<Product> products,
    _InvoiceLineFields line,
  ) {
    final product = _productOf(products, line);
    if (product == null) return null;
    final unit = _unitOf(product, line);
    final choices = {...unitChoicesFor(product, purchase: !_isSale), unit};
    final written = line.writtenUnit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('unit-${product.id}-${line.hashCode}'),
          initialValue: unit,
          decoration: InputDecoration(labelText: s.unit),
          items: [
            for (final u in choices) DropdownMenuItem(value: u, child: Text(u)),
          ],
          onChanged: (value) => setState(() => line.chosenUnit = value),
        ),
        // Never read "৫ ডজন" as 5 pieces: a unit this product cannot convert is shown, not dropped.
        if (written != null && unitFactor(product, written) == null)
          HxNotice(
            tone: HxTone.warning,
            icon: Icons.straighten,
            title: s.memoUnitUnknown(written, product.unit),
          ),
      ],
    );
  }

  Widget _warning(BuildContext context, String message, String errorId) {
    final detail = AppStrings.of(context).error(errorId);
    return HxNotice(
      tone: HxTone.warning,
      icon: Icons.warning_amber_outlined,
      title: message,
      body: detail == message ? null : detail,
    );
  }

  int? _lineTotal(_InvoiceLineFields line) {
    final quantity = parseQuantity(line.quantity.text);
    final price = parseMoneyPaisa(line.purchasePrice.text);
    if (quantity == null || price == null) return null;
    return (quantity * price).round();
  }

  /// Items - discount + VAT + charges; null while any amount is incomplete or the result is not positive.
  int? _totalPaisa() {
    final items = _itemsPaisa();
    final discount = _adjustment(_discount);
    final tax = _adjustment(_tax);
    final charges = _adjustment(_charges);
    if (items == null || discount == null || tax == null || charges == null) {
      return null;
    }
    final total = items - discount + tax + charges;
    return total > 0 ? total : null;
  }

  int? _itemsPaisa() {
    if (_lines.isEmpty) return null;
    var total = 0;
    for (final line in _lines) {
      final lineTotal = _lineTotal(line);
      if (lineTotal == null) return null;
      total += lineTotal;
    }
    return total;
  }

  String? _validate(
    List<Product> products,
    List<Supplier> suppliers,
    List<Customer> customers,
    int? total,
    int? paid,
  ) {
    if (_invoiceNumber.text.trim().isEmpty) return 'ERR-OCR-006';
    if (DateTime.tryParse(_invoiceDate.text.trim()) == null) {
      return 'ERR-OCR-007';
    }
    if (_isSale) {
      if (_customerId == null ||
          (_customerId != _walkIn &&
              !customers.any((item) => item.id == _customerId))) {
        return 'ERR-OCR-011';
      }
    } else if (_supplierId == null ||
        !suppliers.any((item) => item.id == _supplierId)) {
      return 'ERR-OCR-011';
    }
    if (_lines.isEmpty) return 'ERR-OCR-011';
    for (final line in _lines) {
      if (line.productId == null ||
          !products.any((item) => item.id == line.productId)) {
        return 'ERR-OCR-008';
      }
      final quantity = parseQuantity(line.quantity.text);
      if (quantity == null || quantity <= 0) return 'ERR-OCR-009';
      final purchase = parseMoneyPaisa(line.purchasePrice.text);
      final selling = parseMoneyPaisa(line.sellingPrice.text);
      if (purchase == null ||
          purchase <= 0 ||
          (!_isSale && (selling == null || selling <= 0))) {
        return 'ERR-OCR-010';
      }
    }
    if (total == null || paid == null || paid < 0 || paid > total) {
      return 'ERR-OCR-011';
    }
    // A walk-in sale has nobody to owe the rest.
    if (_isSale && _customerId == _walkIn && paid < total) {
      return 'ERR-TRANS-004';
    }
    if (_documentType != 'PURCHASE_INVOICE' && !_isSale) return 'ERR-OCR-016';
    return null;
  }

  String? _findSupplierId(String name) {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
    final active = widget.operations.suppliers.where((item) => item.isActive);
    final exact = active.where((item) => item.name.toLowerCase() == target);
    // Pick only when exactly one supplier fits; a guessed party would book the due to the wrong person.
    final matches = exact.isNotEmpty
        ? exact.toList()
        : active.where((item) {
            final n = item.name.toLowerCase();
            return target.contains(n) || n.contains(target);
          }).toList();
    return matches.length == 1 ? matches.single.id : null;
  }

  static String _phoneOf(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 11 ? digits.substring(digits.length - 11) : '';
  }

  /// One exact mobile number match, else exactly one name match; never a guess between two people.
  String? _findCustomerId(String name, String phone) {
    final active = widget.operations.customers.where((item) => item.isActive);
    final number = _phoneOf(phone);
    if (number.isNotEmpty) {
      final byPhone = active
          .where((item) => _phoneOf(item.phone) == number)
          .toList();
      if (byPhone.length == 1) return byPhone.single.id;
    }
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
    final exact = active.where((item) => item.name.toLowerCase() == target);
    final matches = exact.isNotEmpty
        ? exact.toList()
        : active.where((item) {
            final n = item.name.toLowerCase();
            return target.contains(n) || n.contains(target);
          }).toList();
    return matches.length == 1 ? matches.single.id : null;
  }

  List<Widget> _customerSection(AppStrings s, List<Customer> customers) {
    final name = widget.extraction.customerName.trim();
    final ocr = [
      name,
      widget.extraction.customerPhone,
    ].where((v) => v.isNotEmpty).join(' · ');
    return [
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: ValueKey('customer-$_customerId'),
        initialValue: _customerId,
        decoration: InputDecoration(
          labelText: s.customer,
          suffixIcon: _sourceButton(s, 'customer_name'),
          helperText: ocr.isEmpty ? null : 'OCR: $ocr',
        ),
        items: [
          DropdownMenuItem(value: _walkIn, child: Text(s.walkInSale)),
          for (final customer in customers)
            DropdownMenuItem(
              value: customer.id,
              child: Text(
                customer.phone.isEmpty
                    ? customer.name
                    : '${customer.name} · ${customer.phone}',
              ),
            ),
        ],
        onChanged: (value) => setState(() => _customerId = value),
      ),
      if (_customerByPhone)
        HxNotice(tone: HxTone.warning, title: s.customerFromPhone),
      if (_customerId == null) ...[
        _warning(context, s.chooseCustomer, 'ERR-OCR-011'),
        if (name.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _quickAddCustomer(name),
              icon: const Icon(Icons.person_add_outlined, size: 18),
              label: Text(s.addCustomerNamed(name)),
            ),
          ),
      ],
    ];
  }

  Widget? _stockNotice(
    AppStrings s,
    List<Product> products,
    _InvoiceLineFields line,
  ) {
    final product = products.where((p) => p.id == line.productId).firstOrNull;
    if (product == null) return null;
    // All lines of the same product draw on one stock.
    final asked = _lines
        .where((l) => l.productId == product.id)
        .fold<double>(0, (sum, l) => sum + (_baseQuantity(product, l) ?? 0));
    final left = product.stock == product.stock.roundToDouble()
        ? product.stock.toInt().toString()
        : product.stock.toString();
    return asked > product.stock + 1e-9
        ? HxNotice(tone: HxTone.danger, title: s.notEnoughStock(left))
        : Text(s.stockLeft(left), style: Hx.subtitle);
  }

  Future<void> _quickAddCustomer(String name) async {
    final stored = await widget.operations.saveCustomer(
      Customer(
        id: newClientId(),
        name: name,
        phone: _phoneOf(widget.extraction.customerPhone),
      ),
    );
    if (mounted) setState(() => _customerId = stored.id);
  }

  String? _findProductId(String name) {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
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

  Future<void> _quickAddSupplier(String name) async {
    final stored = await widget.operations.saveSupplier(
      Supplier(id: newClientId(), name: name),
    );
    if (mounted) setState(() => _supplierId = stored.id);
  }

  Future<void> _quickAddProduct(_InvoiceLineFields line) async {
    final price = parseMoneyPaisa(line.purchasePrice.text) ?? 0;
    final stored = await widget.operations.saveProduct(
      Product(
        id: newClientId(),
        name: line.ocrName.trim(),
        category: 'General',
        unit: 'kg',
        purchasePricePaisa: price,
        sellingPricePaisa: price > 0 ? price : 100,
        minimumStock: 0,
      ),
    );
    if (mounted) setState(() => line.productId = stored.id);
  }

  /// The line in stock units for the books, with the memo's typed unit and price kept beside it.
  TransactionItemDraft _item(_InvoiceLineFields line) {
    final product = _productOf(widget.operations.products, line)!;
    final quantity = parseQuantity(line.quantity.text)!;
    final price = parseMoneyPaisa(line.purchasePrice.text)!;
    final unit = _unitOf(product, line);
    final factor = unitFactor(product, unit)!;
    final selling = _isSale ? null : parseMoneyPaisa(line.sellingPrice.text)!;
    if (factor == 1) {
      return TransactionItemDraft(
        productId: product.id,
        quantity: quantity,
        unitPricePaisa: price,
        sellingPricePaisa: selling,
      );
    }
    return TransactionItemDraft(
      productId: product.id,
      quantity: double.parse((quantity * factor).toStringAsFixed(3)),
      unitPricePaisa: (price / factor).round(),
      sellingPricePaisa: selling,
      enteredQuantity: quantity,
      enteredUnit: unit,
      unitFactor: factor,
      enteredPricePaisa: price,
    );
  }

  void _confirm() {
    final items = [for (final line in _lines) _item(line)];
    final draft = TransactionDraft(
      clientId: _clientId,
      kind: _isSale ? TransactionKind.sale : TransactionKind.purchase,
      items: items,
      supplierId: _isSale ? null : _supplierId,
      customerId: _isSale && _customerId != _walkIn ? _customerId : null,
      paidPaisa: parseMoneyPaisa(_paid.text)!,
      discountPaisa: _adjustment(_discount)!,
      taxPaisa: _adjustment(_tax)!,
      chargesPaisa: _adjustment(_charges)!,
      paymentMethod: _paymentMethod,
      occurredAt: DateTime.parse(_invoiceDate.text.trim()),
      note: widget.dataSource.isDemonstration
          ? 'Invoice ${_invoiceNumber.text.trim()} (demonstration extraction)'
          : '',
    );
    final id = _extraction.id;
    widget.onConfirmDraft(
      draft,
      id == null || widget.dataSource.isDemonstration
          ? null
          : () => _confirmOnServer(id, draft),
    );
  }

  /// G1: book the purchase (or the sale) on the invoice record with the same client id, so the later sync is a replay.
  Future<void> _confirmOnServer(String id, TransactionDraft draft) async {
    try {
      await widget.dataSource.confirm(id, {
        'invoice_number': _invoiceNumber.text.trim(),
        'invoice_date': _invoiceDate.text.trim(),
        'document_type': _documentType,
        'transaction': {
          'id': draft.clientId,
          'kind': draft.kind.name,
          'supplier_id': draft.supplierId,
          'customer_id': draft.customerId,
          'items': [
            for (final item in draft.items)
              {
                'product_id': item.productId,
                'quantity': item.quantity,
                'unit_price_paisa': item.unitPricePaisa,
                'selling_price_paisa': item.sellingPricePaisa,
                if (item.enteredQuantity != null) ...{
                  'entered_quantity': item.enteredQuantity,
                  'entered_unit': item.enteredUnit,
                  'unit_factor': item.unitFactor,
                  'entered_price_paisa': item.enteredPricePaisa,
                },
              },
          ],
          'paid_paisa': draft.paidPaisa,
          'discount_paisa': draft.discountPaisa,
          'tax_paisa': draft.taxPaisa,
          'charges_paisa': draft.chargesPaisa,
          'payment_method': draft.paymentMethod,
          'note': draft.note,
        },
      });
    } on ApiException catch (error) {
      if (_blockingErrors.contains(error.errorId)) rethrow;
      // Offline or the server does not know a new product yet: the local save and sync still record it.
    }
  }

  String _show(Object? value) => value is int
      ? formatMoney(value)
      : value is String
      ? AppStrings.of(context).documentTypeName(value) ==
                AppStrings.of(context).documentTypeName('')
            ? value
            : AppStrings.of(context).documentTypeName(value)
      : '—';

  Widget? _sourceButton(AppStrings s, String field, {int? line}) {
    final found = _extraction.regions[field];
    final region = line == null
        ? found
        : (found is List && line < found.length ? found[line] : null);
    if (region is! Map) return null;
    final unsure = _extraction.reviewFields.contains(
      line == null ? field : 'lines.$line',
    );
    return IconButton(
      tooltip: unsure ? s.checkThisValue : s.showOnPage,
      icon: Icon(
        unsure ? Icons.warning_amber_rounded : Icons.my_location_outlined,
        size: 20,
        color: unsure ? AppColors.warning : null,
      ),
      onPressed: () =>
          setState(() => _shownRegion = region.cast<String, dynamic>()),
    );
  }

  /// The uploaded photo with the selected value's OCR box drawn over it.
  Widget _pageWithRegion() {
    final width = _extraction.imageWidth!.toDouble();
    final height = _extraction.imageHeight!.toDouble();
    final box = _shownRegion?['box'];
    return SizedBox(
      height: 260,
      child: Center(
        child: AspectRatio(
          aspectRatio: width / height,
          child: LayoutBuilder(
            builder: (context, size) {
              final k = size.maxWidth / width;
              return Stack(
                children: [
                  Positioned.fill(
                    child: Image.memory(
                      _extraction.imageBytes!,
                      fit: BoxFit.fill,
                    ),
                  ),
                  if (box is List && box.length == 4)
                    Positioned(
                      left: (box[0] as num) * k - 3,
                      top: (box[1] as num) * k - 3,
                      width: (box[2] as num) * k + 6,
                      height: (box[3] as num) * k + 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.25),
                          border: Border.all(
                            color: AppColors.warning,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _explainSection(AppStrings s) => [
    HxSection(s.explainByVoice),
    TextField(
      controller: _voiceText,
      decoration: InputDecoration(
        hintText: s.explainHint,
        suffixIcon: IconButton(
          tooltip: _recording ? s.stopRecording : s.explainByVoice,
          icon: Icon(_recording ? Icons.stop_circle_outlined : Icons.mic_none),
          onPressed: _explaining ? null : _toggleRecording,
        ),
      ),
      minLines: 1,
      maxLines: 3,
    ),
    if (_voiceError != null)
      HxNotice(tone: HxTone.danger, title: s.error(_voiceError!)),
    HxButton(
      kind: HxButtonKind.tinted,
      icon: Icons.fact_check_outlined,
      label: s.explainSend,
      onPressed: _explaining || _recording ? null : () => _explain(),
    ),
  ];

  Future<void> _toggleRecording() async {
    try {
      if (_recording) {
        final path = await _mic.stop();
        setState(() => _recording = false);
        if (path != null) await _explain(audioPath: path);
        return;
      }
      if (!await _mic.hasPermission()) {
        setState(() => _voiceError = 'ERR-VOICE-001');
        return;
      }
      await _mic.start(
        kIsWeb
            ? ''
            : '${Directory.systemTemp.path}/hishab_invoice_${DateTime.now().microsecondsSinceEpoch}.m4a',
      );
      setState(() {
        _recording = true;
        _voiceError = null;
      });
    } on Exception {
      if (mounted) {
        setState(() {
          _recording = false;
          _voiceError = 'ERR-VOICE-001';
        });
      }
    }
  }

  /// Sends the words to the server, which compares them with the document; applies only unconflicted values.
  Future<void> _explain({String? audioPath}) async {
    if (audioPath == null && _voiceText.text.trim().isEmpty) return;
    setState(() {
      _explaining = true;
      _voiceError = null;
    });
    try {
      final updated = await widget.dataSource.explain(
        _extraction,
        text: audioPath == null ? _voiceText.text.trim() : null,
        audioPath: audioPath,
      );
      if (!mounted) return;
      final voice = updated.voice ?? const {};
      final conflicted = {
        for (final c in (voice['conflicts'] as List? ?? []).cast<Map>())
          c['field'],
      };
      setState(() {
        _extraction = updated;
        if (audioPath != null) _voiceText.text = '${voice['transcript'] ?? ''}';
        final paid = voice['paid_paisa'];
        if (paid is int && !conflicted.contains('paid_paisa')) {
          _paid.text = (paid / 100).toStringAsFixed(2);
        }
        final method = voice['payment_method'];
        if (method is String &&
            const {
              'CASH',
              'BANK',
              'MOBILE_BANKING',
              'OTHER',
            }.contains(method)) {
          _paymentMethod = method;
        }
        final supplier = voice['supplier'];
        if (supplier is Map && !conflicted.contains('supplier')) {
          _supplierId = supplier['id'] as String? ?? _supplierId;
        }
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _voiceError = error.errorId);
    } on Exception {
      if (mounted) setState(() => _voiceError = 'ERR-VOICE-001');
    } finally {
      if (mounted) setState(() => _explaining = false);
    }
  }

  String _dateText(DateTime? date) {
    if (date == null) return '';
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

class _InvoiceLineFields {
  _InvoiceLineFields({
    this.ocrIndex,
    this.ocrName = '',
    required String quantity,
    required String purchasePrice,
    required String sellingPrice,
    required this.productId,
    this.writtenUnit,
    this.candidates = const [],
    this.calculatedTotal = false,
    this.writtenTotalPaisa,
  }) : quantity = TextEditingController(text: quantity),
       purchasePrice = TextEditingController(text: purchasePrice),
       sellingPrice = TextEditingController(text: sellingPrice);

  /// Row in the OCR result (for its box on the photo); null for a row the user added.
  final int? ocrIndex;
  final String ocrName;
  final TextEditingController quantity;
  final TextEditingController purchasePrice;
  final TextEditingController sellingPrice;
  String? productId;

  /// Unit on the memo; quantity and price are typed in [chosenUnit], or in it when convertible.
  final String? writtenUnit;
  final List<(String, String)> candidates;
  final bool calculatedTotal;

  /// Set only when the memo's amount differs from its quantity x rate.
  final int? writtenTotalPaisa;
  String? chosenUnit;

  void dispose() {
    quantity.dispose();
    purchasePrice.dispose();
    sellingPrice.dispose();
  }
}
