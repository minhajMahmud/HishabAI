import '../../../../core/network/api_client.dart';
import '../../../../shared/models/merchant_records.dart';

/// Stock that can be sold, or is set aside in the shop (server ledger `state`).
enum StockState { sellable, damaged, quarantined }

/// One product with its quantity in each state.
class StockLevels {
  const StockLevels({
    required this.productId,
    required this.name,
    required this.unit,
    required this.quantities,
    this.category = '',
    this.purchasePricePaisa = 0,
    this.sellingPricePaisa = 0,
    this.minimumStock = 0,
    this.status = 'normal',
    this.isActive = true,
  });

  factory StockLevels.fromJson(Map<String, dynamic> m) => StockLevels(
    productId: m['id'] as String,
    name: m['name'] as String,
    unit: m['unit'] as String,
    category: m['category'] as String,
    purchasePricePaisa: m['purchase_price_paisa'] as int,
    sellingPricePaisa: m['selling_price_paisa'] as int,
    minimumStock: _number(m['minimum_stock']),
    status: m['status'] as String,
    isActive: m['active'] as bool,
    quantities: {
      StockState.sellable: _number(m['stock']),
      StockState.damaged: _number(m['damaged']),
      StockState.quarantined: _number(m['quarantined']),
    },
  );

  final String productId;
  final String name;
  final String unit;
  final Map<StockState, double> quantities;
  final String category;
  final int purchasePricePaisa;
  final int sellingPricePaisa;
  final double minimumStock;

  /// `out_of_stock`, `low`, `dead` or `normal`, decided by the server.
  final String status;
  final bool isActive;

  double of(StockState state) => quantities[state] ?? 0;
  double get held => of(StockState.damaged) + of(StockState.quarantined);

  /// Sellable stock at purchase price.
  int get valuePaisa => (of(StockState.sellable) * purchasePricePaisa).round();

  Product toProduct() => Product(
    id: productId,
    name: name,
    category: category,
    unit: unit,
    purchasePricePaisa: purchasePricePaisa,
    sellingPricePaisa: sellingPricePaisa,
    minimumStock: minimumStock,
    stock: of(StockState.sellable),
    isActive: isActive,
  );
}

enum StockSort {
  name('name'),
  lowest('stock_low'),
  highest('stock_high'),
  value('value');

  const StockSort(this.apiName);
  final String apiName;
}

/// What the stock list shows.
class StockQuery {
  const StockQuery({
    this.search = '',
    this.category,
    this.status,
    this.heldOnly = false,
    this.sort = StockSort.name,
  });

  final String search;
  final String? category;

  /// A server status (see [StockLevels.status]); null shows every status.
  final String? status;

  /// Only products with damaged or on-hold stock, including products no longer sold.
  final bool heldOnly;
  final StockSort sort;
}

/// What the stock ledger shows; null or empty fields do not filter.
class StockLedgerQuery {
  const StockLedgerQuery({
    this.productId,
    this.transactionId,
    this.kind,
    this.state,
    this.search = '',
    this.from,
    this.through,
  });

  final String? productId;
  final String? transactionId;
  final String? kind;
  final StockState? state;

  /// Product name or category.
  final String search;

  /// First and last day, both included.
  final DateTime? from;
  final DateTime? through;
}

/// One product and movement kind in the stock movement report.
class StockMovementTotal {
  const StockMovementTotal({
    required this.productName,
    required this.unit,
    required this.kind,
    required this.state,
    required this.gained,
    required this.lost,
  });

  final String productName;
  final String unit;
  final String kind;
  final StockState state;
  final double gained;
  final double lost;
}

class StockSummary {
  const StockSummary({
    required this.products,
    required this.low,
    required this.outOfStock,
    required this.damaged,
    required this.quarantined,
    required this.sellableValuePaisa,
    required this.heldValuePaisa,
  });

  /// Numbers of products, not units: kilograms and pieces cannot be added up.
  final int products;
  final int low;
  final int outOfStock;
  final int damaged;
  final int quarantined;
  final int sellableValuePaisa;
  final int heldValuePaisa;
}

/// One row of the append-only stock ledger.
class StockLedgerRow {
  const StockLedgerRow({
    required this.id,
    required this.productName,
    required this.unit,
    required this.kind,
    required this.state,
    required this.change,
    required this.reason,
    required this.note,
    required this.performedBy,
    required this.occurredAt,
    this.before,
    this.after,
    this.transactionId,
  });

  final String id;
  final String productName;
  final String unit;
  final String kind;
  final StockState state;
  final double change;
  final String reason;
  final String note;
  final String performedBy;
  final DateTime occurredAt;

