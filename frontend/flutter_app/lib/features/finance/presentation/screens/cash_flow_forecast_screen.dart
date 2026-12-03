import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/estimate_label.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/datasources/cash_flow_forecast_data_source.dart';
import '../../domain/entities/cash_flow_estimate.dart';

/// SCR-FIN-01 — FR-FIN-02, NFR-19.1..3. Demonstration figures are not a real forecast.
class CashFlowForecastScreen extends StatefulWidget {
  const CashFlowForecastScreen({
    super.key,
    this.dataSource = const DemoCashFlowForecastDataSource(),
  });

  final CashFlowForecastDataSource dataSource;

  @override
  State<CashFlowForecastScreen> createState() => _CashFlowForecastScreenState();
}

class _CashFlowForecastScreenState extends State<CashFlowForecastScreen> {
  int _days = 3;
  late Future<CashFlowEstimate> _loading = widget.dataSource.loadDemonstration(
    _days,
  );

  @override
  void didUpdateWidget(covariant CashFlowForecastScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataSource != widget.dataSource) {
      _loading = widget.dataSource.loadDemonstration(_days);
    }
  }

  void _changePeriod(int days) => setState(() {
    _days = days;
    _loading = widget.dataSource.loadDemonstration(days);
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.cashFlowForecast)),
      body: FutureBuilder<CashFlowEstimate>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StateView(
              icon: Icons.error_outline,
              message: s.error(
                snapshot.error is ApiException
                    ? (snapshot.error! as ApiException).errorId
                    : 'ERR-FIN-005',
              ),
              actionLabel: s.retry,
              onAction: () => _changePeriod(_days),
            );
          }
          if (!snapshot.hasData) return const StateView.loading();
          final estimate = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              MaterialBanner(
                content: Text(
                  widget.dataSource.isDemonstration
                      ? s.demoEstimateNotice
                      : s.forecastEstimateNotice,
                ),
                leading: const Icon(Icons.info_outline),
                actions: [const SizedBox.shrink()],
              ),
              const SizedBox(height: AppSpacing.m),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.periodDays(estimate.days),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const EstimateLabel(),
                ],
              ),
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.s,
                children: [
                  for (final days in const [3, 7, 30])
                    ChoiceChip(
                      label: Text(s.periodDays(days)),
                      selected: _days == days,
                      onSelected: (_) => _changePeriod(days),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),
              _estimateCard(
                s.expectedCollections,
                estimate.expectedCollectionsPaisa,
              ),
              _estimateCard(
                s.expectedSupplierPayments,
                estimate.upcomingSupplierPaymentsPaisa,
              ),
              _estimateCard(
                s.expectedRequirement,
                estimate.expectedRequirementPaisa,
              ),
              _estimateCard(s.availableCash, estimate.availableCashPaisa),
              _estimateCard(s.estimatedShortfall, estimate.shortfallPaisa),
              const SizedBox(height: AppSpacing.l),
              Text(
                s.forecastExplanation,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.s),
              Text('${s.confidence}: ${(estimate.confidence * 100).round()}%'),
            ],
          );
        },
      ),
    );
  }

  Widget _estimateCard(String label, int amountPaisa) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              const EstimateLabel(),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: MoneyText(amountPaisa),
          ),
        ],
      ),
    ),
  );
}
