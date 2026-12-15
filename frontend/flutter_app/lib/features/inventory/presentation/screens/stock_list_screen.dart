import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';
import '../widgets/stock_status_badge.dart';
import 'product_details_screen.dart';
import 'stock_adjustment_screen.dart';
import 'stock_history_screen.dart';
import 'stock_move_screen.dart';

const _pageSize = 25;
const _exportPageSize = 500;

enum _RowAction { adjust, move, history }

/// Every product with its sellable, damaged and on-hold stock, filtered, sorted and paged by the server.
/// A table on wide screens, rows on phones.
class StockListScreen extends StatefulWidget {
  const StockListScreen({
    super.key,
    required this.operations,
    required this.stock,
    this.heldOnly = false,
  });

  final MerchantOperationsController operations;
  final StockAccess stock;
  final bool heldOnly;

  @override
  State<StockListScreen> createState() => _StockListScreenState();
}

class _StockListScreenState extends State<StockListScreen> {
  String _search = '';
  String? _category;
  String? _status;
  late bool _heldOnly = widget.heldOnly;
  StockSort _sort = StockSort.name;
  int _page = 0;

  List<StockLevels>? _rows;
  List<String> _categories = const [];
  bool _hasNext = false;
  bool _loading = false;
  bool _exporting = false;
  String? _errorId;

  /// Set when this device still has entries the server has not accepted: the figures leave them out.
  String? _syncErrorId;
  Timer? _typing;

  // Answers to an earlier filter are dropped.
  int _request = 0;

  StockDataSource get _source => widget.stock.source;

  StockQuery get _query => StockQuery(
    search: _search,
    category: _category,
    status: _status,
    heldOnly: _heldOnly,
    sort: _sort,
  );

