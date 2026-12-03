import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../domain/usecases/profit_loss_calculator.dart';

/// SCR-FIN-02 — FR-FIN-03, AMB-13.
class ProfitLossScreen extends StatefulWidget {
  const ProfitLossScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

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
      appBar: AppBar(title: Text(s.profitLoss)),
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
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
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
              _amountRow(s.revenue, current.revenuePaisa),
              _amountRow(
                s.costOfGoodsSold,
                current.costOfGoodsSoldComplete
                    ? current.costOfGoodsSoldPaisa
                    : null,
              ),
              if (!current.costOfGoodsSoldComplete)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                  child: Text(
                    s.historicalCostUnavailable,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              _amountRow(s.grossProfit, current.grossProfitPaisa, strong: true),
              _amountRow(s.expenses, current.expensesPaisa),
              _amountRow(s.netProfit, current.netProfitPaisa, strong: true),
              const SizedBox(height: AppSpacing.xl),
              Text(
                s.currentPeriod,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(s.netProfit),
              LinearProgressIndicator(
                value: _barValue(
                  current.netProfitPaisa,
                  previous.netProfitPaisa,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              Text(
                s.previousPeriod,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(s.netProfit),
              LinearProgressIndicator(
                value: _barValue(
                  previous.netProfitPaisa,
                  current.netProfitPaisa,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xl,
                runSpacing: AppSpacing.s,
                children: [
                  _periodValue(s.currentPeriod, current.netProfitPaisa),
                  _periodValue(s.previousPeriod, previous.netProfitPaisa),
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
      Wrap(
        spacing: AppSpacing.s,
        children: [
          _periodChip(s.daily, 'daily'),
          _periodChip(s.weekly, 'weekly'),
          _periodChip(s.monthly, 'monthly'),
          ActionChip(
            label: Text(s.customPeriod),
            onPressed: () => _chooseRange(context),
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

  Widget _periodChip(String label, String key) => ChoiceChip(
    label: Text(label),
    selected: _preset == key,
    onSelected: (_) {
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
      ListTile(
        title: Text(
          label,
          style: strong ? const TextStyle(fontWeight: FontWeight.bold) : null,
        ),
        trailing: amount == null
            ? const Text('—')
            : MoneyText(
                amount,
                style: strong ? Theme.of(context).textTheme.titleLarge : null,
              ),
      );

  Widget _periodValue(String label, int? amount) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      if (amount == null) const Text('—') else MoneyText(amount),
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
