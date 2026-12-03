import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/widgets/bar_chart.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('bar chart paints, animates in, and exposes its summary', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: BarChart(
              values: [0, 500, 1200],
              labels: ['1', '', '3'],
              semanticSummary: 'Daily sales, total 17',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Daily sales, total 17'), findsOneWidget);
    semantics.dispose();
  });
}
