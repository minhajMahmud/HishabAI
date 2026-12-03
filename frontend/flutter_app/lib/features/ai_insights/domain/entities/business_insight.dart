enum BusinessInsightCategory { sales, inventory, dues, cashFlow, alerts }

enum BusinessInsightPriority { low, medium, high }

class BusinessInsight {
  const BusinessInsight({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.period,
    required this.recommendation,
    required this.explanation,
    required this.priority,
    required this.generatedAt,
    this.supportingMetric,
    this.isEstimate = false,
  });

  final String id;
  final BusinessInsightCategory category;
  final String title;
  final String description;
  final String period;
  final String recommendation;
  final String explanation;
  final BusinessInsightPriority priority;
  final DateTime generatedAt;
  final String? supportingMetric;
  final bool isEstimate;
}
