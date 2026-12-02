import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import 'resource_view.dart';

/// What a sort compares: a date and time, a number, or words.
enum SortKind { date, number, text }

/// One way a list can be put in order, for example "Created" or "Amount".
class SortOption {
  const SortOption(this.id, this.label, this.kind, this.value, {this.descendingLabel, this.ascendingLabel});

  final String id;
  final String label;
  final SortKind kind;

  /// The value of one record to compare: milliseconds for a date, a number, or lower case text. Null sorts last.
  final Object? Function(Json m) value;

  /// Words for each direction when the usual ones do not fit, for example "Waiting longest first".
  final String? descendingLabel;
  final String? ascendingLabel;

  String directionLabel(bool descending) {
    final custom = descending ? descendingLabel : ascendingLabel;
    if (custom != null) return custom;
    switch (kind) {
      case SortKind.date:
        return descending ? 'Newest first' : 'Oldest first';
      case SortKind.number:
        return descending ? 'Highest first' : 'Lowest first';
      case SortKind.text:
        return descending ? 'Z to A' : 'A to Z';
    }
  }
}

/// The order a person chose: which sort and which way.
class SortChoice {
  const SortChoice(this.id, {this.descending = false});

  final String id;
  final bool descending;
}

final RegExp _isoLike = RegExp(r'^\d{4}-\d{2}-\d{2}');

/// Dates a person most likely wants first, in this order.
const List<String> _dateOrder = <String>[
  'createdAt',
  'requestedAt',
  'submittedAt',
  'timestamp',
  'date',
  'paymentDate',
  'dueDate',
  'updatedAt',
  'completedAt',
];

/// Numbers that say nothing a person would sort by.
const Set<String> _noisyNumbers = <String>{'version', '__v', 'page', 'size', 'total', 'totalPages', 'totalElements', 'number'};

/// Works out from the records themselves how a list can be sorted: every field that holds a date in all of the records,
/// every field that holds a number in all of them, then the title and the status. A list needs no setup for this.
List<SortOption> detectSortOptions(List<Json> items, RowView row, {List<SortOption> first = const <SortOption>[]}) {
  final taken = <String>{for (final o in first) o.id};
  final out = <SortOption>[...first];
  if (items.length < 2) return out;

  final sample = items.take(40).toList();
  final keys = <String>{};
  for (final m in sample) {
    keys.addAll(m.keys);
  }

  final dates = <String>[];
  final numbers = <String>[];
  for (final k in keys) {
    if (taken.contains(k) || _noisyNumbers.contains(k)) continue;
    var seen = 0;
    var dateHits = 0;
    var numberHits = 0;
    for (final m in sample) {
      final v = m[k];
      if (v == null) continue;
      seen++;
      if (v is num) {
        numberHits++;
      } else if (v is String && _isoLike.hasMatch(v) && DateTime.tryParse(v) != null) {
        dateHits++;
      }
    }
    if (seen == 0) continue;
    if (dateHits == seen) {
      dates.add(k);
    } else if (numberHits == seen) {
      numbers.add(k);
    }
  }

  int rank(String k) {
    final i = _dateOrder.indexOf(k);
    return i < 0 ? _dateOrder.length : i;
  }

  dates.sort((a, b) {
    final c = rank(a).compareTo(rank(b));
    return c != 0 ? c : a.compareTo(b);
  });
  numbers.sort();

  for (final k in dates.take(3)) {
    out.add(SortOption(k, humanize(k), SortKind.date, (m) {
      final v = m[k];
      return v is String ? DateTime.tryParse(v)?.millisecondsSinceEpoch : null;
    }));
  }
  for (final k in numbers.take(4)) {
    out.add(SortOption(k, humanize(k), SortKind.number, (m) {
      final v = m[k];
      return v is num ? v.toDouble() : null;
    }));
  }
  if (!taken.contains('title')) {
    out.add(SortOption('title', 'Name', SortKind.text, (m) {
      final t = row.title(m).trim().toLowerCase();
      return t.isEmpty ? null : t;
    }));
  }
  if (row.status != null && !taken.contains('status')) {
    out.add(SortOption('status', 'Status', SortKind.text, (m) {
      final t = (row.status!(m) ?? '').trim().toLowerCase();
      return t.isEmpty ? null : t;
    }));
  }
  return out;
}

int _compare(Object a, Object b) {
  if (a is num && b is num) return a.compareTo(b);
  return '$a'.compareTo('$b');
}

/// [items] in the chosen order. Records without a value for the sort always come last, whichever way it goes.
List<Json> sortItems(List<Json> items, SortOption? option, bool descending) {
  if (option == null) return items;
  final sorted = List<Json>.of(items);
  sorted.sort((a, b) {
    final x = option.value(a);
    final y = option.value(b);
    if (x == null && y == null) return 0;
    if (x == null) return 1;
    if (y == null) return -1;
    final c = _compare(x, y);
    return descending ? -c : c;
  });
  return sorted;
}

final RegExp _dateStart = RegExp(r'^\d{4}-\d{2}-\d{2}');
final RegExp _separators = RegExp(r'[\s\-_+.,:/]');

