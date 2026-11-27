import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Whether the developer portal is on. A Premisave administrator switches it from the Services screen. While it is off the
/// app hides the developer sign in page and dashboard, and sends anyone who opens a developer link back to the start.
///
/// It starts as on, asks the developer service as soon as the app opens, and asks again every couple of minutes. When the
/// service does not answer, the last known value stays, so a bad connection never hides or shows the portal by accident.
final developerPortalProvider = NotifierProvider<DeveloperPortalSwitch, bool>(DeveloperPortalSwitch.new);

class DeveloperPortalSwitch extends Notifier<bool> {
  @override
  bool build() {
    final timer = Timer.periodic(const Duration(minutes: 2), (_) => refresh());
    ref.onDispose(timer.cancel);
    Future<void>.microtask(refresh);
    return true;
  }

  Future<void> refresh() async {
    try {
      final on = await ref.read(developerRepositoryProvider).portalEnabled();
      if (on != state) state = on;
    } catch (_) {
      // Keep what is known.
    }
  }
}
