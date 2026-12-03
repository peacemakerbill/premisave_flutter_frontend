import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/envelope.dart';
import '../../data/repositories/messenger_repository.dart' show LocalFile;
import '../maps/nav_target.dart';
import 'export_records.dart';
import 'export_sheet.dart';
import 'media_viewer.dart';
import 'resource_form.dart';
import 'person_widgets.dart';
import 'picture_card.dart';
import 'portrait_card.dart';
import 'service_widgets.dart';
import 'sort_bar.dart';

// A small toolkit for screens that list, show, create, change and delete records. A screen describes what to load, how a
// row reads, which forms exist and which calls they make. The list, the detail sheet, the forms, the confirmations and
// the error messages are the same everywhere, so a new resource is a few lines of description instead of a new screen.

typedef Json = Map<String, dynamic>;

/// The list inside an answer: a bare list, a Spring page ({content: []}), or the first list under [key].
List<Json> listOf(Object? body, {String? key}) => rows(body, key: key);

/// The first of [keys] that holds text in [m]. A key may be dotted.
String pick(Json m, List<String> keys, [String fallback = '']) {
  for (final k in keys) {
    final v = digValue(m, k);
    if (v != null && '$v'.trim().isNotEmpty && v is! Map && v is! List) return '$v';
  }
  return fallback;
}

/// "monthlyRent" becomes "Monthly rent".
String humanize(String key) {
  final spaced = key.replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ').replaceAll('.', ' ');
  final t = spaced.trim().toLowerCase();
  return t.isEmpty ? key : '${t[0].toUpperCase()}${t.substring(1)}';
}

final RegExp _isoDateTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}');
final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// A value as a person reads it: dates in the local format, Yes and No, tidy numbers, words for codes.
String displayValue(Object? v) {
  if (v == null) return 'None';
  if (v is bool) return v ? 'Yes' : 'No';
  if (v is int) return '$v';
  if (v is num) {
    final d = v.toDouble();
    return d == d.truncateToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);
  }
  if (v is List) return v.isEmpty ? 'None' : v.map(displayValue).join(', ');
  final s = '$v';
  if (_isoDateTime.hasMatch(s)) {
    final d = DateTime.tryParse(s);
    if (d != null) return formatDateTime(d);
  }
  if (_isoDate.hasMatch(s)) {
    final d = DateTime.tryParse(s);
    if (d != null) return formatDate(d);
  }
  if (s.length < 40 && RegExp(r'^[A-Z][A-Z0-9_]+$').hasMatch(s)) return brandWords(sentence(s));
  return s;
}

/// "Mpesa c2b" as "M-Pesa C2B", "B2c" as "B2C": the names of payment channels written the way they are known.
String brandWords(String s) {
  var t = s.replaceAll(RegExp(r'\bmpesa\b', caseSensitive: false), 'M-Pesa');
  t = t.replaceAllMapped(RegExp(r'\b([bBcC])2([bBcC])\b'), (m) => '${m[1]!.toUpperCase()}2${m[2]!.toUpperCase()}');
  return t.replaceAll(RegExp(r'\bpaypal\b', caseSensitive: false), 'PayPal').replaceAll(RegExp(r'\bnowpayments\b', caseSensitive: false), 'NOWPayments');
}

/// Fields that hold a code issued by a payment provider or by us to tell a payment apart: M-Pesa receipt numbers, checkout
/// request ids, order references. They are written in capitals, so a code read out over the phone is read the same way.
final RegExp _codeKey = RegExp(r'(reference|receipt|checkout|conversation|originator|merchantRequest|payAddress|trackingId|transactionId|orderId|paymentId)', caseSensitive: false);

/// Fields that hold a currency code, shown as KES and USD.
bool _isCurrencyKey(String key) => key == 'currency' || key == 'currencyCode' || key.endsWith('Currency');

/// A value in the way a detail row shows it: codes and currencies in capitals, everything else as [displayValue].
String detailValue(String key, Object? value) {
  // Links and addresses are left as they are, whatever the field is called.
  if (value is String && value.isNotEmpty && !value.contains(RegExp(r'[\s/:@]'))) {
    if (_isCurrencyKey(key) && value.length <= 5) return value.toUpperCase();
    if (_codeKey.hasMatch(key)) return value.toUpperCase();
  }
  return displayValue(value);
}

