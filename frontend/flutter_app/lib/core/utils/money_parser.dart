/// Bangla digits (৫০০) as typed on a Bangla keyboard -> ASCII (500).
String latinDigits(String value) => value.replaceAllMapped(
  RegExp('[০-৯]'),
  (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}',
);

/// Bangla digits, thousands commas, spaces and a taka sign or word ("৳ ১,২০০", "৫০০ টাকা") -> "1200".
String _plainNumber(String value) => latinDigits(value)
    .replaceAll(RegExp(r'৳|টাকা|tk\.?|taka|[,\s]', caseSensitive: false), '');

int? parseMoneyPaisa(String value) {
  final normalized = _plainNumber(value);
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  if (parts.first.length > 10) return null;
  final whole = int.tryParse(parts.first);
  if (whole == null) return null;
  final fraction = parts.length == 1 ? '00' : parts[1].padRight(2, '0');
  final minor = int.tryParse(fraction);
  if (minor == null) return null;
  return whole * 100 + minor;
}

double? parseQuantity(String value) {
  final normalized = latinDigits(value).trim().replaceAll(',', '');
  if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(normalized)) return null;
  return double.tryParse(normalized);
}

/// Text for an editable amount box: `500`, or `12.50` when there are paisa.
String moneyInput(int paisa) =>
    paisa % 100 == 0 ? '${paisa ~/ 100}' : (paisa / 100).toStringAsFixed(2);
