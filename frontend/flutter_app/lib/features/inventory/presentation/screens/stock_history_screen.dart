import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';
import '../widgets/stock_ledger_tile.dart';
import 'stock_move_screen.dart';

const _pageSize = 50;
const _heldShown = 100;
const _heldFolded = 5;
const _kinds = [
  'sale',
  'purchase',
  'adjustment',
  'recount',
  'damaged',
  'quarantined',
  'restored',
  'written_off',
  'cancellation',
  'opening',
];

/// Stock value, damaged and on-hold stock, and the full movement ledger. With [productId]: that product's ledger.
class StockHistoryScreen extends StatefulWidget {
  const StockHistoryScreen({super.key, required this.stock, this.productId});

  final StockAccess stock;
  final String? productId;

  @override
  State<StockHistoryScreen> createState() => _StockHistoryScreenState();
}

class _StockHistoryScreenState extends State<StockHistoryScreen> {
  StockSummary? _summary;
  List<StockLevels> _held = const [];
  List<StockLedgerRow>? _rows;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadingRows = false;
  bool _allHeld = false;
  String? _kind;
  StockState? _state;
  DateTimeRange? _dates;
  String _search = '';
  Timer? _typing;
  String? _errorId;

  /// Set when this device still has entries the server has not accepted: the ledger leaves them out.
  String? _syncErrorId;

  // Answers to an earlier filter are dropped.
  int _request = 0;

  StockDataSource get _source => widget.stock.source;

