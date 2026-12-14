import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Design money style: `৳ 18,450`, decimals only when there are paisa (`৳ 12.50`).
String formatMoney(int paisa) {
  final abs = paisa.abs();
  final taka = (abs ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final rest = abs % 100 == 0
      ? ''
      : '.${(abs % 100).toString().padLeft(2, '0')}';
  return '${paisa < 0 ? '-' : ''}৳ $taka$rest';
}

class MoneyText extends StatelessWidget {
  const MoneyText(this.paisa, {super.key, this.color, this.style});

  final int paisa;
  final Color? color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    formatMoney(paisa),
    // An explicit [color] wins over [style]'s colour; a bare [style] is used as given.
    style: color == null && style != null
        ? style
        : (style ??
                  AppTypography.money(Theme.of(context).textTheme.titleMedium))
              ?.copyWith(color: color ?? AppColors.text),
  );
}
