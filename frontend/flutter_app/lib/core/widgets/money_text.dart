import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

String formatMoney(int paisa) => '৳${(paisa / 100).toStringAsFixed(2)}';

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