const Set<String> _alwaysHidden = <String>{'_id', '__v', '_class', 'password', 'passwordHash', 'secret', 'version'};

/// Fields that describe the record rather than its content. They go last, small.
const Set<String> _recordKeys = <String>{'createdAt', 'updatedAt', 'deletedAt', 'createdDate', 'lastModifiedDate'};

/// Flags that only matter when they are set.
const Set<String> _quietFlags = <String>{'deleted', 'archived', 'isDeleted', 'isArchived'};

final RegExp _machineId = RegExp(r'^[0-9a-fA-F]{20,}$|^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F-]{20,}$');
final RegExp _moneyKey = RegExp(r'(amount|total|price|rate|fee|balance|rent|cost|deposit|charge|commission|revenue|payout)', caseSensitive: false);

/// Names that look like money but are a percentage, a count or a rate between currencies.
final RegExp _notMoney = RegExp(r'^(rateApplied|exchangeRate)$|(commission|exchange|interest|tax|discount|conversion)Rate$|(percent|percentage|count|number)$', caseSensitive: false);

bool _isIdKey(String key) => key == 'id' || key.endsWith('Id') || key.endsWith('Ids') || key.endsWith('ID');

/// Every field of a record as label and value rows. Nested records are indented under their name.
///
/// Machine ids (a 24 character hex string or a UUID) are not shown, because nobody can read them. Short references such as
/// an order number stay. An amount that comes with a `currency` is written as "KES 2,093" and the currency row is dropped.
/// Dates and times are written for people, flags that are off stay quiet, and when the record says when it was made and
/// changed, that goes at the bottom in small type.
class MapDetail extends StatelessWidget {
  const MapDetail(this.data, {super.key, this.hidden = const <String>{}, this.depth = 0, this.showIds = false});

  final Json data;
  final Set<String> hidden;
  final int depth;

  /// Show machine ids too, for screens used by support staff.
  final bool showIds;

  String? get _currency {
    final c = data['currency'] ?? data['currencyCode'];
    return c is String && c.trim().isNotEmpty ? c.trim().toUpperCase() : null;
  }

