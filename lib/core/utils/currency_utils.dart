/// Money is stored as integer sen (RM 1.00 = 100) to avoid double rounding.
String formatRM(int sen) {
  final neg = sen < 0;
  final abs = sen.abs();
  final whole = (abs ~/ 100)
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final cents = (abs % 100).toString().padLeft(2, '0');
  return '${neg ? '-' : ''}RM $whole.$cents';
}

int parseSen(String text) {
  final v = double.tryParse(text.replaceAll(',', '').trim());
  return v == null ? 0 : (v * 100).round();
}