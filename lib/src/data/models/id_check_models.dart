import 'json_utils.dart';

/// The kinds of document the identity check accepts. [api] is the value the auth service expects.
enum IdDocumentType {
  nationalId('NATIONAL_ID', 'National ID', 'Identity card', true),
  drivingLicence('DRIVING_LICENCE', 'Driving licence', 'Licence card', true),
  passport('PASSPORT', 'Passport', 'The page with your photo and the two lines of letters and < signs', false),
  residencePermit('RESIDENCE_PERMIT', 'Residence permit', 'Permit card', true);

  const IdDocumentType(this.api, this.label, this.frontHint, this.hasBack);

  final String api;
  final String label;

  /// What the front picture should show.
  final String frontHint;

  /// Whether the document usually has a second side worth photographing.
  final bool hasBack;
}

/// One thing the check looked at, with the plain reason it passed or failed.
class IdCheckItem {
  IdCheckItem(Map<String, dynamic> j)
      : code = strOr(j['code']),
        title = strOr(j['title']),
        passed = boolOr(j['passed']),
        detail = strOr(j['detail']);

  final String code;
  final String title;
  final bool passed;
  final String detail;
}

/// The answer of `POST /profile/id-verification` and `GET /profile/id-verification`.
class IdCheckResult {
  IdCheckResult(Map<String, dynamic> j)
      : verified = boolOr(j['verified']),
        status = strOr(j['status']),
        message = strOr(j['message']),
        checks = mapList(j['checks']).map(IdCheckItem.new).toList(),
        idType = strOr(j['idType']),
        idNumberMasked = strOr(j['idNumberMasked']),
        expiresAt = str(j['expiresAt']),
        attemptsLeftToday = j['attemptsLeftToday'] is num ? (j['attemptsLeftToday'] as num).toInt() : null;

  final bool verified;

  /// VERIFIED, REJECTED or NEEDS_NUMBER.
  final String status;
  final String message;
  final List<IdCheckItem> checks;
  final String idType;
  final String idNumberMasked;
  final String? expiresAt;
  final int? attemptsLeftToday;

  bool get needsNumber => status == 'NEEDS_NUMBER';
  List<IdCheckItem> get failed => checks.where((c) => !c.passed).toList();
}
