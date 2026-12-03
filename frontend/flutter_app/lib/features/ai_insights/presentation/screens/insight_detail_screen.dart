import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/estimate_label.dart';
import '../../domain/entities/business_insight.dart';

/// SCR-AI-06 — FR-AI-04. Explains demonstration recommendations without asserting real shop analysis.
class InsightDetailScreen extends StatelessWidget {
  const InsightDetailScreen({super.key, required this.insight});

  final BusinessInsight insight;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.insightExplanation)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          MaterialBanner(
            content: Text(s.demoInsightsNotice),
            leading: const Icon(Icons.info_outline),
            actions: [const SizedBox.shrink()],
          ),
          const SizedBox(height: AppSpacing.m),
          Text(insight.title, style: Theme.of(context).textTheme.titleLarge),
          if (insight.isEstimate) const EstimateLabel(),
          const SizedBox(height: AppSpacing.m),
          Text(insight.description),
          const SizedBox(height: AppSpacing.l),
          Text(
            s.recommendation,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(insight.recommendation),
          const SizedBox(height: AppSpacing.l),
          Text(
            s.insightExplanation,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(insight.explanation),
          if (insight.supportingMetric != null) ...[
            const SizedBox(height: AppSpacing.l),
            Text(
              s.supportingData,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(insight.supportingMetric!),
          ],
          const SizedBox(height: AppSpacing.l),
          Text('${s.currentPeriod}: ${insight.period}'),
        ],
      ),
    );
  }
}