  /// The currency an amount is in. A field that belongs to another currency names it: `priceAmount` is in `priceCurrency`,
  /// `nativeAmount` in `nativeCurrency`, and a field ending in Usd or Kes says so. Any other amount is in the record's own.
  String? _currencyOf(String key) {
    final lower = key.toLowerCase();
    if (lower.endsWith('usd')) return 'USD';
    if (lower.endsWith('kes')) return 'KES';
    final prefix = key.replaceFirst(RegExp(r'(Amount|Total|Fee|Price|Value)$'), '');
    if (prefix.isNotEmpty && prefix != key) {
      final own = data['${prefix}Currency'];
      if (own is String && own.trim().isNotEmpty) return own.trim().toUpperCase();
    }
    return _currency;
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final record = <Widget>[];
    final currency = _currency;
    var usedCurrency = false;
    data.forEach((key, value) {
      if (_alwaysHidden.contains(key) || hidden.contains(key)) return;
      if (value == null) return;
      if (value is String && value.isEmpty) return;
      if (value is List && value.isEmpty) return;
      if (!showIds && _isIdKey(key) && value is String && _machineId.hasMatch(value)) return;
      if (_quietFlags.contains(key) && value == false) return;
      if (value is Map) {
        final inner = asMap(value);
        if (inner.isEmpty) return;
        rows.add(_Heading(humanize(key), depth));
        rows.add(MapDetail(inner, hidden: hidden, depth: depth + 1, showIds: showIds));
        return;
      }
      // A photo is shown as a photo that opens full size, and a PDF as a file that opens in the viewer.
      if (value is String && looksLikeImageUrl(value)) {
        rows.add(_PhotoRow(humanize(key), <String>[value], depth));
        return;
      }
      if (value is List && value.isNotEmpty && value.every((e) => e is String && looksLikeImageUrl(e))) {
        rows.add(_PhotoRow(humanize(key), value.cast<String>(), depth));
        return;
      }
      if (value is String && looksLikePdfUrl(value)) {
        rows.add(_FileRow(humanize(key), value, depth));
        return;
      }
      if (value is List && value.first is Map) {
        rows.add(_Heading(humanize(key), depth));
        var n = 1;
        for (final item in value.take(30)) {
          rows.add(Padding(
            padding: EdgeInsets.only(left: 10.0 * (depth + 1), top: 4),
            child: Text('#$n', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: context.mutedColor)),
          ));
          rows.add(MapDetail(asMap(item), hidden: hidden, depth: depth + 1, showIds: showIds));
          n++;
        }
        return;
      }
      if (key == 'currency' || key == 'currencyCode') {
        // Shown on its own only when no amount in this record uses it. Decided after the loop.
        return;
      }
      if (_recordKeys.contains(key)) {
        record.add(_DetailRow(humanize(key), displayValue(value), depth, quiet: true));
        return;
      }
      if (value is num && _moneyKey.hasMatch(key) && !_notMoney.hasMatch(key)) {
        final inCurrency = _currencyOf(key);
        if (inCurrency != null) {
          if (inCurrency == currency) usedCurrency = true;
          rows.add(_DetailRow(humanize(key), formatMoney(value, inCurrency), depth));
          return;
        }
      }
      if (_isCurrencyKey(key) && value is String && value.length <= 5) {
        // "priceCurrency" next to a "priceAmount" is already in the amount, so it is not shown twice.
        final prefix = key.substring(0, key.length - 'Currency'.length);
        if (prefix.isNotEmpty && data['${prefix}Amount'] is num) return;
        rows.add(_DetailRow(humanize(key), value.toUpperCase(), depth));
        return;
      }
      rows.add(_DetailRow(humanize(key), detailValue(key, value), depth));
    });
    if (currency != null && !usedCurrency) rows.add(_DetailRow('Currency', currency, depth));
    rows.addAll(record);
    if (rows.isEmpty) return Text('Nothing to show.', style: TextStyle(color: context.mutedColor));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, this.depth);

  final String text;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 10.0 * depth, top: 14, bottom: 4),
      child: Text(text.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: context.pal.accent)),
    );
  }
}

/// One or more photos in a detail list. Tapping one opens it full size, where it zooms.
class _PhotoRow extends StatelessWidget {
  const _PhotoRow(this.label, this.urls, this.depth);

  final String label;
  final List<String> urls;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(10.0 * depth, 8, 0, 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.borderColor.op(0.55)))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 2, child: Text(label.replaceAll(RegExp(r' [Uu]rls?$'), ''), style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: <Widget>[for (final u in urls.take(12)) TapPhoto(u, width: urls.length == 1 ? 170 : 78, height: urls.length == 1 ? 110 : 78, title: label)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A file in a detail list that opens in the viewer.
class _FileRow extends StatelessWidget {
  const _FileRow(this.label, this.url, this.depth);

  final String label;
  final String url;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(10.0 * depth, 6, 0, 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.borderColor.op(0.55)))),
      child: Row(
        children: <Widget>[
          Expanded(flex: 2, child: Text(label.replaceAll(RegExp(r' [Uu]rls?$'), ''), style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => openFileUrl(context, url),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Open'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, this.depth, {this.quiet = false});

  final String label;
  final String value;
  final int depth;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final size = quiet ? 12.0 : 13.5;
    return Container(
      padding: EdgeInsets.fromLTRB(10.0 * depth, quiet ? 5 : 8, 0, quiet ? 5 : 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.borderColor.op(0.55)))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 2, child: Text(label, style: TextStyle(fontSize: quiet ? 11.5 : 12.5, color: context.mutedColor))),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: size, fontWeight: quiet ? FontWeight.w500 : FontWeight.w700, color: quiet ? context.mutedColor : null),
            ),
          ),
        ],
      ),
    );
  }
}

/// How one record reads as a row in a list.
class RowView {
  const RowView({required this.title, this.subtitle, this.status, this.trailing, this.image, this.icon = Icons.article_outlined, this.leading, this.header, this.card, this.changeCover, this.portrait = false});

