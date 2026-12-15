import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';

/// Pill for a server stock status (`out_of_stock`, `low`, `dead`, `normal`).
class StockStatusBadge extends StatelessWidget {
  const StockStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'out_of_stock' || 'low' => (Hx.dueTint, AppColors.due),
      'dead' => (Hx.warnTint, AppColors.warning),
      _ => (Hx.successTint, AppColors.success),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        AppStrings.of(context).stockStatusLabel(status),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
