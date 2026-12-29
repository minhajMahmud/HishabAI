import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/bar_chart.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../domain/usecases/report_calculator.dart';

/// SCR-REP-02 — FR-REPORT-01..05; export is deferred (GAP-12).
class ReportViewerScreen extends StatefulWidget {
  const ReportViewerScreen({
    super.key,
    required this.type,
    required this.operations,
    required this.from,
    required this.through,
  });

  final ReportType type;
  final MerchantOperationsController operations;
  final DateTime from;
  final DateTime through;

  @override
  State<ReportViewerScreen> createState() => _ReportViewerScreenState();
}

class _ReportViewerScreenState extends State<ReportViewerScreen> {
  late DateTime _from = widget.from;
  late DateTime _through = widget.through;
  String _period = 'monthly';
  String? _rangeError;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rows = ReportCalculator.rows(
      type: widget.type,
      from: _from,
      through: _through,
      transactions: widget.operations.transactions,
      products: widget.operations.products,
      customers: widget.operations.customers,
      suppliers: widget.operations.suppliers,
    );
    final total = ReportCalculator.total(widget.type, rows);
    final isInventory = widget.type == ReportType.inventory;
    return Scaffold(
      appBar: AppBar(title: Text(_title(s, widget.type))),
      body: HxPage(
        spacing: 12,
        children: [
          if (widget.type == ReportType.sales) _periodPicker(s),
          TextButton.icon(
            onPressed: _chooseRange,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              '${_from.toLocal().toString().substring(0, 10)} – '
              '${_through.toLocal().toString().substring(0, 10)}',
            ),
          ),
          if (_rangeError != null)
            Text(
              s.error(_rangeError!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          HxHeroCard(
            label: _title(s, widget.type),
            value: isInventory ? '$total' : formatMoney(total),
          ),
          if (widget.type == ReportType.sales && rows.isNotEmpty)
            ?_dailyChart(s),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(child: Text(s.noReportData)),
            )
          else
            HxCard(
              children: [
                for (final row in rows)
                  HxRow(
                    title: row.title.isEmpty
                        ? s.walkInSale
                        : _rowTitle(s, widget.type, row.title),
                    subtitle: _detail(s, row),
                    trailingText: row.amountPaisa != null
                        ? formatMoney(row.amountPaisa!)
                        : row.stock != null
                        ? '${row.stock} ${row.detail}'
                        : null,
                    trailingColor: row.stockStatus == InventoryReportStatus.low
                        ? AppColors.due
                        : AppColors.text,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Daily sales bars for the selected range.
  // shortcut: hidden past 62 days (bars too thin); upgrade to weekly/monthly buckets if owners ask.
  Widget? _dailyChart(AppStrings s) {
    final days = ReportCalculator.dailySales(
      from: _from,
      through: _through,
      transactions: widget.operations.transactions,
    );
    if (days.length < 2 || days.length > 62) return null;
    final best = days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final total = days.fold<int>(0, (sum, d) => sum + d.$2);
    final step = days.length <= 14 ? 1 : 7;
    return HxCard(
      divided: false,
      padding: const EdgeInsets.all(16),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HxSection(s.dailySalesChart),
            BarChart(
              values: [for (final d in days) d.$2],
              labels: [
                for (final (i, d) in days.indexed)
                  i % step == 0 || i == days.length - 1 ? '${d.$1.day}' : '',
              ],
              semanticSummary: s.chartSummary(
                formatMoney(total),
                formatMoney(best.$2),
                formatDate(best.$1),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _periodPicker(AppStrings s) => HxChipBar(
    chips: [
      _periodChip(s.daily, 'daily'),
      _periodChip(s.weekly, 'weekly'),
      _periodChip(s.monthly, 'monthly'),
      HxChip(
        label: s.customPeriod,
        selected: _period == 'custom',
        onTap: _chooseRange,
      ),
    ],
  );

  Widget _periodChip(String label, String key) => HxChip(
    label: label,
    selected: _period == key,
    onTap: () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      setState(() {
        _rangeError = null;
        _period = key;
        switch (key) {
          case 'daily':
            _from = today;
          case 'weekly':
            _from = today.subtract(Duration(days: today.weekday - 1));
          default:
            _from = DateTime(today.year, today.month);
        }
        _through = today;
      });
    },
  );

  Future<void> _chooseRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _from, end: _through),
    );
    if (range == null || !mounted) return;
    final error = ReportCalculator.validateRange(range.start, range.end);
    setState(() {
      _rangeError = error;
      if (error == null) {
        _period = 'custom';
        _from = range.start;
        _through = range.end;
      }
    });
  }

  String _title(AppStrings s, ReportType type) => switch (type) {
    ReportType.sales => s.salesReport,
    ReportType.expensesAndPurchases => s.expensesAndPurchases,
    ReportType.inventory => s.inventoryReport,
    ReportType.customerDues => s.customerDueReport,
    ReportType.supplierOutstanding => s.supplierOutstandingReport,
  };

  String _rowTitle(AppStrings s, ReportType type, String title) {
    if (type != ReportType.expensesAndPurchases) return title;
    return switch (title) {
      'purchase' => s.purchase,
      'expense' => s.expense,
      _ => title,
    };
  }

  String _detail(AppStrings s, ReportRow row) {
    if (row.stockStatus == null) return row.detail;
    final status = switch (row.stockStatus!) {
      InventoryReportStatus.low => s.lowStock,
      InventoryReportStatus.dead => s.deadStock,
      InventoryReportStatus.normal => s.normalStock,
    };
    return '${row.detail} · $status';
  }
}