  final String Function(Json m) title;
  final String? Function(Json m)? subtitle;
  final String? Function(Json m)? status;
  final String? Function(Json m)? trailing;

  /// A photo for the row. It replaces the icon in the list and tops the detail sheet.
  final String? Function(Json m)? image;
  final IconData icon;

  /// Replaces the icon or photo in front of the row, for example with a person's picture.
  final Widget Function(BuildContext context, Json m)? leading;

  /// Shown above the details in the pop-up that opens from the row, for example the cards of the people involved.
  final Widget Function(BuildContext context, Json m)? header;

  /// Draws the whole card of a row, for lists that need more than a title, a line and an amount. It gets what to call when the
  /// card is tapped, which opens the record. [title] is still used for the heading of the pop-up.
  final Widget Function(BuildContext context, Json m, VoidCallback onTap)? card;

  /// Gives the picture card of a row a camera button. It gets the record and the picture the person chose, and should
  /// make that picture the cover. Only used with [image].
  final Future<void> Function(Json m, LocalFile picture)? changeCover;

  /// Shows records about a person as portrait cards with the person's photo, for leases, tenants and the like. A record
  /// that names nobody falls back to the plain row.
  final bool portrait;
}

/// Something a person can do to a record, or from the top of a list when [item] is empty.
///
/// With [fields] it opens a form (filled from the record when [initialFromItem] is set) and passes the values to [run].
/// With [confirm] it asks first. With [page] it opens another screen instead of calling the server.
class ItemAction {
  const ItemAction(
    this.label,
    this.icon, {
    this.run,
    this.fields = const <FieldSpec>[],
    this.confirm,
    this.danger = false,
    this.visible,
    this.page,
    this.initialFromItem = false,
    this.title,
    this.subtitle,
    this.done,
    this.submitLabel,
  });

  final String label;
  final IconData icon;
  final Future<void> Function(Json item, Json values)? run;
  final List<FieldSpec> fields;
  final String? confirm;
  final bool danger;
  final bool Function(Json item)? visible;
  final Widget Function(Json item)? page;
  final bool initialFromItem;
  final String? title;
  final String? subtitle;

  /// The toast shown when the call worked.
  final String? done;
  final String? submitLabel;
}

/// An action that ends something: cancel, withdraw, decline, revoke or terminate. These ask twice before they go ahead.
bool isCancellingAction(String label) => RegExp(r'^(cancel|withdraw|decline|revoke|terminate)\b', caseSensitive: false).hasMatch(label.trim());

/// Runs an action. Returns true when something on the server changed, so the caller can reload.
Future<bool> runItemAction(BuildContext context, ItemAction a, Json item) async {
  final cancelling = isCancellingAction(a.label);
  final page = a.page;
  if (page != null) {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => SubPage(title: a.title ?? a.label, body: page(item))),
    );
    return result == true;
  }
  final run = a.run;
  if (run == null) return false;
  if (a.fields.isNotEmpty) {
    // The form is the second step: the first is a plain "are you sure" before it opens.
    if (cancelling) {
      final go = await confirmDialog(context, title: a.label, message: a.confirm ?? 'Do you want to ${a.label.toLowerCase()}?', confirmLabel: 'Continue', danger: true);
      if (!go || !context.mounted) return false;
    }
    final ok = await showResourceForm(
      context,
      title: a.title ?? a.label,
      subtitle: a.subtitle ?? a.confirm,
      fields: a.fields,
      initial: a.initialFromItem ? item : const <String, dynamic>{},
      submitLabel: a.submitLabel ?? a.label,
      danger: a.danger,
      onSubmit: (values) => run(item, values),
    );
    if (ok && context.mounted) showToast(context, a.done ?? 'Done');
    return ok;
  }
  if (a.confirm != null || cancelling) {
    final message = a.confirm ?? 'Do you want to ${a.label.toLowerCase()}?';
    final yes = cancelling
        ? await confirmTwice(
            context,
            title: a.label,
            message: message,
            confirmLabel: 'Continue',
            finalTitle: 'Are you sure?',
            finalMessage: 'This takes effect straight away and cannot be taken back.',
            finalLabel: 'Yes, ${a.label.toLowerCase()}',
          )
        : await confirmDialog(context, title: a.label, message: message, confirmLabel: a.label, danger: a.danger);
    if (!yes || !context.mounted) return false;
  }
  try {
    await run(item, const <String, dynamic>{});
    if (context.mounted) showToast(context, a.done ?? 'Done');
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// A row of buttons for a list of actions.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.actions, required this.item, required this.onChanged});

  final List<ItemAction> actions;
  final Json item;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final shown = actions.where((a) => a.visible == null || a.visible!(item)).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final a in shown)
          PButton(
            label: a.label,
            icon: a.icon,
            small: true,
            kind: a.danger ? PButtonKind.danger : (a.page != null ? PButtonKind.outline : PButtonKind.primary),
            onPressed: () async {
              final changed = await runItemAction(context, a, item);
              if (changed) onChanged();
            },
          ),
      ],
    );
  }
}

