import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hishab_ui.dart';

/// Card that shows the chosen customer or supplier and opens the list to change it.
class PartyPicker extends StatelessWidget {
  const PartyPicker({
    super.key,
    required this.label,
    required this.hint,
    required this.names,
    required this.selected,
    required this.onChanged,
    this.noneLabel,
    this.emptyIcon = Icons.person_outline,
    this.required = false,
  });

  final String label;
  final String hint;

  /// Party ID to name.
  final Map<String, String> names;
  final String? selected;
  final ValueChanged<String?> onChanged;

  /// Adds a first choice that clears the selection.
  final String? noneLabel;
  final IconData emptyIcon;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final name = names[selected];
    const border = OutlineInputBorder(borderSide: BorderSide.none);
    return HxCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      children: [
        Row(
          children: [
            if (name == null)
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(emptyIcon, size: 28, color: AppColors.primary),
              )
            else
              HxAvatar(name, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(label, style: Hx.body),
                    DropdownButtonFormField<String>(
                      // Rebuilt when the list changes kind, so an old choice never stays on screen.
                      key: ValueKey(label),
                      isExpanded: true,
                      initialValue: name == null ? null : selected,
                      hint: Text(hint, overflow: TextOverflow.ellipsis),
                      icon: const Icon(
                        Icons.keyboard_arrow_down,
                        size: 28,
                        color: AppColors.text,
                      ),
                      // Dropdown text ignores the surrounding style, so keep the theme's Bangla font.
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(vertical: 4),
                        border: border,
                        enabledBorder: border,
                        focusedBorder: border,
                        errorBorder: border,
                        focusedErrorBorder: border,
                      ),
                      items: [
                        if (noneLabel != null)
                          DropdownMenuItem(child: Text(noneLabel!)),
                        for (final MapEntry(key: id, value: name)
                            in names.entries)
                          DropdownMenuItem(
                            value: id,
                            child: Text(name, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: onChanged,
                      validator: (value) =>
                          required && value == null ? hint : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
