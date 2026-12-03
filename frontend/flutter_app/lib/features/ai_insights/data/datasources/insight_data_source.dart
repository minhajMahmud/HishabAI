import '../../domain/entities/business_insight.dart';

abstract interface class InsightDataSource {
  /// True when results are sample data; the screen then shows the demonstration notice.
  bool get isDemonstration;

  /// Name kept from Part 05; the API implementation returns real insights.
  Future<List<BusinessInsight>> loadDemonstrations({required bool isBangla});
}

class DemoInsightDataSource implements InsightDataSource {
  const DemoInsightDataSource();

  @override
  bool get isDemonstration => true;

  @override
  Future<List<BusinessInsight>> loadDemonstrations({
    required bool isBangla,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final now = DateTime.now();
    return [
      BusinessInsight(
        id: 'demo-stock',
        category: BusinessInsightCategory.inventory,
        title: isBangla ? 'মজুদের নমুনা অন্তর্দৃষ্টি' : 'Sample stock insight',
        description: isBangla
            ? 'উদাহরণ: কোনো পণ্যের মজুদ পর্যালোচনা করা যেতে পারে।'
            : 'Example: a product may need a stock review.',
        period: isBangla ? 'ডেমো' : 'Demonstration',
        recommendation: isBangla
            ? 'অর্ডারের আগে পণ্যের মজুদ পর্যালোচনা করুন।'
            : 'Review product stock before placing an order.',
        explanation: isBangla
            ? 'এটি ডেমো তথ্য। দোকানের কোনো তথ্য বিশ্লেষণ করা হয়নি।'
            : 'This is demonstration content. No shop data was analyzed.',
        priority: BusinessInsightPriority.medium,
        generatedAt: now,
      ),
      BusinessInsight(
        id: 'demo-cash',
        category: BusinessInsightCategory.cashFlow,
        title: isBangla
            ? 'নগদ প্রবাহের নমুনা অন্তর্দৃষ্টি'
            : 'Sample cash-flow insight',
        description: isBangla
            ? 'উদাহরণ: আসন্ন দায় নগদে প্রভাব ফেলতে পারে।'
            : 'Example: upcoming obligations can affect cash.',
        period: isBangla ? 'ডেমো' : 'Demonstration',
        recommendation: isBangla
            ? 'গ্রাহক ও সরবরাহকারীর বর্তমান বাকি দেখুন।'
            : 'Check current customer and supplier balances.',
        explanation: isBangla
            ? 'এটি ডেমো তথ্য, কোনো আর্থিক পূর্বাভাস নয়।'
            : 'This is demonstration content, not a financial prediction.',
        priority: BusinessInsightPriority.low,
        generatedAt: now,
        isEstimate: true,
      ),
      BusinessInsight(
        id: 'demo-alert',
        category: BusinessInsightCategory.alerts,
        title: isBangla ? 'ব্যবসার সতর্কতার নমুনা' : 'Sample business alert',
        description: isBangla
            ? 'উদাহরণ: গুরুত্বপূর্ণ ব্যবসার তথ্য পর্যালোচনা করুন।'
            : 'Example: review an important business signal.',
        period: isBangla ? 'ডেমো' : 'Demonstration',
        recommendation: isBangla
            ? 'সতর্কতার উৎস যাচাই করুন।'
            : 'Check the source of the alert.',
        explanation: isBangla
            ? 'এটি ডেমো সতর্কতা, কোনো দোকানের তথ্য থেকে তৈরি নয়।'
            : 'This is a demo alert, not generated from shop records.',
        priority: BusinessInsightPriority.high,
        generatedAt: now,
      ),
    ];
  }
}
