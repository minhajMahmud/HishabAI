import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/estimate_label.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
          return HxPage(
            spacing: 12,
            children: [
              HxNotice(
                tone: HxTone.info,
                title: widget.dataSource.isDemonstration
                    ? s.demoEstimateNotice
                    : s.forecastEstimateNotice,
              ),
              HxSection(
                s.periodDays(estimate.days),
                trailing: const EstimateLabel(),
              ),
              HxChipBar(
                chips: [
                  for (final days in const [3, 7, 30])
                    HxChip(
                      label: s.periodDays(days),
                      selected: _days == days,
                      onTap: () => _changePeriod(days),
                    ),
                ],
              ),
              HxCard(
                children: [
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
                  _estimateCard(
                    s.estimatedShortfall,
                    estimate.shortfallPaisa,
                    color: estimate.shortfallPaisa > 0 ? AppColors.due : null,
                  ),
                ],
              ),
              HxInfoCard(
                title:
                    '${s.confidence}: ${(estimate.confidence * 100).round()}%',
                body: s.forecastExplanation,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _estimateCard(String label, int amountPaisa, {Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(child: Text(label, style: Hx.body)),
            const EstimateLabel(),
            const SizedBox(width: 10),
            Text(
              formatMoney(amountPaisa),
              style: Hx.amount.copyWith(color: color),
            ),
          ],
        ),
      );
}
