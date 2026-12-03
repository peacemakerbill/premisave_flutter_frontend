/// A price short enough for a map pin: "$45K", "KES 1.2M", "USD 950".
String compactPrice(double? value, String currency) {
  if (value == null) return 'View';
  final prefix = currency == 'USD' ? r'$' : '$currency ';
  String trim(double v) => v >= 100 || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  if (value >= 1000000) return '$prefix${trim(value / 1000000)}M';
  if (value >= 10000) return '$prefix${trim(value / 1000)}K';
  if (value >= 1000) return '$prefix${(value / 1000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}K';
  return '$prefix${value.round()}';
}