/// A list of records from one call, with a button row for the list, a detail sheet for each record and the actions that
/// belong to it. Pull down to reload. Change [refreshKey] to reload from a parent.
class ResourceSection extends StatefulWidget {
  const ResourceSection({
    super.key,
    required this.load,
    required this.row,
    this.headerActions = const <ItemAction>[],
    this.itemActions = const <ItemAction>[],
    this.detail,
    this.hidden = const <String>{},
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage,
    this.emptyIcon = Icons.inbox_outlined,
    this.refreshKey,
    this.intro,
    this.maxWidth = 820,
    this.onOpen,
    this.sortable = true,
    this.defaultSort,
    this.extraSorts = const <SortOption>[],
    this.exportable = true,
    this.exportTitle,
  });

  final Future<List<Json>> Function() load;
  final RowView row;

  /// Shows a search box and a sort menu above the list. The sorts come from the records: every date and number field, the
  /// title and the status, each in both directions.
  final bool sortable;

  /// The order the list opens in, for example `SortChoice('minutesPending', descending: true)`. Without it the list keeps
  /// the order the server gave.
  final SortChoice? defaultSort;

  /// Sorts to offer first, for a field the records name in a way the list cannot guess.
  final List<SortOption> extraSorts;

  /// Offers an Export button that saves the list as a PDF, Excel, Word or CSV file.
  final bool exportable;

  /// The title of the exported document. Without it the title comes from the empty message, "No wallets found" giving
  /// "Wallets".
  final String? exportTitle;
  final List<ItemAction> headerActions;
  final List<ItemAction> itemActions;

  /// Loads the whole record when a row is opened, for lists that only carry a summary.
  final Future<Json> Function(Json item)? detail;
  final Set<String> hidden;
  final String emptyTitle;
  final String? emptyMessage;
  final IconData emptyIcon;
  final Object? refreshKey;

  /// A line of help above the list.
  final String? intro;
  final double maxWidth;

  /// Replaces the detail sheet, for rows that open a screen of their own.
  final void Function(BuildContext context, Json item)? onOpen;

  @override
  State<ResourceSection> createState() => _ResourceSectionState();
}

class _ResourceSectionState extends State<ResourceSection> {
  late Future<List<Json>> _future;
  SortChoice? _choice;
  String _query = '';
  final TextEditingController _search = TextEditingController();

