import 'json_utils.dart';

/// One setting an administrator can see and change on a service: an address, a limit or a switch.
class RuntimeSetting {
  RuntimeSetting(Map<String, dynamic> j)
      : key = strOr(j['key']),
        label = strOr(j['label'], strOr(j['key'])),
        group = strOr(j['group'], 'General'),
        kind = strOr(j['kind'], 'text'),
        description = strOr(j['description']),
        envName = str(j['envName']),
        restart = boolOr(j['restart']),
        choices = stringList(j['choices']),
        source = strOr(j['source'], 'ENV'),
        overridden = boolOr(j['overridden']),
        value = str(j['value']),
        envValue = str(j['envValue']),
        pendingRestart = boolOr(j['pendingRestart']),
        updatedBy = str(j['updatedBy']),
        updatedAt = dateOrNull(j['updatedAt']);

  final String key;
  final String label;
  final String group;

  /// text, url, number, switch or choice.
  final String kind;
  final String description;

  /// The variable in .env that gives the value when nothing is saved.
  final String? envName;

  /// A change reaches the running service only after it restarts.
  final bool restart;
  final List<String> choices;

  /// DATABASE when an administrator saved the value, ENV when .env gives it.
  final String source;
  final bool overridden;
  final String? value;
  final String? envValue;

  /// Saved since the service started, and not applied yet.
  final bool pendingRestart;
  final String? updatedBy;
  final DateTime? updatedAt;

  bool get isSwitch => kind == 'switch';
  bool get isOn => (value ?? '').toLowerCase() != 'false';
  bool get isFeature => key.startsWith('feature.');
}

/// What a service says about itself, and its settings.
class ServiceSettings {
  ServiceSettings(Map<String, dynamic> j)
      : info = asMap(j['service']),
        settings = mapList(j['settings']).map(RuntimeSetting.new).toList();

  final Map<String, dynamic> info;
  final List<RuntimeSetting> settings;

  int get overrides => settings.where((s) => s.overridden).length;
  List<String> get pendingRestart => stringList(info['pendingRestart']);
  DateTime? get startedAt => dateOrNull(info['startedAt']);
  int get uptimeSeconds => intOr(info['uptimeSeconds']);
  String get profiles => stringList(info['profiles']).join(', ');
  List<RuntimeSetting> get features => settings.where((s) => s.isFeature).toList();
}

/// One microservice the admin dashboard can manage.
class PlatformService {
  const PlatformService(this.id, this.name, this.description);

  final String id;
  final String name;
  final String description;
}

const List<PlatformService> platformServices = <PlatformService>[
  PlatformService('auth', 'Accounts and sign in', 'People, sessions, security rules and home owner applications.'),
  PlatformService('wallet', 'Wallet and payments', 'Wallets, M-Pesa, cards, PayPal, Flutterwave, crypto and the payments API.'),
  PlatformService('listing', 'Listings and bookings', 'Properties for sale and rent, bookings, escrow and exchange rates.'),
  PlatformService('property', 'Property management', 'Leases, rent, utilities, maintenance and notices.'),
  PlatformService('messenger', 'Messages and calls', 'Chats, groups, statuses, files and video calls.'),
  PlatformService('developer', 'Developer portal', 'Show or hide the developer sign in page, dashboard and payments API for businesses.'),
];
