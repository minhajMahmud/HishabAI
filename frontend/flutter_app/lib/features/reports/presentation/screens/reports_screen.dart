import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../domain/usecases/report_calculator.dart';
import 'report_viewer_screen.dart';

/// SCR-REP-01 — FR-REPORT-01..06, RA-14.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _through = DateTime.now();
  String? _rangeError;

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
    return Scaffold(
      appBar: AppBar(title: Text(s.reports)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 600 ? 3 : 2;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              Text(
                s.businessAnalytics,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(s.provisionalFigures),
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
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.s,
                crossAxisSpacing: AppSpacing.s,
                childAspectRatio: 1.5,
                children: [
                  for (final (type, label) in cards)
                    _summaryCard(context, type, label),
                ],
              ),
              const SizedBox(height: AppSpacing.l),
              for (final (type, label) in cards)
                Card(
                  child: ListTile(
                    leading: Icon(_icon(type)),
                    title: Text(label),
                    trailing: const Icon(Icons.chevron_right),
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
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _summaryCard(BuildContext context, ReportType type, String label) {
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
    final value = type == ReportType.inventory ? '$total' : formatMoney(total);
    return InkWell(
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
      child: StatCard(label: label, value: value, icon: _icon(type)),
    );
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