  /// What each record can be found by, with the name, email, username and phone of the people it names. Records only carry
  /// a user id, so the people are looked up once and kept, which lets a search for a name or an email find their records.
  final Expando<String> _found = Expando<String>('search text');
  final Expando<String> _folks = Expando<String>('people text');
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _choice = widget.defaultSort;
    _future = _loaded();
  }

  Future<List<Json>> _loaded() {
    final round = ++_round;
    return widget.load().then((list) {
      _lookUpPeople(list, round);
      return list;
    });
  }

  Future<void> _lookUpPeople(List<Json> list, int round) async {
    final wanted = <String, List<Json>>{};
    for (final item in list) {
      for (final (_, person) in peopleOf(item)) {
        final key = person.key;
        if (key != null) wanted.putIfAbsent(key, () => <Json>[]).add(item);
      }
    }
    if (wanted.isEmpty || !mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final keys = wanted.keys.toList();
    for (var i = 0; i < keys.length; i += 8) {
      final batch = keys.skip(i).take(8).toList();
      await Future.wait(batch.map((key) async {
        try {
          final user = await container.read(personProvider(key).future);
          if (user == null) return;
          final text = <String>[user.fullName, user.username, user.email, user.phoneNumber, user.country, user.role.label, user.id].where((s) => s.trim().isNotEmpty).join(' ');
          for (final item in wanted[key]!) {
            _folks[item] = '${_folks[item] ?? ''} $text';
            _found[item] = null;
          }
        } catch (_) {
          // A person who cannot be looked up is still found by what the record says.
        }
      }));
      if (!mounted || round != _round) return;
      // Redraw while someone is searching, so results appear as the names arrive.
      if (_query.trim().isNotEmpty) setState(() {});
    }
  }

  bool _matches(Json item) {
    var text = _found[item];
    if (text == null) {
      text = searchTextOf(item, extra: _folks[item] ?? '');
      _found[item] = text;
    }
    return textMatches(text, _query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ResourceSection old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) _reload();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = _loaded();
    });
  }

  String get _exportTitle {
    final given = widget.exportTitle;
    if (given != null && given.trim().isNotEmpty) return given.trim();
    var t = widget.emptyTitle.trim();
    if (t.startsWith('No ')) {
      t = t.substring(3).replaceAll(RegExp(r'\s+(found|yet)$'), '');
      return t.isEmpty ? 'List' : '${t[0].toUpperCase()}${t.substring(1)}';
    }
    return 'List';
  }

  Widget? _exportButton(List<Json> shownItems, {bool compact = true}) {
    if (!widget.exportable) return null;
    return ExportButton(
      compact: compact,
      label: compact ? 'Export this list' : 'Export',
      tableBuilder: () => tableFromRecords(shownItems, title: _exportTitle, hidden: widget.hidden),
    );
  }

  /// Records that have a picture are shown as picture cards in a grid, the rest as rows.
  bool get _asPictures => widget.row.image != null && widget.row.card == null;

  bool get _asPortraits => widget.row.portrait && widget.row.card == null && widget.row.image == null;

  Widget _portraitCard(Json item) {
    final row = widget.row;
    final people = peopleOf(item);
    final person = people.isEmpty ? const PersonRef() : people.first.$2;
    return PortraitCard(
      key: ValueKey<int>(identityHashCode(item)),
      person: person,
      title: row.title(item),
      subtitle: row.subtitle?.call(item),
      status: row.status?.call(item),
      amount: row.trailing?.call(item),
      onTap: () => _open(item),
    );
  }

  Widget _pictureCard(Json item) {
    final row = widget.row;
    final change = row.changeCover;
    return PictureCard(
      key: ValueKey<int>(identityHashCode(item)),
      title: row.title(item),
      subtitle: row.subtitle?.call(item),
      imageUrl: row.image?.call(item),
      status: row.status?.call(item),
      price: row.trailing?.call(item),
      icon: row.icon,
      onTap: () => _open(item),
      onChangeCover: change == null
          ? null
          : () async {
              final picture = await pickCoverFile(context);
              if (picture == null || !mounted) return;
              try {
                await change(item, picture);
                if (!mounted) return;
                showToast(context, 'Cover changed');
                _reload();
              } catch (e) {
                if (mounted) showApiError(context, e);
              }
            },
    );
  }

  Future<void> _open(Json item) async {
    final onOpen = widget.onOpen;
    if (onOpen != null) {
      onOpen(context, item);
      return;
    }
    var shown = item;
    final loadDetail = widget.detail;
    if (loadDetail != null) {
      try {
        shown = await loadDetail(item);
      } catch (e) {
        if (mounted) showApiError(context, e);
        return;
      }
    }
    if (!mounted) return;
    await showFormSheet<void>(
      context,
      title: widget.row.title(shown),
      subtitle: widget.row.subtitle?.call(shown),
      child: _ItemSheet(item: shown, actions: widget.itemActions, hidden: widget.hidden, image: widget.row.image?.call(shown), header: widget.row.header, onChanged: _reload),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: (_asPictures || _asPortraits) && widget.maxWidth < 1040 ? 1040 : widget.maxWidth,
      onRefresh: () async {
        _reload();
        try {
          await _future;
        } catch (_) {}
      },
      children: <Widget>[
        if (widget.intro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(widget.intro!, style: TextStyle(fontSize: 13.5, height: 1.4, color: context.mutedColor)),
          ),
        if (widget.headerActions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: ActionBar(actions: widget.headerActions, item: const <String, dynamic>{}, onChanged: _reload),
          ),
        FutureBuilder<List<Json>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return SkeletonList(count: _asPictures || _asPortraits ? 2 : 3, height: _asPictures || _asPortraits ? 220 : 76, shrink: true, padding: const EdgeInsets.symmetric(horizontal: 16));
            }
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _reload);
            final all = snap.data ?? <Json>[];
            if (all.isEmpty) {
              return SizedBox(
                height: 300,
                child: EmptyState(icon: widget.emptyIcon, title: widget.emptyTitle, message: widget.emptyMessage ?? ''),
              );
            }
            final showBar = widget.sortable && all.length >= 2;
            final options = showBar ? detectSortOptions(all, widget.row, first: widget.extraSorts) : <SortOption>[];
            SortOption? active;
            for (final o in options) {
              if (_choice != null && o.id == _choice!.id) active = o;
            }
            // Until a person picks another order, the newest records come first: the first date the records carry, descending.
            var automatic = false;
            var descending = _choice?.descending ?? false;
            if (active == null) {
              for (final o in options) {
                if (o.kind == SortKind.date) {
                  active = o;
                  descending = true;
                  automatic = true;
                  break;
                }
              }
            }
            final matching = _query.trim().isEmpty ? all : all.where(_matches).toList();
            final items = sortItems(matching, active, descending);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: <Widget>[
                  if (showBar)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SortBar(
                        options: options,
                        choice: active == null ? null : (automatic ? SortChoice(active.id, descending: true) : _choice),
                        isDefault: automatic,
                        controller: _search,
                        shown: items.length,
                        total: all.length,
                        onChoice: (c) => setState(() => _choice = c),
                        onQuery: (q) => setState(() => _query = q),
                        trailing: _exportButton(items),
                      ),
                    )
                  else if (widget.exportable)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(alignment: Alignment.centerRight, child: _exportButton(items, compact: false)),
                    ),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text('Nothing matches "${_query.trim()}".', style: TextStyle(color: context.mutedColor)),
                    ),
                  if (_asPictures)
                    PictureGrid(cards: <Widget>[for (final item in items) _pictureCard(item)])
                  else if (_asPortraits)
                    PictureGrid.portraits(cards: <Widget>[for (final item in items) _portraitCard(item)])
                  else
                    for (final item in items) _RowCard(row: widget.row, item: item, onTap: () => _open(item)),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.row, required this.item, required this.onTap});

  final RowView row;
  final Json item;
  final VoidCallback onTap;

  Widget _leading(BuildContext context, String? image) {
    final box = BorderRadius.circular(context.radius(12));
    final icon = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(color: context.pal.accent.op(0.12), borderRadius: box),
      child: Icon(row.icon, size: 21, color: context.pal.accent),
    );
    if (image == null || image.isEmpty) {
      // A record that names a person shows their picture, and opening it opens their profile.
      final people = peopleOf(item);
      return people.isEmpty ? icon : PersonAvatar(people.first.$2, size: 42, fallback: icon);
    }
    return ClipRRect(
      borderRadius: box,
      child: SizedBox(
        width: 54,
        height: 54,
        child: Image.network(image, fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final custom = row.card;
    if (custom != null) return custom(context, item, onTap);
    final subtitle = row.subtitle?.call(item);
    final status = row.status?.call(item);
    final trailing = row.trailing?.call(item);
    return PCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          row.leading != null ? row.leading!(context, item) : _leading(context, row.image?.call(item)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(row.title(item), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (subtitle != null && subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                  ),
              ],
            ),
          ),
          if (trailing != null && trailing.isNotEmpty) ...<Widget>[
            const SizedBox(width: 8),
            Text(trailing, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
          ],
          if (status != null && status.isNotEmpty) ...<Widget>[const SizedBox(width: 8), StatusChip(status)],
        ],
      ),
    );
  }
}

