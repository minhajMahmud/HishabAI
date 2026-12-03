int? parseMoneyPaisa(String value) {
  final normalized = value.trim().replaceAll(',', '');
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
  final normalized = value.trim();
  if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(normalized)) return null;
  return double.tryParse(normalized);
}
