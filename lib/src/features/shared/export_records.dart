import '../../core/export/export_models.dart';
import '../../core/utils/money.dart';
import '../../data/models/json_utils.dart';
import 'media_viewer.dart' show looksLikeImageUrl, looksLikePdfUrl;
import 'resource_view.dart' show Json, displayValue, humanize;

// Turns the records of a list into a table to export. The rules match what the detail sheet shows: machine ids are left
// out because nobody can read them, an amount that comes with a currency is written with it, dates and flags are written
// for people. Anything that looks like a secret never leaves the app.

const Set<String> _alwaysSkip = <String>{'_id', '__v', '_class', 'version'};
const Set<String> _recordKeys = <String>{'createdAt', 'updatedAt', 'deletedAt', 'createdDate', 'lastModifiedDate'};
const Set<String> _quietFlags = <String>{'deleted', 'archived', 'isDeleted', 'isArchived'};
const Set<String> _currencyKeys = <String>{'currency', 'currencyCode'};

final RegExp _secretKey = RegExp(r'(password|passcode|secret|token|apikey|api_key|privatekey|credential|cvv|otp|signature|pin$)', caseSensitive: false);
final RegExp _machineId = RegExp(r'^[0-9a-fA-F]{20,}$|^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F-]{20,}$');
final RegExp _moneyKey = RegExp(r'(amount|total|price|rate|fee|balance|rent|cost|deposit|charge|commission|revenue|payout)', caseSensitive: false);

/// Numbers that are really text: a phone number, a code, a reference, a postal code. They keep their digits as they are.
final RegExp _textualNumberKey = RegExp(r'(phone|mobile|msisdn|number|code|reference|ref$|zip|postal|account|id$)', caseSensitive: false);

bool _isIdKey(String key) => key == 'id' || key.endsWith('Id') || key.endsWith('Ids') || key.endsWith('ID');

String _leaf(String path) {
  final i = path.lastIndexOf('.');
  return i < 0 ? path : path.substring(i + 1);
}

/// One record as a flat map of dotted paths to plain values.
Map<String, Object?> _flatten(Json record, Set<String> hidden, String prefix, int depth, {required bool showIds}) {
  final out = <String, Object?>{};
  record.forEach((key, value) {
    final path = prefix.isEmpty ? key : '$prefix.$key';
    if (_alwaysSkip.contains(key) || hidden.contains(key) || hidden.contains(path)) return;
    if (_secretKey.hasMatch(key)) return;
    if (value == null) return;
    if (value is String && value.trim().isEmpty) return;
    if (value is List && value.isEmpty) return;
    if (!showIds && _isIdKey(key) && value is String && _machineId.hasMatch(value)) return;
    if (_quietFlags.contains(key) && value == false) return;
    if (value is Map) {
      if (depth < 2) out.addAll(_flatten(asMap(value), hidden, path, depth + 1, showIds: showIds));
      return;
    }
    if (value is List) {
      // A list of records is too deep for one cell. A list of plain values becomes one text.
      if (value.any((e) => e is Map || e is List)) return;
      final texts = value.where((e) => e != null).map((e) => '$e').where((e) => !(looksLikeImageUrl(e) || looksLikePdfUrl(e))).toList();
      if (texts.isEmpty) return;
      out[path] = texts.map((e) => displayValue(e)).join(', ');
      return;
    }
    if (value is String && (looksLikeImageUrl(value) || looksLikePdfUrl(value))) return;
    out[path] = value;
  });
  return out;
}