class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.item, required this.actions, required this.hidden, required this.onChanged, this.image, this.header});

  final String? image;
  final Widget Function(BuildContext context, Json m)? header;
  final Json item;
  final List<ItemAction> actions;
  final Set<String> hidden;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (image != null && image!.isNotEmpty) ...<Widget>[
          GestureDetector(
            onTap: () => openImageUrl(context, image!),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(context.radius(14)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        (header ?? walletRowHeader)(context, item),
        MapDetail(item, hidden: hidden),
        // A property, a unit or a tenancy that has a pinned spot can be driven to.
        if (NavTarget.ofRow(item) case final target?) ...<Widget>[
          const SizedBox(height: 14),
          PButton(
            label: 'Get directions',
            icon: Icons.directions_rounded,
            kind: PButtonKind.accent,
            expand: true,
            onPressed: () {
              final root = Navigator.of(context, rootNavigator: true);
              Navigator.of(context).pop();
              pushMaps(root, target);
            },
          ),
        ],
        const SizedBox(height: 16),
        ActionBar(
          actions: actions,
          item: item,
          onChanged: () {
            Navigator.of(context).pop();
            onChanged();
          },
        ),
      ],
    );
  }
}

/// One record from one call, shown in full, with actions. For screens such as a report, a profile or a settings page.
class ResourceView extends StatefulWidget {
  const ResourceView({
    super.key,
    required this.load,
    this.actions = const <ItemAction>[],
    this.hidden = const <String>{},
    this.title,
    this.intro,
    this.refreshKey,
    this.maxWidth = 820,
    this.summary,
    this.emptyMessage = 'Nothing to show yet.',
    this.exportTitle,
  });

