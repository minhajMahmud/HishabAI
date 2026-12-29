import '../../../../core/network/api_client.dart';
import '../../domain/entities/business_insight.dart';
import 'insight_data_source.dart';

/// GET /insights: computed by the backend from the shop's synced records.
class ApiInsightDataSource implements InsightDataSource {
  ApiInsightDataSource(this._client);

  final ApiClient _client;

  @override
  bool get isDemonstration => false;

  @override
  Future<List<BusinessInsight>> loadDemonstrations({
    required bool isBangla,
  }) async {
    final rows =
        await _client.get('/insights', query: {'lang': isBangla ? 'bn' : 'en'})
            as List;
    return [
      for (final m in rows.cast<Map<String, dynamic>>())
        BusinessInsight(
          id: m['id'] as String,
          category: BusinessInsightCategory.values.byName(
            m['category'] as String,
          ),
          title: m['title'] as String,
          description: m['description'] as String,
          period: m['period'] as String,
          recommendation: m['recommendation'] as String,
          explanation: m['explanation'] as String,
          priority: BusinessInsightPriority.values.byName(
            m['priority'] as String,
          ),
          generatedAt: DateTime.parse(m['generated_at'] as String).toLocal(),
          supportingMetric: m['supporting_metric'] as String?,
          isEstimate: m['is_estimate'] as bool,
        ),
    ];
  }
}
