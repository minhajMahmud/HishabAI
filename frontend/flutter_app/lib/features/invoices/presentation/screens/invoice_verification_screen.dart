import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/client_id.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/models/invoice_extraction.dart';

/// SCR-AI-04 — FR-OCR-02, FR-OCR-03, RA-09. No inventory or purchase write occurs before confirmation.
class InvoiceVerificationScreen extends StatefulWidget {
  const InvoiceVerificationScreen({
    super.key,
    required this.operations,
    required this.extraction,
    required this.onConfirmDraft,
  });

  final MerchantOperationsController operations;
  final InvoiceExtraction extraction;
  final ValueChanged<TransactionDraft> onConfirmDraft;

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
    for (final line in widget.extraction.lines)
      _InvoiceLineFields(
        ocrName: line.productName,
        quantity: line.quantity.toString(),
        purchasePrice: (line.purchasePricePaisa / 100).toStringAsFixed(2),
        sellingPrice: '',
        productId: _findProductId(line.productName),
      ),
  ];
  late String? _supplierId = _findSupplierId(widget.extraction.supplierName);
  String _paymentMethod = 'CASH';
  final TextEditingController _paid = TextEditingController(text: '0.00');
  // Stable per review so a retried save cannot create a second record.
  final _clientId = newClientId();

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _invoiceDate.dispose();
    _paid.dispose();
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
    final errorId = _validate(products, suppliers, total, paid);

    return Scaffold(
      appBar: AppBar(title: Text(s.invoiceReview)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.extraction.imagePath != null)
            Card(
              clipBehavior: Clip.antiAlias,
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
          MaterialBanner(
            content: Text(s.demoExtractionNotice),
            leading: const Icon(Icons.info_outline),
            actions: [const SizedBox.shrink()],
          ),
          ListTile(
            title: Text(s.confidence),
            trailing: Text('${(widget.extraction.confidence * 100).round()}%'),
          ),
          TextFormField(
            controller: _invoiceNumber,
            decoration: InputDecoration(labelText: s.invoiceNumber),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: _invoiceDate,
            decoration: InputDecoration(
              labelText: s.invoiceDate,
              hintText: s.enterInvoiceDateHint,
            ),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<String>(
            initialValue: _supplierId,
            decoration: InputDecoration(
              labelText: s.supplier,
              helperText: _supplierId == null &&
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
          const SizedBox(height: 12),
          Text(s.invoiceLines, style: Theme.of(context).textTheme.titleMedium),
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
              label: Text(s.isBn ? 'আইটেম যোগ করুন' : 'Add item'),
            ),
          ),
          TextFormField(
            controller: _paid,
            decoration: InputDecoration(labelText: s.invoicePaidAmount),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (total != null)
            ListTile(title: Text(s.total), trailing: MoneyText(total)),
          if (due != null && due >= 0)
            ListTile(
              title: Text(s.totalDueForInvoice),
              trailing: MoneyText(due),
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
          if (errorId != null) _warning(context, s.error(errorId), errorId),
          const SizedBox(height: 12),
          AppButton(
            label: s.confirmPurchase,
            onPressed: errorId == null ? _confirm : null,
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.rejectInvoice),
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
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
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
            onChanged: (value) => setState(() => line.productId = value),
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
          TextFormField(
            controller: line.quantity,
            decoration: InputDecoration(labelText: s.quantity),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: line.purchasePrice,
            decoration: InputDecoration(labelText: s.purchasePrice),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          TextFormField(
            controller: line.sellingPrice,
            decoration: InputDecoration(labelText: s.sellingPrice),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${s.total} · ${s.purchasePrice}'),
            trailing: MoneyText(_lineTotal(line) ?? 0),
          ),
          Text(s.selectExistingEntity),
        ],
      ),
    ),
  );

  Widget _warning(BuildContext context, String message, String errorId) => Card(
    color: Theme.of(context).colorScheme.errorContainer,
    child: ListTile(
      leading: const Icon(Icons.warning_amber_outlined),
      title: Text(message),
      subtitle: Text(AppStrings.of(context).error(errorId)),
    ),
  );

  int? _lineTotal(_InvoiceLineFields line) {
    final quantity = parseQuantity(line.quantity.text);
    final price = parseMoneyPaisa(line.purchasePrice.text);
    if (quantity == null || price == null) return null;
    return (quantity * price).round();
  }

  int? _totalPaisa() {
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
    int? total,
    int? paid,
  ) {
    if (_invoiceNumber.text.trim().isEmpty) return 'ERR-OCR-006';
    if (DateTime.tryParse(_invoiceDate.text.trim()) == null) {
      return 'ERR-OCR-007';
    }
    if (_supplierId == null ||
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
          selling == null ||
          selling <= 0) {
        return 'ERR-OCR-010';
      }
    }
    if (total == null || paid == null || paid < 0 || paid > total) {
      return 'ERR-OCR-011';
    }
    return null;
  }

  String? _findSupplierId(String name) {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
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

  void _confirm() {
    final items = [
      for (final line in _lines)
        TransactionItemDraft(
          productId: line.productId!,
          quantity: parseQuantity(line.quantity.text)!,
          unitPricePaisa: parseMoneyPaisa(line.purchasePrice.text)!,
          sellingPricePaisa: parseMoneyPaisa(line.sellingPrice.text)!,
        ),
    ];
    final draft = TransactionDraft(
      clientId: _clientId,
      kind: TransactionKind.purchase,
      items: items,
      supplierId: _supplierId,
      paidPaisa: parseMoneyPaisa(_paid.text)!,
      paymentMethod: _paymentMethod,
      occurredAt: DateTime.parse(_invoiceDate.text.trim()),
      note: 'Invoice ${_invoiceNumber.text.trim()} (demonstration extraction)',
    );
    widget.onConfirmDraft(draft);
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
    this.ocrName = '',
    required String quantity,
    required String purchasePrice,
    required String sellingPrice,
    required this.productId,
  }) : quantity = TextEditingController(text: quantity),
       purchasePrice = TextEditingController(text: purchasePrice),
       sellingPrice = TextEditingController(text: sellingPrice);

  final String ocrName;
  final TextEditingController quantity;
  final TextEditingController purchasePrice;
  final TextEditingController sellingPrice;
  String? productId;

  void dispose() {
    quantity.dispose();
    purchasePrice.dispose();
    sellingPrice.dispose();
  }
}
