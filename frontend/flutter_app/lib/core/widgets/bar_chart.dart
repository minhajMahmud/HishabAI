import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Simple vertical bar chart drawn with CustomPaint (no chart package). Bars grow in on first show.
/// [semanticSummary] is read by screen readers, since the painted bars are not accessible.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.semanticSummary,
    this.height = 160,
  });

  final List<int> values;

  /// One label per bar; empty strings are skipped so dense charts stay readable.
  final List<String> labels;
  final String semanticSummary;
  final double height;

  @override
  Widget build(BuildContext context) {
    assert(values.length == labels.length, 'one label per bar');
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: AppColors.textMuted);
    return Semantics(
      label: semanticSummary,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: AppMotion.reduced(context) ? 1 : 0, end: 1),
          duration: AppMotion.slow,
          curve: AppMotion.standard,
          builder: (context, progress, _) => CustomPaint(
            size: Size.infinite,
            painter: _BarPainter(
              values: values,
              labels: labels,
              progress: progress,
              labelStyle: style ?? const TextStyle(fontSize: 11),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.values,
    required this.labels,
    required this.progress,
    required this.labelStyle,
  });

  final List<int> values;
  final List<String> labels;
  final double progress;
  final TextStyle labelStyle;

  static const _labelHeight = 18.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final chartHeight = size.height - _labelHeight;
    final slot = size.width / values.length;
    final barWidth = (slot * 0.6).clamp(2.0, 32.0);
    final bar = Paint()..color = AppColors.primary;
    final baseline = Paint()
      ..color = AppColors.outline
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, chartHeight),
      Offset(size.width, chartHeight),
      baseline,
    );
    for (var i = 0; i < values.length; i++) {
      final x = slot * i + (slot - barWidth) / 2;
      if (maxValue > 0 && values[i] > 0) {
        final h = chartHeight * values[i] / maxValue * progress;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x, chartHeight - h, barWidth, h),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          bar,
        );
      }
      if (labels[i].isEmpty) continue;
      final text = TextPainter(
        text: TextSpan(text: labels[i], style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slot * 3);
      text.paint(
        canvas,
        Offset(x + barWidth / 2 - text.width / 2, chartHeight + 3),
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.progress != progress || old.values != values || old.labels != labels;
}