/// The table for [records]. [hidden] names fields to leave out, the same set a list gives its detail sheet.
ExportTable tableFromRecords(
  List<Json> records, {
  required String title,
  String? subtitle,
  Set<String> hidden = const <String>{},
  String? fileStem,
  bool showIds = false,
}) {
  final flat = <Map<String, Object?>>[for (final r in records) _flatten(r, hidden, '', 0, showIds: showIds)];
  final currencies = <String?>[
    for (final r in records) () {
      final c = r['currency'] ?? r['currencyCode'];
      return c is String && c.trim().isNotEmpty ? c.trim().toUpperCase() : null;
    }(),
  ];

  // Columns in the order the records first mention them, with the "created" and "changed" dates last.
  final seen = <String>[];
  for (final f in flat) {
    for (final k in f.keys) {
      if (!seen.contains(k)) seen.add(k);
    }
  }
  final keys = <String>[...seen.where((k) => !_recordKeys.contains(_leaf(k))), ...seen.where((k) => _recordKeys.contains(_leaf(k)))];

  bool isMoneyColumn(String key) {
    if (!_moneyKey.hasMatch(_leaf(key))) return false;
    for (var i = 0; i < flat.length; i++) {
      final v = flat[i][key];
      if (v is num && currencies[i] != null) return true;
    }
    return false;
  }

  final money = <String>{for (final k in keys) if (isMoneyColumn(k)) k};
  final shown = <String>[for (final k in keys) if (!(money.isNotEmpty && _currencyKeys.contains(_leaf(k)) && !k.contains('.'))) k];

  final columns = <ExportColumn>[];
  final rows = <List<ExportCell>>[for (final _ in flat) <ExportCell>[]];
  for (final key in shown) {
    var allNumbers = true;
    var any = false;
    final cells = <ExportCell>[];
    for (var i = 0; i < flat.length; i++) {
      final v = flat[i][key];
      final ExportCell cell;
      if (v == null) {
        cell = const ExportCell.empty();
      } else if (v is num && money.contains(key) && currencies[i] != null) {
        cell = ExportCell(formatMoney(v, currencies[i]!), number: v, format: ExportNumberFormat.decimal);
      } else if (v is num && !_textualNumberKey.hasMatch(_leaf(key))) {
        cell = ExportCell(displayValue(v), number: v, format: v is int ? ExportNumberFormat.integer : ExportNumberFormat.decimal);
      } else {
        cell = ExportCell(displayValue(v));
      }
      if (v != null) {
        any = true;
        if (!cell.isNumber) allNumbers = false;
      }
      cells.add(cell);
    }
    columns.add(ExportColumn(key, humanize(key), align: (any && allNumbers) ? ExportAlign.right : ExportAlign.left));
    for (var i = 0; i < cells.length; i++) {
      rows[i].add(cells[i]);
    }
  }

  // A totals row when there are amounts and every amount in a column is in one currency.
  List<ExportCell>? totals;
  if (rows.length > 1 && money.isNotEmpty) {
    final cells = <ExportCell>[for (final _ in shown) const ExportCell.empty()];
    var added = false;
    for (var c = 0; c < shown.length; c++) {
      final key = shown[c];
      if (!money.contains(key)) continue;
      String? currency;
      var mixed = false;
      var sum = 0.0;
      for (var i = 0; i < flat.length; i++) {
        final v = flat[i][key];
        if (v is! num) continue;
        final cur = currencies[i];
        if (cur == null) continue;
        currency ??= cur;
        if (currency != cur) mixed = true;
        sum += v.toDouble();
      }
      if (currency == null || mixed) continue;
      cells[c] = ExportCell(formatMoney(sum, currency), number: sum, format: ExportNumberFormat.decimal);
      added = true;
    }
    if (added) {
      final labelAt = cells.indexWhere((c) => !c.isNumber);
      if (labelAt >= 0) cells[labelAt] = const ExportCell('Total');
      totals = cells;
    }
  }

  return ExportTable(
    title: title,
    subtitle: subtitle ?? '${rows.length} ${rows.length == 1 ? 'record' : 'records'}',
    columns: columns,
    rows: rows,
    totals: totals,
    fileStem: fileStem ?? title,
  );
}

/// The table for one record that holds numbers and, often, a list of records, such as a report or a statement. The plain
/// fields become the summary lines. The longest list of records becomes the table. With no list, the fields are listed as
/// field and value.
ExportTable tableFromObject(Json data, {required String title, Set<String> hidden = const <String>{}, String? fileStem}) {
  String? listKey;
  var listLength = 0;
  data.forEach((key, value) {
    if (value is List && value.isNotEmpty && value.first is Map && value.length > listLength && !hidden.contains(key)) {
      listKey = key;
      listLength = value.length;
    }
  });

  final rest = <String, dynamic>{...data}..remove(listKey);
  final flat = _flatten(rest, hidden, '', 0, showIds: false);
  final c = data['currency'] ?? data['currencyCode'];
  final currency = c is String && c.trim().isNotEmpty ? c.trim().toUpperCase() : null;
  var usedCurrency = false;
  final lines = <ExportSummaryLine>[];
  flat.forEach((path, value) {
    if (_currencyKeys.contains(path)) return;
    final leaf = _leaf(path);
    final text = (value is num && currency != null && _moneyKey.hasMatch(leaf)) ? formatMoney(value, currency) : displayValue(value);
    if (value is num && currency != null && _moneyKey.hasMatch(leaf)) usedCurrency = true;
    lines.add(ExportSummaryLine(humanize(path), text));
  });
  if (currency != null && !usedCurrency) lines.add(ExportSummaryLine('Currency', currency));

  final key = listKey;
  if (key != null) {
    final records = <Json>[for (final e in data[key] as List) if (e is Map) asMap(e)];
    final table = tableFromRecords(records, title: title, subtitle: humanize(key), hidden: hidden, fileStem: fileStem);
    return ExportTable(
      title: table.title,
      subtitle: table.subtitle,
      columns: table.columns,
      rows: table.rows,
      summary: lines,
      totals: table.totals,
      fileStem: table.fileStem,
    );
  }
  return ExportTable(
    title: title,
    columns: const <ExportColumn>[ExportColumn('field', 'Field'), ExportColumn('value', 'Value')],
    rows: <List<ExportCell>>[
      for (final l in lines) <ExportCell>[ExportCell(l.label), ExportCell(l.value)],
    ],
    fileStem: fileStem ?? title,
  );
}