  @override
  void initState() {
    super.initState();
    _load(sync: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  Future<void> _load({bool sync = false}) async {
    final request = ++_request;
    setState(() {
      _errorId = null;
      _loading = true;
    });
    try {
      if (sync) {
        final syncError = await widget.stock.sync();
        final categories = await _source.categories();
        if (!mounted || request != _request) return;
        _syncErrorId = syncError;
        _categories = categories;
      }
      // One extra row tells whether a next page exists.
      final rows = await _source.list(
        _query,
        limit: _pageSize + 1,
        offset: _page * _pageSize,
      );
      if (!mounted || request != _request) return;
      if (rows.isEmpty && _page > 0) {
        _page = 0;
        return await _load();
      }
      setState(() {
        _hasNext = rows.length > _pageSize;
        _rows = rows.take(_pageSize).toList();
        _loading = false;
      });
    } on Exception catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _errorId = stockErrorId(error);
          _loading = false;
        });
      }
    }
  }

  void _filter(VoidCallback change) {
    change();
    _page = 0;
    _load();
  }

  void _onSearch(String value) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 350),
      () => _filter(() => _search = value),
    );
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) await _load(sync: true);
  }

  void _open(StockLevels p) => _push(
    ProductDetailsScreen(
      product: p.toProduct(),
      operations: widget.operations,
      stock: widget.stock,
    ),
  );

  void _act(_RowAction action, StockLevels p) => _push(switch (action) {
    _RowAction.adjust => StockAdjustmentScreen(
      product: p.toProduct(),
      operations: widget.operations,
      stock: widget.stock,
    ),
    _RowAction.move => StockMoveScreen(
      productId: p.productId,
      stock: widget.stock,
    ),
    _RowAction.history => StockHistoryScreen(
      stock: widget.stock,
      productId: p.productId,
    ),
  });

  /// Copies every matching product, not only this page, as CSV.
  Future<void> _export() async {
    final s = AppStrings.of(context);
    setState(() => _exporting = true);
    try {
      final all = <StockLevels>[];
      while (true) {
        final rows = await _source.list(
          _query,
          limit: _exportPageSize,
          offset: all.length,
        );
        all.addAll(rows);
        if (rows.length < _exportPageSize) break;
      }
      await Clipboard.setData(ClipboardData(text: stockCsv(s, all)));
      if (mounted) showHxToast(context, s.tableCopied(all.length));
    } on Exception catch (error) {
      if (mounted) {
        showHxToast(context, s.error(stockErrorId(error)), error: true);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.stockList),
        actions: [
          IconButton(
            tooltip: s.copyTable,
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: _exporting || rows == null || rows.isEmpty
                ? null
                : _export,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(sync: true),
        child: HxPage(
          spacing: 12,
          maxWidth: AppBreakpoints.maxContentWidth,
          children: [
            AppSearchField(label: s.searchProduct, onChanged: _onSearch),
            HxPair(
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _category,
                decoration: InputDecoration(labelText: s.category),
                items: [
                  DropdownMenuItem(child: Text(s.allCategories)),
                  for (final category in _categories)
                    DropdownMenuItem(value: category, child: Text(category)),
                ],
                onChanged: (value) => _filter(() => _category = value),
              ),
              DropdownButtonFormField<StockSort>(
                isExpanded: true,
                initialValue: _sort,
                decoration: InputDecoration(labelText: s.sortBy),
                items: [
                  for (final sort in StockSort.values)
                    DropdownMenuItem(
                      value: sort,
                      child: Text(s.stockSort(sort.name)),
                    ),
                ],
                onChanged: (value) => _filter(() => _sort = value!),
              ),
            ),
            HxChipBar(
              chips: [
                HxChip(
                  label: s.all,
                  selected: _status == null && !_heldOnly,
                  onTap: () => _filter(() {
                    _status = null;
                    _heldOnly = false;
                  }),
                ),
                for (final status in const [
                  'out_of_stock',
                  'low',
                  'dead',
                  'normal',
                ])
                  HxChip(
                    label: s.stockStatusLabel(status),
                    selected: _status == status,
                    onTap: () => _filter(() {
                      _status = status;
                      _heldOnly = false;
                    }),
                  ),
                HxChip(
                  label: s.heldStock,
                  selected: _heldOnly,
                  onTap: () => _filter(() {
                    _status = null;
                    _heldOnly = true;
                  }),
                ),
              ],
            ),
            if (_syncErrorId case final id?)
              HxNotice(title: s.countSyncWarning, body: s.error(id)),
            // The old rows stay in place while the next answer loads.
            SizedBox(
              height: 3,
              child: _loading && rows != null
                  ? const LinearProgressIndicator()
                  : null,
            ),
            if (_errorId case final id?)
              StateView(
                icon: Icons.cloud_off_outlined,
                message: s.error(id),
                actionLabel: s.retry,
                onAction: () => _load(sync: true),
              )
            else if (rows == null)
              const Padding(
                padding: EdgeInsets.all(48),
                child: StateView.loading(),
              )
            else if (rows.isEmpty)
              StateView(icon: Icons.inventory_2_outlined, message: s.noProducts)
            else
              LayoutBuilder(
                builder: (context, constraints) => constraints.maxWidth >= 720
                    ? _table(s, rows, constraints.maxWidth)
                    : _list(s, rows),
              ),
            if (_errorId == null && rows != null && (_page > 0 || _hasNext))
              Row(
                children: [
                  Expanded(
                    child: HxButton(
                      label: s.previousPage,
                      onPressed: _page == 0 || _loading
                          ? null
                          : () {
                              _page--;
                              _load();
                            },
                    ),
                  ),
                  Expanded(
                    child: Text(
                      s.pageNumber(_page + 1),
                      textAlign: TextAlign.center,
                      style: Hx.body,
                    ),
                  ),
                  Expanded(
                    child: HxButton(
                      label: s.next,
                      onPressed: !_hasNext || _loading
                          ? null
                          : () {
                              _page++;
                              _load();
                            },
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _menu(AppStrings s, StockLevels p) => PopupMenuButton<_RowAction>(
    tooltip: s.actions,
    onSelected: (action) => _act(action, p),
    itemBuilder: (_) => [
      // Products no longer sold accept no adjustments, but their damaged stock can still be cleared.
      if (p.isActive)
        PopupMenuItem(value: _RowAction.adjust, child: Text(s.adjustStock)),
      PopupMenuItem(value: _RowAction.move, child: Text(s.moveStock)),
      PopupMenuItem(value: _RowAction.history, child: Text(s.stockHistory)),
    ],
  );

  Widget _list(AppStrings s, List<StockLevels> rows) => HxCard(
    children: [
      for (final p in rows)
        InkWell(
          onTap: () => _open(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                HxAvatar(p.name, emoji: productEmoji(p.name, p.category)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: Hx.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          p.category,
                          for (final state in const [
                            StockState.damaged,
                            StockState.quarantined,
                          ])
                            if (p.of(state) > 0)
                              '${s.stockState(state.name)}: ${formatQuantity(p.of(state))}',
                        ].join(' · '),
                        style: Hx.subtitle,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${formatQuantity(p.of(StockState.sellable))} ${p.unit}',
                      style: Hx.amount,
                    ),
                    const SizedBox(height: 3),
                    StockStatusBadge(p.status),
                  ],
                ),
                _menu(s, p),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _table(AppStrings s, List<StockLevels> rows, double width) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: width),
        child: DataTable(
          showCheckboxColumn: false,
          columnSpacing: 16,
          horizontalMargin: 16,
          columns: [
            DataColumn(label: Text(s.productName)),
            for (final state in StockState.values)
              DataColumn(label: Text(s.stockState(state.name)), numeric: true),
            DataColumn(label: Text(s.reorderLevel), numeric: true),
            DataColumn(label: Text(s.stockValue), numeric: true),
            DataColumn(label: Text(s.stockStatus)),
            DataColumn(label: Text(s.actions)),
          ],
          rows: [
            for (final p in rows)
              DataRow(
                onSelectChanged: (_) => _open(p),
                cells: [
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        '${productEmoji(p.name, p.category)}  ${p.name}',
                        style: Hx.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  for (final state in StockState.values)
                    DataCell(
                      Text(
                        state == StockState.sellable
                            ? '${formatQuantity(p.of(state))} ${p.unit}'
                            : formatQuantity(p.of(state)),
                      ),
                    ),
                  DataCell(Text(formatQuantity(p.minimumStock))),
                  DataCell(Text(formatMoney(p.valuePaisa))),
                  DataCell(StockStatusBadge(p.status)),
                  DataCell(_menu(s, p)),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

/// The stock list as CSV, with the headings in the current language.
String stockCsv(AppStrings s, List<StockLevels> rows) {
  // Names are typed by people: quote them, and stop a sheet from running one as a formula.
  String text(String value) {
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return [
    [
      s.productName,
      s.category,
      s.unit,
      for (final state in StockState.values) s.stockState(state.name),
      s.minimumStock,
      s.stockValue,
      s.stockStatus,
    ].map(text).join(','),
    for (final p in rows)
      [
        text(p.name),
        text(p.category),
        text(p.unit),
        for (final state in StockState.values) formatQuantity(p.of(state)),
        formatQuantity(p.minimumStock),
        (p.valuePaisa / 100).toStringAsFixed(2),
        text(s.stockStatusLabel(p.status)),
      ].join(','),
  ].join('\r\n');
}
