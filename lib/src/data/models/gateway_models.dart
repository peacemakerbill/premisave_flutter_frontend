import 'json_utils.dart';

/// One payment gateway as the wallet service reports it: whether deposits and withdrawals work, and when they do not,
/// why, the message staff wrote, when it should be back and which other gateways still work. Staff also get the notice
/// options and who last changed it.
class PaymentGateway {
  PaymentGateway(Map<String, dynamic> j)
      : code = strOr(j['code']),
        label = strOr(j['label'], strOr(j['code'])),
        depositsOpen = boolOr(j['depositsOpen'], true),
        withdrawalsOpen = boolOr(j['withdrawalsOpen'], true),
        reasonKind = str(j['reasonKind']),
        reasonLabel = str(j['reasonLabel']),
        message = str(j['message']),
        reopenAt = dateOrNull(j['reopenAt'])?.toLocal(),
        since = dateOrNull(j['since'] ?? j['closedAt'])?.toLocal(),
        depositAlternatives = stringList(j['depositAlternatives']),
        withdrawalAlternatives = stringList(j['withdrawalAlternatives']),
        notifyCustomers = strOr(j['notifyCustomers'], 'NONE'),
        notifyOnReopen = boolOr(j['notifyOnReopen']),
        alertStaff = boolOr(j['alertStaff'], true),
        closedBy = str(j['closedBy']),
        updatedBy = str(j['updatedBy']),
        updatedAt = dateOrNull(j['updatedAt'])?.toLocal(),
        lastNoticeAt = dateOrNull(j['lastNoticeAt'])?.toLocal(),
        lastNoticeCount = intOr(j['lastNoticeCount']);

  final String code;
  final String label;
  final bool depositsOpen;
  final bool withdrawalsOpen;

  /// OUTAGE, MAINTENANCE, SLOW, SECURITY or OTHER. Null while the gateway is fully on.
  final String? reasonKind;
  final String? reasonLabel;
  final String? message;
  final DateTime? reopenAt;
  final DateTime? since;
  final List<String> depositAlternatives;
  final List<String> withdrawalAlternatives;

  // Staff only.
  final String notifyCustomers;
  final bool notifyOnReopen;
  final bool alertStaff;
  final String? closedBy;
  final String? updatedBy;
  final DateTime? updatedAt;
  final DateTime? lastNoticeAt;
  final int lastNoticeCount;

  bool get available => depositsOpen && withdrawalsOpen;
  bool get fullyOff => !depositsOpen && !withdrawalsOpen;

  bool open(bool deposit) => deposit ? depositsOpen : withdrawalsOpen;

  List<String> alternatives(bool deposit) => deposit ? depositAlternatives : withdrawalAlternatives;

  /// "Deposits and withdrawals", "Deposits" or "Withdrawals", for whatever is switched off.
  String get affected {
    if (fullyOff) return 'Deposits and withdrawals';
    return depositsOpen ? 'Withdrawals' : 'Deposits';
  }

  /// A short status for a list row.
  String get statusText {
    if (available) return 'On';
    if (fullyOff) return 'Off';
    return depositsOpen ? 'Withdrawals off' : 'Deposits off';
  }
}

/// The staff view: every gateway plus what this person may do.
class GatewayAdminData {
  GatewayAdminData(Map<String, dynamic> j)
      : gateways = mapList(j['gateways']).map(PaymentGateway.new).toList(),
        canChange = boolOr(j['canChange']),
        recentDays = intOr(j['recentDays'], 90),
        staffAddressesConfigured = boolOr(j['staffAddressesConfigured']),
        maxMessageLength = intOr(j['maxMessageLength'], 300);

  final List<PaymentGateway> gateways;
  final bool canChange;
  final int recentDays;
  final bool staffAddressesConfigured;
  final int maxMessageLength;
}

/// One line of a gateway's history.
class GatewayEvent {
  GatewayEvent(Map<String, dynamic> j)
      : gateway = strOr(j['gateway']),
        action = strOr(j['action']),
        depositsOpen = boolOr(j['depositsOpen'], true),
        withdrawalsOpen = boolOr(j['withdrawalsOpen'], true),
        reasonKind = str(j['reasonKind']),
        message = str(j['message']),
        reopenAt = dateOrNull(j['reopenAt'])?.toLocal(),
        actor = str(j['actor']),
        at = dateOrNull(j['at'])?.toLocal(),
        notified = intOr(j['notified']),
        noticeKind = str(j['noticeKind']);

  final String gateway;
  final String action;
  final bool depositsOpen;
  final bool withdrawalsOpen;
  final String? reasonKind;
  final String? message;
  final DateTime? reopenAt;
  final String? actor;
  final DateTime? at;
  final int notified;
  final String? noticeKind;

  String get title {
    switch (action) {
      case 'SWITCHED_OFF':
        return 'Switched off';
      case 'SWITCHED_ON':
        return 'Switched on';
      case 'AUTO_SWITCHED_ON':
        return 'Switched on automatically';
      case 'NOTICE_SENT':
        return 'Notice sent again';
      default:
        return 'Changed';
    }
  }
}

/// Words for the reason kinds, in the order staff pick them.
const Map<String, String> gatewayReasons = <String, String>{
  'OUTAGE': 'Provider outage',
  'MAINTENANCE': 'Maintenance',
  'SLOW': 'Delays',
  'SECURITY': 'Security check',
  'OTHER': 'Something else',
};