  @override
  void initState() {
    super.initState();
    _load(all: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  Future<List<StockLedgerRow>> _page(int offset) => _source.ledger(
    StockLedgerQuery(
      productId: widget.productId,
      kind: _kind,
      state: _state,
      search: _search,
      from: _dates?.start,
      through: _dates?.end,
    ),
    limit: _pageSize,
    offset: offset,
  );

  /// [all] also syncs this device and reloads the totals; a filter change needs only the rows.
  Future<void> _load({bool all = false}) async {
    final request = ++_request;
    setState(() {
      _errorId = null;
      _loadingRows = true;
      _loadingMore = false;
    });
    try {
      final syncErrorId = all ? await widget.stock.sync() : _syncErrorId;
      final overview = all && widget.productId == null;
      final summary = overview ? await _source.summary() : _summary;
      final held = overview
          ? await _source.list(
              const StockQuery(heldOnly: true),
              limit: _heldShown,
              offset: 0,
            )
          : _held;
      final rows = await _page(0);
      if (!mounted || request != _request) return;
      setState(() {
        _summary = summary;
        _held = held;
        _syncErrorId = syncErrorId;
        _rows = rows;
        _loadingRows = false;
        _hasMore = rows.length == _pageSize;
      });
    } on Exception catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _errorId = stockErrorId(error);
          _loadingRows = false;
        });
      }
    }
  }

  Future<void> _more() async {
    final request = _request;
    setState(() => _loadingMore = true);
    try {
      final rows = await _page(_rows!.length);
      if (!mounted || request != _request) return;
      setState(() {
        _rows = [..._rows!, ...rows];
        _hasMore = rows.length == _pageSize;
      });
    } on Exception catch (error) {
      if (mounted) {
        showHxToast(
          context,
          AppStrings.of(context).error(stockErrorId(error)),
          error: true,
        );
      }
    } finally {
      if (mounted && request == _request) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _filter(VoidCallback change) {
    change();
    _load();
  }

  void _onSearch(String value) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 350),
      () => _filter(() => _search = value),
    );
  }

  Future<void> _pickDates() async {
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: _dates,
    );
    if (dates != null && mounted) _filter(() => _dates = dates);
  }

  Future<void> _move(StockLevels product) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            StockMoveScreen(productId: product.productId, stock: widget.stock),
      ),
    );
    if (mounted) await _load(all: true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.stockHistory)),
      body: _errorId != null
          ? StateView(
              icon: Icons.cloud_off_outlined,
              message: s.error(_errorId!),
              actionLabel: s.retry,
              onAction: () => _load(all: true),
            )
          : _rows == null
          ? const StateView.loading()
          : HxPage(
              spacing: 12,
              children: [
                if (_syncErrorId case final id?)
                  HxNotice(title: s.countSyncWarning, body: s.error(id)),
                if (_summary case final summary?) ...[
                  HxPair(
                    HxStatTile(
                      label: s.lowStock,
                      value: '${summary.low}',
                      color: summary.low > 0 ? AppColors.due : AppColors.text,
                    ),
                    HxStatTile(
                      label: s.outOfStock,
                      value: '${summary.outOfStock}',
                      color: summary.outOfStock > 0
                          ? AppColors.due
                          : AppColors.text,
                    ),
                  ),
                  HxPair(
                    HxStatTile(
                      label: s.stockState(StockState.damaged.name),
                      value: s.productCount(summary.damaged),
                    ),
                    HxStatTile(
                      label: s.stockState(StockState.quarantined.name),
                      value: s.productCount(summary.quarantined),
                    ),
                  ),
                  HxPair(
                    HxStatTile(
                      label: s.sellableValue,
                      value: formatMoney(summary.sellableValuePaisa),
                    ),
                    HxStatTile(
                      label: s.heldValue,
                      value: formatMoney(summary.heldValuePaisa),
                    ),
                  ),
                ],
                if (_held.isNotEmpty) ...[
                  HxSection(s.heldStock),
                  HxCard(
                    children: [
                      for (final p
                          in _allHeld ? _held : _held.take(_heldFolded))
                        HxRow(
                          leading: HxAvatar(
                            p.name,
                            emoji: productEmoji(p.name),
                          ),
                          title: p.name,
                          subtitle: [
                            for (final state in [
                              StockState.damaged,
                              StockState.quarantined,
                            ])
                              if (p.of(state) > 0)
                                '${s.stockState(state.name)}: ${formatQuantity(p.of(state))} ${p.unit}',
                          ].join(' · '),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _move(p),
                        ),
                    ],
                  ),
                  if (!_allHeld && _held.length > _heldFolded)
                    Align(
                      child: TextButton(
                        onPressed: () => setState(() => _allHeld = true),
                        child: Text(s.viewAll),
                      ),
                    ),
                ],
                HxSection(s.stockMovements),
                if (widget.productId == null)
                  AppSearchField(label: s.searchProduct, onChanged: _onSearch),
                HxPair(
                  DropdownButtonFormField<StockState?>(
                    isExpanded: true,
                    initialValue: _state,
                    decoration: InputDecoration(labelText: s.stockStatus),
                    items: [
                      DropdownMenuItem(child: Text(s.anyState)),
                      for (final state in StockState.values)
                        DropdownMenuItem(
                          value: state,
                          child: Text(s.stockState(state.name)),
                        ),
                    ],
                    onChanged: (value) => _filter(() => _state = value),
                  ),
                  HxButton(
                    kind: HxButtonKind.white,
                    height: 56,
                    icon: Icons.date_range,
                    label: _dates == null
                        ? s.dateRange
                        : '${formatDate(_dates!.start)} – ${formatDate(_dates!.end)}',
                    onPressed: _pickDates,
                  ),
                ),
                if (_dates != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _filter(() => _dates = null),
                      child: Text(s.clearFilters),
                    ),
                  ),
                HxChipBar(
                  chips: [
                    HxChip(
                      label: s.all,
                      selected: _kind == null,
                      onTap: () => _filter(() => _kind = null),
                    ),
                    for (final kind in _kinds)
                      HxChip(
                        label: s.movementKind(kind),
                        selected: _kind == kind,
                        onTap: () => _filter(() => _kind = kind),
                      ),
                  ],
                ),
                if (_loadingRows) const LinearProgressIndicator(),
                if (_rows!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      s.noStockMovements,
                      textAlign: TextAlign.center,
                      style: Hx.body,
                    ),
                  )
                else
                  HxCard(
                    children: [for (final row in _rows!) StockLedgerTile(row)],
                  ),
                if (_hasMore)
                  HxButton(
                    label: s.showMore,
                    busy: _loadingMore,
                    onPressed: _more,
                  ),
              ],
            ),
    );
  }
}
