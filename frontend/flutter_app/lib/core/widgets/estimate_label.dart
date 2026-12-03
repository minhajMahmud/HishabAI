import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';

/// Marks a projected value so it cannot be mistaken for a recorded amount.
class EstimateLabel extends StatelessWidget {
  const EstimateLabel({super.key});

  @override
  Widget build(BuildContext context) => Chip(
    avatar: const Icon(Icons.info_outline, size: 18),
    label: Text(AppStrings.of(context).estimateLabel),
    visualDensity: VisualDensity.compact,
  );
}
