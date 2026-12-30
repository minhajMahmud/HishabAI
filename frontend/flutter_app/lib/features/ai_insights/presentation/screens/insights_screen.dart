import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/motion.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/estimate_label.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
    this.syncFirst,
  });

  final InsightDataSource dataSource;

  /// Sends this device's unsynced records first, so the analysis sees every sale; returns an SRS
  /// error ID when something did not go through (insights then use what the server already has).
  final Future<String?> Function()? syncFirst;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  BusinessInsightCategory? _filter;
  late Future<List<BusinessInsight>> _loading;
  bool _started = false;
  String? _syncError;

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
    final isBangla = AppStrings.of(context).isBn;
    _loading = () async {
      final error = await widget.syncFirst?.call();
      if (mounted) setState(() => _syncError = error);
      return widget.dataSource.loadDemonstrations(isBangla: isBangla);
    }();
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
          return HxPage(
            children: [
              if (widget.dataSource.isDemonstration) ...[
                HxNotice(tone: HxTone.info, title: s.demoInsightsNotice),
                Hx.gap,
              ] else ...[
                HxNotice(
                  tone: _syncError == null ? HxTone.info : HxTone.warning,
                  title: _syncError == null
                      ? s.insightsFromYourData
                      : s.insightsSyncFailed,
                ),
                Hx.gap,
              ],
              HxChipBar(
                chips: [
                  for (final (value, label) in [
                    (null, s.allNotifications),
                    (BusinessInsightCategory.sales, s.salesInsights),
                    (BusinessInsightCategory.inventory, s.stockInsights),
                    (BusinessInsightCategory.dues, s.dueInsights),
                    (BusinessInsightCategory.cashFlow, s.cashFlowInsights),
                    (BusinessInsightCategory.alerts, s.businessNotifications),
                  ])
                    HxChip(
                      label: label,
                      selected: _filter == value,
                      onTap: () => setState(() => _filter = value),
                    ),
                ],
              ),
              Hx.gap,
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
    // Design tints: high = rose, medium = amber, low = white.
    final tint = switch (insight.priority) {
      BusinessInsightPriority.high => Hx.dueTint,
      BusinessInsightPriority.medium => Hx.warnTint,
      BusinessInsightPriority.low => AppColors.surface,
    };
    return FadeSlideIn(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: tint,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(insight.title, style: Hx.section)),
                      if (insight.isEstimate) const EstimateLabel(),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(insight.description, style: Hx.body),
                  if (insight.supportingMetric != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${s.supportingData}: ${insight.supportingMetric}',
                      style: Hx.subtitle,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(label: priority, color: priorityColor),
                      Text(
                        '${_categoryLabel(s, insight.category)} · ${insight.period}',
                        style: Hx.subtitle,
                      ),
                      Text(
                        '${s.insightExplanation} ›',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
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
