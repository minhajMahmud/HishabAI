import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';

/// Search box with a leading icon and a clear button that appears once text is entered.
class AppSearchField extends StatefulWidget {
  const AppSearchField({super.key, required this.onChanged, this.label});

  final ValueChanged<String> onChanged;

  /// Defaults to the localized "Search".
  final String? label;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return TextField(
      controller: _controller,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.label ?? s.search,
        prefixIcon: const Icon(Icons.search, size: 26),
        suffixIcon: ValueListenableBuilder(
          valueListenable: _controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: s.clear,
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                ),
        ),
      ),
      onChanged: widget.onChanged,
    );
  }
}