  /// Null on rows recorded before the server kept balances.
  final double? before;
  final double? after;

  /// The sale or purchase behind the row, if any.
  final String? transactionId;
}

enum StockCountStatus { counting, submitted, approved, rejected }

class StockCountLine {
  const StockCountLine({
    required this.productId,
    required this.productName,
    required this.unit,
    required this.systemQuantity,
    this.countedQuantity,
    this.variance,
  });

  final String productId;
  final String productName;
  final String unit;

  /// Stock when the count started.
  final double systemQuantity;
  final double? countedQuantity;

  /// Counted minus the stock at the moment of counting.
  final double? variance;
}

class StockCount {
  const StockCount({
    required this.id,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    required this.products,
    required this.counted,
    required this.differences,
    this.decidedBy,
    this.decisionNote = '',
    this.lines = const [],
  });

  final String id;
  final StockCountStatus status;
  final String createdBy;
  final DateTime createdAt;
  final int products;
  final int counted;
  final int differences;
  final String? decidedBy;
  final String decisionNote;

  /// Filled when one count is opened; empty in the list.
  final List<StockCountLine> lines;
}

double _number(Object? value) => (value as num?)?.toDouble() ?? 0;

/// Stock features that need the server: several people change the same stock, so they are not queued offline.
abstract interface class StockDataSource {
  Future<StockSummary> summary();

  Future<List<StockLevels>> list(
    StockQuery query, {
    required int limit,
    required int offset,
  });
  Future<List<String>> categories();
  Future<StockLevels> levels(String productId);

  /// [to] null writes the stock off. Repeating the same [id] moves it once.
  Future<void> move({
    required String id,
    required String productId,
    required StockState from,
    required StockState? to,
    required double quantity,
    required String reason,
    required String note,
  });
  Future<List<StockLedgerRow>> ledger(
    StockLedgerQuery query, {
    required int limit,
    required int offset,
  });

  /// Needs the `reports` permission.
  Future<List<StockMovementTotal>> movementReport(
    DateTime from,
    DateTime through,
  );

  Future<List<StockCount>> counts();
  Future<StockCount> count(String id);
  Future<StockCount> startCount(String id);
  Future<StockCount> saveCounted(String id, Map<String, double> quantities);
  Future<StockCount> submitCount(String id);

  /// Owner only; the server refuses everyone else.
  Future<StockCount> approveCount(String id);
  Future<StockCount> rejectCount(String id, String reason);
}

class ApiStockDataSource implements StockDataSource {
  ApiStockDataSource(this._client);

  final ApiClient _client;

  static Map<String, dynamic> _map(dynamic json) =>
      (json as Map).cast<String, dynamic>();

  static List<Map<String, dynamic>> _rows(dynamic json) =>
      (json as List).cast<Map<String, dynamic>>();

  static double? _optional(Object? value) => (value as num?)?.toDouble();

  static DateTime _time(Object? value) =>
      DateTime.parse(value! as String).toLocal();

  /// Start of this device's local day, as the server's UTC time.
  static String? _midnight(DateTime? day, [int addDays = 0]) => day == null
      ? null
      : DateTime(
          day.year,
          day.month,
          day.day + addDays,
        ).toUtc().toIso8601String();

  static StockCount _count(dynamic json) {
    final m = _map(json);
    return StockCount(
      id: m['id'] as String,
      status: StockCountStatus.values.byName(m['status'] as String),
      createdBy: m['created_by'] as String,
      createdAt: _time(m['created_at']),
      products: m['products'] as int,
      counted: m['counted'] as int,
      differences: m['differences'] as int,
      decidedBy: m['decided_by'] as String?,
      decisionNote: m['decision_note'] as String? ?? '',
      lines: [
        for (final line in _rows(m['lines'] ?? const <Map<String, dynamic>>[]))
          StockCountLine(
            productId: line['product_id'] as String,
            productName: line['product_name'] as String,
            unit: line['unit'] as String,
            systemQuantity: _number(line['system_quantity']),
            countedQuantity: _optional(line['counted_quantity']),
            variance: _optional(line['variance']),
          ),
      ],
    );
  }

  @override
  Future<StockSummary> summary() async {
    final m = _map(await _client.get('/products/stock-summary'));
    return StockSummary(
      products: m['products'] as int,
      damaged: m['damaged'] as int,
      quarantined: m['quarantined'] as int,
      low: m['low'] as int,
      outOfStock: m['out_of_stock'] as int,
      sellableValuePaisa: m['sellable_value_paisa'] as int,
      heldValuePaisa:
          (m['damaged_value_paisa'] as int) +
          (m['quarantined_value_paisa'] as int),
    );
  }

