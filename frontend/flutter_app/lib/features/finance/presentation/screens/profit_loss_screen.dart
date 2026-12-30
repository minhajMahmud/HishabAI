import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../domain/usecases/profit_loss_calculator.dart';
import 'journal_screen.dart';

/// SCR-FIN-02 — FR-FIN-03, AMB-13.
class ProfitLossScreen extends StatefulWidget {
  const ProfitLossScreen({super.key, required this.operations, this.journal});

  final MerchantOperationsController operations;

  /// Opens the server-built journal; null offline/demo (no button).
  final JournalLoader? journal;

  @override
  State<ProfitLossScreen> createState() => _ProfitLossScreenState();
}

class _ProfitLossScreenState extends State<ProfitLossScreen> {
  late DateTime _from = _monthStart(DateTime.now());
  late DateTime _through = DateTime.now();
  late String _preset = 'monthly';
  late final Future<Map<String, List<ProductPriceChange>>> _histories = widget
      .operations
      .priceHistories();
  String? _rangeError;

  DateTime _monthStart(DateTime date) => DateTime(date.year, date.month);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.profitLoss),
        actions: [
          if (widget.journal case final load?)
            IconButton(
              tooltip: s.journal,
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => JournalScreen(load: load),
                ),
              ),
            ),
        ],
      ),
      body: FutureBuilder<Map<String, List<ProductPriceChange>>>(
        future: _histories,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StateView(
              icon: Icons.error_outline,
              message: s.error('ERR-FIN-002'),
            );
          }
          if (!snapshot.hasData) return const StateView.loading();
          final histories = snapshot.data!;
          final current = ProfitLossCalculator.calculate(
            transactions: widget.operations.transactions,
            products: widget.operations.products,
            priceHistory: histories,
            from: _from,
            through: _through,
          );
          final periodDays = _through.difference(_from).inDays + 1;
          final previousThrough = _from.subtract(const Duration(days: 1));
          final previousFrom = previousThrough.subtract(
            Duration(days: periodDays - 1),
          );
          final previous = ProfitLossCalculator.calculate(
            transactions: widget.operations.transactions,
            products: widget.operations.products,
            priceHistory: histories,
            from: previousFrom,
            through: previousThrough,
          );
          final endExclusive = DateTime(
            _through.year,
            _through.month,
            _through.day,
          ).add(const Duration(days: 1));
          final noTransactions = widget.operations.transactions.where((item) {
            return !item.isCancelled &&
                !item.occurredAt.isBefore(_from) &&
                item.occurredAt.isBefore(endExclusive);
          }).isEmpty;
          return HxPage(
            spacing: 12,
            children: [
              _periodControls(context, s),
              if (_rangeError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                  child: Text(
                    s.error(_rangeError!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Text(
                s.provisionalFigures,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (noTransactions)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                  child: Text(s.noReportData),
                ),
              HxCard(
                children: [
                  _amountRow(s.revenue, current.revenuePaisa),
                  _amountRow(
                    s.costOfGoodsSold,
                    current.costOfGoodsSoldComplete
                        ? current.costOfGoodsSoldPaisa
                        : null,
                  ),
                  if (!current.costOfGoodsSoldComplete)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.s,
                      ),
                      child: Text(
                        s.historicalCostUnavailable,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  _amountRow(
                    s.grossProfit,
                    current.grossProfitPaisa,
                    strong: true,
                  ),
                  _amountRow(s.expenses, current.expensesPaisa),
                  _amountRow(s.netProfit, current.netProfitPaisa, strong: true),
                ],
              ),
              HxSection(s.netProfit),
              HxCard(
                divided: false,
                padding: const EdgeInsets.all(16),
                children: [
                  _bar(
                    s.currentPeriod,
                    current.netProfitPaisa,
                    previous.netProfitPaisa,
                  ),
                  const SizedBox(height: 14),
                  _bar(
                    s.previousPeriod,
                    previous.netProfitPaisa,
                    current.netProfitPaisa,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _periodControls(BuildContext context, AppStrings s) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      HxChipBar(
        chips: [
          _periodChip(s.daily, 'daily'),
          _periodChip(s.weekly, 'weekly'),
          _periodChip(s.monthly, 'monthly'),
          HxChip(
            label: s.customPeriod,
            selected: _preset == 'custom',
            onTap: () => _chooseRange(context),
          ),
        ],
      ),
      TextButton.icon(
        onPressed: () => _chooseRange(context),
        icon: const Icon(Icons.calendar_today_outlined),
        label: Text(
          '${_from.toLocal().toString().substring(0, 10)} – '
          '${_through.toLocal().toString().substring(0, 10)}',
        ),
      ),
    ],
  );

  Widget _periodChip(String label, String key) => HxChip(
    label: label,
    selected: _preset == key,
    onTap: () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      setState(() {
        _preset = key;
        _rangeError = null;
        switch (key) {
          case 'daily':
            _from = today;
          case 'weekly':
            _from = today.subtract(Duration(days: today.weekday - 1));
          default:
            _from = _monthStart(today);
        }
        _through = today;
      });
    },
  );

  Future<void> _chooseRange(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _from, end: _through),
    );
    if (picked == null || !mounted) return;
    final error = _validateRange(picked.start, picked.end);
    setState(() {
      _rangeError = error;
      if (error == null) {
        _preset = 'custom';
        _from = picked.start;
        _through = picked.end;
      }
    });
  }

  String? _validateRange(DateTime from, DateTime through) =>
      through.isBefore(DateTime(from.year, from.month, from.day))
      ? 'ERR-REPORT-003'
      : null;

  Widget _amountRow(String label, int? amount, {bool strong = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: strong ? Hx.title.copyWith(fontSize: 15) : Hx.body,
              ),
            ),
            Text(
              amount == null ? '—' : formatMoney(amount),
              style: strong
                  ? Hx.amount.copyWith(
                      fontSize: 18,
                      color: (amount ?? 0) < 0
                          ? AppColors.due
                          : AppColors.success,
                    )
                  : Hx.amount,
            ),
          ],
        ),
      );

  /// Labelled bar comparing one period's net profit with the other's.
  Widget _bar(String label, int? amount, int? other) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Row(
        children: [
          Expanded(child: Text(label, style: Hx.subtitle)),
          Text(amount == null ? '—' : formatMoney(amount), style: Hx.amount),
        ],
      ),
      ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: LinearProgressIndicator(
          minHeight: 8,
          value: _barValue(amount, other),
          backgroundColor: AppColors.surfaceAlt,
        ),
      ),
    ],
  );

  double _barValue(int? amount, int? other) {
    if (amount == null) return 0;
    final maxValue = [
      amount.abs(),
      other?.abs() ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    return maxValue == 0 ? 0 : amount.abs() / maxValue;
  }
}
