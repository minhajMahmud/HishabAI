import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../finance/domain/usecases/profit_loss_calculator.dart';
import '../../../inventory/data/datasources/stock_data_source.dart';
import '../../../inventory/presentation/screens/stock_list_screen.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../domain/usecases/report_calculator.dart';
import 'report_viewer_screen.dart';
import 'stock_movement_report_screen.dart';

/// SCR-REP-01 — FR-REPORT-01..06, RA-14.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.operations, this.stock});

  final MerchantOperationsController operations;

  /// Adds the stock reports that only the server can make; null hides them.
  final StockAccess? stock;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _through = DateTime.now();
  String? _rangeError;

  late final Future<Map<String, List<ProductPriceChange>>> _prices = widget
      .operations
      .priceHistories();

  _Period get _period {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    if (_sameDay(_from, start) && _sameDay(_through, today)) return _Period.day;
    if (_sameDay(_from, start.subtract(const Duration(days: 6))) &&
        _sameDay(_through, today)) {
      return _Period.week;
    }
    if (_sameDay(_from, DateTime(today.year, today.month)) &&
        _sameDay(_through, today)) {
      return _Period.month;
    }
    return _Period.custom;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _setPeriod(_Period period) {
    if (period == _Period.custom) {
      _chooseRange();
      return;
    }
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    setState(() {
      _rangeError = null;
      _through = today;
      _from = switch (period) {
        _Period.day => start,
        _Period.week => start.subtract(const Duration(days: 6)),
        _ => DateTime(today.year, today.month),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cards = [
      (ReportType.sales, s.totalSales),
      (ReportType.expensesAndPurchases, s.expensesAndPurchases),
      (ReportType.inventory, s.inventoryReport),
      (ReportType.customerDues, s.customerDueReport),
      (ReportType.supplierOutstanding, s.supplierOutstandingReport),
    ];
    final period = _period;
    final periodLabel = switch (period) {
      _Period.day => s.todayShort,
      _Period.week => s.last7Days,
      _Period.month => s.monthly,
      _Period.custom => '${formatDate(_from)} – ${formatDate(_through)}',
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.reports)),
      body: HxPage(
        children: [
          HxChipBar(
            chips: [
              for (final (value, label) in [
                (_Period.day, s.daily),
                (_Period.week, s.weekly),
                (_Period.month, s.monthly),
                (_Period.custom, s.custom),
              ])
                HxChip(
                  label: label,
                  selected: period == value,
                  onTap: () => _setPeriod(value),
                ),
            ],
          ),
          if (_rangeError != null) ...[
            Hx.gap,
            HxNotice(tone: HxTone.danger, title: s.error(_rangeError!)),
          ],
          HxSection(s.profitLossSummary(periodLabel)),
          FutureBuilder<Map<String, List<ProductPriceChange>>>(
            future: _prices,
            builder: (context, snapshot) {
              final summary = ProfitLossCalculator.calculate(
                transactions: widget.operations.transactions,
                products: widget.operations.products,
                priceHistory: snapshot.data ?? const {},
                from: _from,
                through: _through,
              );
              String money(int? paisa) =>
                  paisa == null ? '—' : formatMoney(paisa);
              return HxCard(
                children: [
                  HxKeyValue(s.salesRevenue, formatMoney(summary.revenuePaisa)),
                  HxKeyValue(
                    s.goodsCost,
                    money(
                      summary.costOfGoodsSoldComplete
                          ? summary.costOfGoodsSoldPaisa
                          : null,
                    ),
                  ),
                  HxKeyValue(
                    s.otherExpenses,
                    formatMoney(summary.expensesPaisa),
                  ),
                  HxKeyValue(s.grossProfit, money(summary.grossProfitPaisa)),
                  HxKeyValue(
                    s.netProfit,
                    money(summary.netProfitPaisa),
                    valueColor: (summary.netProfitPaisa ?? 0) < 0
                        ? AppColors.due
                        : AppColors.success,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Text(s.provisionalFigures, style: Hx.subtitle),
          HxSection(s.businessAnalytics),
          HxCard(
            children: [
              for (final (type, label) in cards)
                HxRow(
                  leading: Icon(_icon(type), color: AppColors.primary),
                  title: label,
                  trailingText: _total(type),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.textMuted,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ReportViewerScreen(
                        type: type,
                        operations: widget.operations,
                        from: _from,
                        through: _through,
                      ),
                    ),
                  ),
                ),
              if (widget.stock case final stock?)
                for (final (icon, label, screen) in [
                  (
                    Icons.swap_vert,
                    s.stockMovementReport,
                    StockMovementReportScreen(
                      source: stock.source,
                      from: _from,
                      through: _through,
                    ),
                  ),
                  (
                    Icons.report_gmailerrorred_outlined,
                    s.heldStock,
                    StockListScreen(
                      operations: widget.operations,
                      stock: stock,
                      heldOnly: true,
                    ),
                  ),
                ])
                  HxRow(
                    leading: Icon(icon, color: AppColors.primary),
                    title: label,
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.textMuted,
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => screen),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  String _total(ReportType type) {
    final rows = ReportCalculator.rows(
      type: type,
      from: _from,
      through: _through,
      transactions: widget.operations.transactions,
      products: widget.operations.products,
      customers: widget.operations.customers,
      suppliers: widget.operations.suppliers,
    );
    final total = ReportCalculator.total(type, rows);
    return type == ReportType.inventory ? '$total' : formatMoney(total);
  }

  IconData _icon(ReportType type) => switch (type) {
    ReportType.sales => Icons.trending_up,
    ReportType.expensesAndPurchases => Icons.payments_outlined,
    ReportType.inventory => Icons.inventory_2_outlined,
    ReportType.customerDues => Icons.people_outline,
    ReportType.supplierOutstanding => Icons.local_shipping_outlined,
  };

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
        _from = range.start;
        _through = range.end;
      }
    });
  }
}

enum _Period { day, week, month, custom }
