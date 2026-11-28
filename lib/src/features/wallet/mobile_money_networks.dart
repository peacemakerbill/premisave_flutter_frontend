import '../../data/models/country.dart';

/// One mobile money network in one country, with the code Flutterwave takes for it.
class MobileMoneyNetwork {
  const MobileMoneyNetwork(this.countryCode, this.code, this.name);

  /// ISO country code, for example GH.
  final String countryCode;

  /// What Flutterwave is sent, in the case it expects.
  final String code;

  /// What the person recognises, for example "MTN MoMo".
  final String name;

  Country? get country => Country.byCode(countryCode);

  String get countryName => country?.name ?? countryCode;

  /// The calling code without a plus, for example 233.
  String get dial => country?.dial ?? '';

  /// The value a form field holds: the country is part of it because one code (MTN) is used in many countries.
  String get value => '$countryCode:$code';

  /// Everything a person might type to find it: network, code, country and calling code.
  String get label => '$name, $countryName';

  String get description => dial.isEmpty ? 'Code $code' : '+$dial, code $code';
}

/// The networks offered when linking Flutterwave mobile money. Flutterwave adds networks over time, so a person whose
/// network is missing can type its code instead.
const List<MobileMoneyNetwork> mobileMoneyNetworks = <MobileMoneyNetwork>[
  MobileMoneyNetwork('GH', 'MTN', 'MTN MoMo'),
  MobileMoneyNetwork('GH', 'VODAFONE', 'Telecel Cash (Vodafone)'),
  MobileMoneyNetwork('GH', 'AIRTELTIGO', 'AirtelTigo Money'),
  MobileMoneyNetwork('KE', 'Mpesa', 'M-Pesa'),
  MobileMoneyNetwork('KE', 'airtel', 'Airtel Money'),
  MobileMoneyNetwork('UG', 'MTN', 'MTN Mobile Money'),
  MobileMoneyNetwork('UG', 'AIRTEL', 'Airtel Money'),
  MobileMoneyNetwork('RW', 'MTN', 'MTN Mobile Money'),
  MobileMoneyNetwork('RW', 'AIRTEL', 'Airtel Money'),
  MobileMoneyNetwork('TZ', 'AIRTEL', 'Airtel Money'),
  MobileMoneyNetwork('TZ', 'TIGO', 'Tigo Pesa'),
  MobileMoneyNetwork('TZ', 'HALOPESA', 'Halopesa'),
  MobileMoneyNetwork('ZM', 'MTN', 'MTN Mobile Money'),
  MobileMoneyNetwork('ZM', 'AIRTEL', 'Airtel Money'),
  MobileMoneyNetwork('MW', 'AIRTEL', 'Airtel Money'),
  MobileMoneyNetwork('MW', 'TNM', 'TNM Mpamba'),
  MobileMoneyNetwork('CM', 'MTN', 'MTN Mobile Money'),
  MobileMoneyNetwork('CM', 'ORANGE', 'Orange Money'),
  MobileMoneyNetwork('CI', 'MTN', 'MTN Mobile Money'),
  MobileMoneyNetwork('CI', 'ORANGE', 'Orange Money'),
  MobileMoneyNetwork('CI', 'MOOV', 'Moov Money'),
  MobileMoneyNetwork('CI', 'WAVE', 'Wave'),
  MobileMoneyNetwork('SN', 'ORANGE', 'Orange Money'),
  MobileMoneyNetwork('SN', 'WAVE', 'Wave'),
  MobileMoneyNetwork('SN', 'FREE', 'Free Money'),
  MobileMoneyNetwork('BF', 'ORANGE', 'Orange Money'),
  MobileMoneyNetwork('BF', 'MOOV', 'Moov Money'),
];

/// The catalogue entry for a saved network code, using the number's calling code to tell countries apart.
MobileMoneyNetwork? findMobileMoneyNetwork(String code, String phone) {
  final wanted = code.trim().toLowerCase();
  if (wanted.isEmpty) return null;
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  MobileMoneyNetwork? first;
  for (final n in mobileMoneyNetworks) {
    if (n.code.toLowerCase() != wanted) continue;
    first ??= n;
    if (n.dial.isNotEmpty && digits.startsWith(n.dial)) return n;
  }
  return first;
}

/// The number with its country code and no signs or spaces, the way Flutterwave takes it. A number that starts with a
/// zero loses it, and a number that already starts with the calling code is left alone.
String mobileMoneyNumber(String raw, String dial) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (raw.trim().startsWith('+') || digits.startsWith('00')) {
    return digits.startsWith('00') ? digits.substring(2) : digits;
  }
  if (dial.isEmpty || digits.startsWith(dial)) return digits;
  if (digits.startsWith('0')) digits = digits.substring(1);
  return '$dial$digits';
}
