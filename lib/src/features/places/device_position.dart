import 'package:flutter/services.dart' show MissingPluginException;
import 'package:geolocator/geolocator.dart';

import '../../core/network/api_exception.dart';

const String _noLocationHere =
    'This computer cannot share its position. Use the phone app, or set your base address and pin on the map instead.';

/// The device's current position, or an [ApiException] with a message the user can act on.
///
/// Some desktop systems, Linux among them, have no location service behind the plugin. The plugin then answers that it
/// has no implementation, which is turned into a plain sentence here.
Future<Position> readDevicePosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException('Location is turned off on this device.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw ApiException('Location permission was not granted. You can allow it in the device settings.');
    }
    return await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 20));
  } on MissingPluginException {
    throw ApiException(_noLocationHere);
  } on UnimplementedError {
    throw ApiException(_noLocationHere);
  }
}