/// Everything a record can be found by, in lower case: every plain value in it, nested ones too, dates also the way they are
/// shown ("28 Nov 2026"), codes also as words ("MPESA_C2B" as "mpesa c2b"), and [extra], which a list adds for what the
/// record only points at, such as the name and email of the person behind a user id.
String searchTextOf(Json item, {String extra = ''}) {
  final out = StringBuffer();
  void walk(Object? v, int depth) {
    if (v == null || depth > 4) return;
    if (v is Map) {
      for (final e in v.values) {
        walk(e, depth + 1);
      }
      return;
    }
    if (v is List) {
      for (final e in v.take(40)) {
        walk(e, depth + 1);
      }
      return;
    }
    final s = '$v';
    if (s.isEmpty) return;
    out
      ..write(s)
      ..write(' ');
    if (v is String) {
      if (s.length >= 10 && _dateStart.hasMatch(s)) {
        final shown = displayValue(s);
        if (shown != s) {
          out
            ..write(shown)
            ..write(' ');
        }
      }
      if (s.contains('_')) {
        out
          ..write(s.replaceAll('_', ' '))
          ..write(' ');
      }
    }
  }

  walk(item, 0);
  if (extra.isNotEmpty) out.write(extra);
  return out.toString().toLowerCase();
}

/// Whether the record found by [text] (from [searchTextOf]) has every word of [query]. The words may be in any order and in
/// different fields, "kes 100 mpesa" finds an M-Pesa line of 100 shillings. A phone number matches whether or not it was typed
/// with spaces, a plus or dashes.
bool textMatches(String text, String query) {
  final words = query.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return true;
  String? compact;
  for (final w in words) {
    if (text.contains(w)) continue;
    final c = w.replaceAll(_separators, '');
    if (c.isEmpty) continue;
    compact ??= text.replaceAll(_separators, '');
    if (!compact.contains(c)) return false;
  }
  return true;
}

/// Whether [item] matches [query] anywhere in it. Used by the search box above a list.
bool itemMatches(Json item, String query, {String extra = ''}) {
  if (query.trim().isEmpty) return true;
  return textMatches(searchTextOf(item, extra: extra), query);
}

/// A search box and a sort menu above a list. The menu offers every sort in both directions, such as "Created: newest
/// first" and "Created: oldest first".
class SortBar extends StatelessWidget {
  const SortBar({
    super.key,
    required this.options,
    required this.choice,
    required this.onChoice,
    required this.controller,
    required this.onQuery,
    required this.shown,
    required this.total,
    this.isDefault = false,
    this.trailing,
  });

  final List<SortOption> options;
  final SortChoice? choice;
  final ValueChanged<SortChoice?> onChoice;
  final TextEditingController controller;
  final ValueChanged<String> onQuery;
  final int shown;
  final int total;

  /// True while the list is in its automatic order, newest first, because nobody has picked one yet.
  final bool isDefault;

  /// A button after the sort menu, such as Export.
  final Widget? trailing;

  SortOption? get _current {
    final c = choice;
    if (c == null) return null;
    for (final o in options) {
      if (o.id == c.id) return o;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    final muted = context.mutedColor;
    final radius = BorderRadius.circular(context.radius(12));
    final label = current == null ? 'Sort' : '${current.label}: ${current.directionLabel(choice!.descending)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onQuery,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search this list',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: controller.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            controller.clear();
                            onQuery('');
                          },
                        ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  border: OutlineInputBorder(borderRadius: radius),
                ),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'Sort the list',
              position: PopupMenuPosition.under,
              onSelected: (v) {
                if (v.isEmpty) {
                  onChoice(null);
                  return;
                }
                final i = v.lastIndexOf('|');
                onChoice(SortChoice(v.substring(0, i), descending: v.substring(i + 1) == 'desc'));
              },
              itemBuilder: (context) {
                final items = <PopupMenuEntry<String>>[
                  CheckedPopupMenuItem<String>(value: '', checked: choice == null || isDefault, child: Text(isDefault ? 'Default order (newest first)' : 'Default order')),
                ];
                for (final o in options) {
                  items.add(const PopupMenuDivider(height: 8));
                  items.add(PopupMenuItem<String>(
                    enabled: false,
                    height: 28,
                    child: Text(o.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ));
                  for (final desc in <bool>[true, false]) {
                    final on = choice != null && choice!.id == o.id && choice!.descending == desc;
                    items.add(CheckedPopupMenuItem<String>(
                      value: '${o.id}|${desc ? 'desc' : 'asc'}',
                      checked: on,
                      height: 36,
                      child: Text(o.directionLabel(desc)),
                    ));
                  }
                }
                return items;
              },
              child: Container(
                constraints: const BoxConstraints(maxWidth: 190),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: current == null ? muted.withValues(alpha: 0.4) : context.pal.accent),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.swap_vert_rounded, size: 20, color: current == null ? muted : context.pal.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
            if (trailing != null) ...<Widget>[const SizedBox(width: 4), trailing!],
          ],
        ),
        if (shown != total)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text('Showing $shown of $total', style: TextStyle(fontSize: 12, color: muted)),
          ),
      ],
    );
  }
}
