import '../../data/models/json_utils.dart';
import '../../data/models/listing_models.dart';
import '../../data/repositories/listing_repository.dart';
import '../shared/resource_view.dart';

final RegExp _reference = RegExp(r'\b(listing|booking) ([0-9a-fA-F]{24})\b');

/// Wallet history lines made before the names were added read "for listing 6a9b43..." and "booking 6a9c3d...". People know
/// their listings by name, so each id in a line is swapped for the listing's name. A listing that can no longer be read
/// becomes "your listing" and a booking that cannot be matched loses its id.
class ActivityNames {
  ActivityNames._();

  static final Map<String, String?> _listingTitles = <String, String?>{};
  static final Map<String, String> _bookingListing = <String, String>{};
  static bool _bookingsRead = false;

  static Future<List<Json>> apply(ListingRepository repo, List<Json> rows) async {
    final listingIds = <String>{};
    final bookingIds = <String>{};
    for (final m in rows) {
      final text = m['description'];
      if (text is! String) continue;
      for (final x in _reference.allMatches(text)) {
        (x[1] == 'listing' ? listingIds : bookingIds).add(x[2]!);
      }
    }
    if (listingIds.isEmpty && bookingIds.isEmpty) return rows;

    if (bookingIds.any((id) => !_bookingListing.containsKey(id)) && !_bookingsRead) {
      await _readBookings(repo);
    }
    for (final id in bookingIds) {
      final listingId = _bookingListing[id];
      if (listingId != null) listingIds.add(listingId);
    }
    await Future.wait(<Future<void>>[
      for (final id in listingIds.where((id) => !_listingTitles.containsKey(id))) _readTitle(repo, id),
    ]);

    return <Json>[
      for (final m in rows)
        if (m['description'] is String)
          <String, dynamic>{...m, 'description': _rewrite(m['description'] as String)}
        else
          m,
    ];
  }

  static String _rewrite(String text) {
    return text.replaceAllMapped(_reference, (x) {
      final id = x[2]!;
      if (x[1] == 'listing') return _listingTitles[id] ?? 'your listing';
      final title = _listingTitles[_bookingListing[id] ?? ''];
      return title == null ? 'booking' : 'booking of $title';
    });
  }

  static Future<void> _readTitle(ListingRepository repo, String id) async {
    try {
      final title = asMap(await repo.listingRaw(id))['title'];
      _listingTitles[id] = title is String && title.trim().isNotEmpty ? title.trim() : null;
    } catch (_) {
      // A listing that was removed or cannot be read now is not worth asking for again in this session.
      _listingTitles[id] = null;
    }
  }

  static Future<void> _readBookings(ListingRepository repo) async {
    try {
      final mine = await repo.myBookings();
      final received = await repo.receivedBookings();
      for (final BookingModel b in <BookingModel>[...mine, ...received]) {
        if (b.id.isNotEmpty && b.listingId.isNotEmpty) _bookingListing[b.id] = b.listingId;
      }
      _bookingsRead = true;
    } catch (_) {
      // Left unread, so the next history load tries again.
    }
  }
}