  @override
  Future<List<StockLevels>> list(
    StockQuery query, {
    required int limit,
    required int offset,
  }) async => [
    for (final m in _rows(
      await _client.get(
        '/products',
        query: {
          if (query.search.trim().isNotEmpty) 'q': query.search.trim(),
          'category': ?query.category,
          'status': ?query.status,
          if (query.heldOnly) ...{'held': 'true', 'include_inactive': 'true'},
          'sort': query.sort.apiName,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    ))
      StockLevels.fromJson(m),
  ];

  @override
  Future<List<String>> categories() async =>
      (await _client.get('/products/categories') as List).cast<String>();

  @override
  Future<List<StockMovementTotal>> movementReport(
    DateTime from,
    DateTime through,
  ) async {
    String day(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day).toIso8601String().substring(0, 10);
    final report = _map(
      await _client.get(
        '/reports/stock_movements',
        query: {'period': 'custom', 'start': day(from), 'end': day(through)},
      ),
    );
    return [
      for (final m in _rows(report['rows']))
        StockMovementTotal(
          productName: m['name'] as String,
          unit: m['unit'] as String,
          kind: m['kind'] as String,
          state: StockState.values.byName(m['state'] as String),
          gained: _number(m['quantity_in']),
          lost: _number(m['quantity_out']),
        ),
    ];
  }

  @override
  Future<StockLevels> levels(String productId) async =>
      StockLevels.fromJson(_map(await _client.get('/products/$productId')));

  @override
  Future<void> move({
    required String id,
    required String productId,
    required StockState from,
    required StockState? to,
    required double quantity,
    required String reason,
    required String note,
  }) => _client.post('/products/stock-moves', {
    'id': id,
    'product_id': productId,
    'from_state': from.name,
    'to_state': to?.name,
    'quantity': quantity,
    'reason': reason,
    'note': note,
  });

  @override
  Future<List<StockLedgerRow>> ledger(
    StockLedgerQuery query, {
    required int limit,
    required int offset,
  }) async => [
    for (final m in _rows(
      await _client.get(
        '/products/stock-ledger',
        query: {
          'product_id': ?query.productId,
          'transaction_id': ?query.transactionId,
          'kind': ?query.kind,
          'state': ?query.state?.name,
          if (query.search.trim().isNotEmpty) 'q': query.search.trim(),
          'start': ?_midnight(query.from),
          'end': ?_midnight(query.through, 1),
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    ))
      StockLedgerRow(
        id: m['id'] as String,
        productName: m['product_name'] as String,
        unit: m['unit'] as String,
        kind: m['kind'] as String,
        state: StockState.values.byName(m['state'] as String),
        change: _number(m['quantity_change']),
        reason: m['reason'] as String,
        note: m['note'] as String,
        performedBy: m['performed_by'] as String,
        occurredAt: _time(m['occurred_at']),
        before: _optional(m['before_quantity']),
        after: _optional(m['after_quantity']),
        transactionId: m['transaction_id'] as String?,
      ),
  ];

  @override
  Future<List<StockCount>> counts() async => [
    for (final m in _rows(await _client.get('/stock-counts'))) _count(m),
  ];

  @override
  Future<StockCount> count(String id) async =>
      _count(await _client.get('/stock-counts/$id'));

  @override
  Future<StockCount> startCount(String id) async =>
      _count(await _client.post('/stock-counts', {'id': id}));

  @override
  Future<StockCount> saveCounted(
    String id,
    Map<String, double> quantities,
  ) async => _count(
    await _client.put('/stock-counts/$id/lines', {
      'lines': [
        for (final MapEntry(key: product, value: quantity)
            in quantities.entries)
          {'product_id': product, 'counted_quantity': quantity},
      ],
    }),
  );

  @override
  Future<StockCount> submitCount(String id) async =>
      _count(await _client.post('/stock-counts/$id/submit'));

  @override
  Future<StockCount> approveCount(String id) async =>
      _count(await _client.post('/stock-counts/$id/approve', {'note': ''}));

  @override
  Future<StockCount> rejectCount(String id, String reason) async =>
      _count(await _client.post('/stock-counts/$id/reject', {'note': reason}));
}

/// What the stock screens need from the shell: the server, the role and this device's sync.
class StockAccess {
  const StockAccess({
    required this.source,
    required this.isOwner,
    required this.sync,
  });

  final StockDataSource source;
  final bool isOwner;

  /// Uploads this device's waiting entries, then refreshes its stock from the server. Returns an error ID or null.
  final Future<String?> Function() sync;
}

String stockErrorId(Object error) =>
    error is ApiException ? error.errorId : 'ERR-SEC-005';
