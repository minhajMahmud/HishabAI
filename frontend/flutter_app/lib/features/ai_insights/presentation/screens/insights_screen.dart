import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/motion.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/estimate_label.dart';
import '../../../../core/widgets/filter_pill_bar.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../data/datasources/insight_data_source.dart';
import '../../domain/entities/business_insight.dart';
import 'insight_detail_screen.dart';

/// SCR-AI-05 — FR-AI-01..03, FR-INV-04. Demo insights are labelled and not generated from shop records.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    this.dataSource = const DemoInsightDataSource(),
  });

  final InsightDataSource dataSource;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  BusinessInsightCategory? _filter;
  late Future<List<BusinessInsight>> _loading;
  bool _started = false;

  @override
  void didUpdateWidget(covariant InsightsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataSource != widget.dataSource) {
      setState(_load);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  void _load() {
    _loading = widget.dataSource.loadDemonstrations(
      isBangla: AppStrings.of(context).isBn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.insights),
        actions: [
          IconButton(
            tooltip: s.retry,
            onPressed: () => setState(_load),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<BusinessInsight>>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StateView(
              icon: Icons.error_outline,
              message: s.error(
                snapshot.error is ApiException
                    ? (snapshot.error! as ApiException).errorId
                    : 'ERR-AI-001',
              ),
              actionLabel: s.retry,
              onAction: () => setState(_load),
            );
          }
          if (!snapshot.hasData) return const StateView.loading();
          final insights = snapshot.data!
              .where((item) => _filter == null || item.category == _filter)
              .toList();
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              if (widget.dataSource.isDemonstration) ...[
                MaterialBanner(
                  content: Text(s.demoInsightsNotice),
                  leading: const Icon(Icons.info_outline),
                  actions: [const SizedBox.shrink()],
                ),
                const SizedBox(height: AppSpacing.m),
              ],
              FilterPillBar<BusinessInsightCategory?>(
                selected: _filter,
                onSelected: (category) => setState(() => _filter = category),
                options: [
                  FilterPillOption(value: null, label: s.allNotifications),
                  FilterPillOption(
                    value: BusinessInsightCategory.sales,
                    label: s.salesInsights,
                  ),
                  FilterPillOption(
                    value: BusinessInsightCategory.inventory,
                    label: s.stockInsights,
                  ),
                  FilterPillOption(
                    value: BusinessInsightCategory.dues,
                    label: s.dueInsights,
                  ),
                  FilterPillOption(
                    value: BusinessInsightCategory.cashFlow,
                    label: s.cashFlowInsights,
                  ),
                  FilterPillOption(
                    value: BusinessInsightCategory.alerts,
                    label: s.businessNotifications,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s),
              if (insights.isEmpty)
                SizedBox(
                  height: 260,
                  child: StateView(
                    icon: Icons.lightbulb_outline,
                    message: s.noInsights,
                  ),
                )
              else
                for (final (index, insight) in insights.indexed)
                  _InsightCard(
                    index: index,
                    insight: insight,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => InsightDetailScreen(insight: insight),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

}

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    required this.insight,
    required this.onTap,
    this.index = 0,
  });

  final int index;

  final BusinessInsight insight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (priority, priorityColor) = switch (insight.priority) {
      BusinessInsightPriority.low => (s.lowPriority, AppColors.textMuted),
      BusinessInsightPriority.medium => (s.mediumPriority, AppColors.warning),
      BusinessInsightPriority.high => (s.highPriority, AppColors.due),
    };
    return FadeSlideIn(
      index: index,
      child: Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        insight.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (insight.isEstimate) const EstimateLabel(),
                  ],
                ),
                const SizedBox(height: AppSpacing.s),
                Text(insight.description),
                const SizedBox(height: AppSpacing.s),
                Row(
                  children: [
                    StatusPill(label: priority, color: priorityColor),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Text(
                        insight.period,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                if (insight.supportingMetric != null)
                  Text('${s.supportingData}: ${insight.supportingMetric}'),
                Text(
                  '${_categoryLabel(s, insight.category)} · ${s.generatedAt}: '
                  '${insight.generatedAt.toLocal().toString().substring(0, 16)}',
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: onTap,
                    child: Text(s.insightExplanation),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _categoryLabel(AppStrings s, BusinessInsightCategory category) =>
      switch (category) {
        BusinessInsightCategory.sales => s.salesInsights,
        BusinessInsightCategory.inventory => s.stockInsights,
        BusinessInsightCategory.dues => s.dueInsights,
        BusinessInsightCategory.cashFlow => s.cashFlowInsights,
        BusinessInsightCategory.alerts => s.businessNotifications,
      };
}
