/// Locale-neutral, readable date/time for lists and details: 02/12/2026 · 16:05.
String formatDate(DateTime value) {
  final d = value.toLocal();
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

String formatDateTime(DateTime value) {
  final d = value.toLocal();
  return '${formatDate(d)} · ${_two(d.hour)}:${_two(d.minute)}';
}

String _two(int n) => n.toString().padLeft(2, '0');