  final Future<Json> Function() load;
  final List<ItemAction> actions;
  final Set<String> hidden;
  final String? title;
  final String? intro;
  final Object? refreshKey;
  final double maxWidth;

  /// Something to show above the fields, such as a balance.
  final Widget Function(Json data)? summary;
  final String emptyMessage;

  /// Offers an Export button that saves this view as a file with this title. Without it there is no button.
  final String? exportTitle;

  @override
  State<ResourceView> createState() => _ResourceViewState();
}

class _ResourceViewState extends State<ResourceView> {
  late Future<Json> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.load();
  }

  @override
  void didUpdateWidget(ResourceView old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) _reload();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: widget.maxWidth,
      onRefresh: () async {
        _reload();
        try {
          await _future;
        } catch (_) {}
      },
      children: <Widget>[
        if (widget.intro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(widget.intro!, style: TextStyle(fontSize: 13.5, height: 1.4, color: context.mutedColor)),
          ),
        FutureBuilder<Json>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SkeletonList(count: 2, height: 90, shrink: true, padding: EdgeInsets.symmetric(horizontal: 16));
            }
            if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _reload);
            final data = snap.data ?? <String, dynamic>{};
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (widget.summary != null) ...<Widget>[widget.summary!(data), const SizedBox(height: 12)],
                  if (widget.exportTitle != null && data.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: ExportButton(tableBuilder: () => tableFromObject(data, title: widget.exportTitle!, hidden: widget.hidden)),
                      ),
                    ),
                  if (data.isEmpty)
                    Text(widget.emptyMessage, style: TextStyle(color: context.mutedColor))
                  else
                    PCard(child: MapDetail(data, hidden: widget.hidden)),
                  if (widget.actions.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    ActionBar(actions: widget.actions, item: data, onChanged: _reload),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Runs [action], shows the error when it fails and tells whether it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) showToast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, ApiException.from(e));
    return false;
  }
}

/// A short bold line above a block of a screen.
class BlockTitle extends StatelessWidget {
  const BlockTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Text(text, style: context.display(size: 16, weight: FontWeight.w800)),
    );
  }
}
