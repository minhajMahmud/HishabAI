import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
      body: HxPage(
        spacing: 12,
        children: [
          HxNotice(tone: HxTone.info, title: s.demoInsightsNotice),
          HxCard(
            divided: false,
            color: Hx.warnTint,
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      insight.title,
                      style: Hx.title.copyWith(fontSize: 17),
                    ),
                  ),
                  if (insight.isEstimate) const EstimateLabel(),
                ],
              ),
              const SizedBox(height: 8),
              Text(insight.description, style: Hx.body),
            ],
          ),
          HxInfoCard(title: s.recommendation, body: insight.recommendation),
          HxInfoCard(title: s.insightExplanation, body: insight.explanation),
          if (insight.supportingMetric != null)
            HxInfoCard(
              title: s.supportingData,
              body: insight.supportingMetric!,
            ),
          Text('${s.currentPeriod}: ${insight.period}', style: Hx.subtitle),
        ],
      ),
    );
  }
}
