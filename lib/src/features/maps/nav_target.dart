import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../../data/models/listing_models.dart';
import 'maps_screen.dart';

/// A place someone wants to get to.
class NavTarget {
  const NavTarget({required this.title, required this.point, this.subtitle, this.imageUrl, this.listing});

  final String title;
  final String? subtitle;
  final LatLng point;
  final String? imageUrl;

  /// Set when the place is a Premisave listing, so the map can offer its details.
  final ListingModel? listing;

  static NavTarget? ofListing(ListingModel l) {
    if (!l.hasPin) return null;
    return NavTarget(
      title: l.title,
      subtitle: <String?>[l.address, l.place].whereType<String>().where((e) => e.isNotEmpty).join(', '),
      point: LatLng(l.latitude!, l.longitude!),
      imageUrl: l.cover,
      listing: l,
    );
  }

  /// A target for anything that carries latitude and longitude, such as a property or unit row. Null when it has no pin.
  static NavTarget? ofRow(Map<String, dynamic> row, {String? fallbackTitle}) {
    double? num_(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
    final lat = num_(row['latitude'] ?? row['lat']);
    final lng = num_(row['longitude'] ?? row['lng'] ?? row['lon']);
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180 || (lat == 0 && lng == 0)) return null;
    String? text(Object? v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    final title = text(row['name']) ?? text(row['title']) ?? text(row['propertyName']) ?? fallbackTitle ?? 'Pinned location';
    final subtitle = <String?>[text(row['address']), text(row['city']), text(row['country'])].whereType<String>().join(', ');
    return NavTarget(title: title, subtitle: subtitle.isEmpty ? null : subtitle, point: LatLng(lat, lng));
  }
}

/// Opens the Maps screen on [target], with directions ready unless [directions] is false.
///
/// Takes the navigator rather than a context so a sheet can close itself first and then open the map, without using a
/// context that has been removed.
Future<void> pushMaps(NavigatorState navigator, NavTarget target, {bool directions = true}) {
  return navigator.push<void>(
    MaterialPageRoute<void>(builder: (_) => MapsScreen(destination: target, standalone: true, directions: directions)),
  );
}

/// Opens the Maps screen with directions to [target] ready, over whatever the person is looking at.
Future<void> openDirections(BuildContext context, NavTarget target) => pushMaps(Navigator.of(context, rootNavigator: true), target);

/// Opens the Maps screen on a place, without asking for directions yet.
Future<void> openOnMap(BuildContext context, NavTarget target) => pushMaps(Navigator.of(context, rootNavigator: true), target, directions: false);
