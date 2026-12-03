import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:geolocator_apple/geolocator_apple.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_exception.dart';
import '../data/models/messenger_models.dart';
import '../data/repositories/messenger_repository.dart';
import 'messenger_controller.dart';
import 'providers.dart';

/// One live location this device is sending positions for.
class LiveShareInfo {
  const LiveShareInfo({required this.messageId, required this.chatId, this.expiresAt});

  final String messageId;
  final String chatId;

  /// When the share ends by itself, on this device's clock.
  final DateTime? expiresAt;
}

class LiveLocationState {
  const LiveLocationState({this.shares = const <String, LiveShareInfo>{}, this.problem});

  /// The live locations being sent from this device, by message id.
  final Map<String, LiveShareInfo> shares;

  /// Why positions are not going out right now, such as location being turned off. Null when all is well.
  final String? problem;

  bool get any => shares.isNotEmpty;

  /// The share going on in a chat, or null.
  LiveShareInfo? inChat(String chatId) {
    for (final s in shares.values) {
      if (s.chatId == chatId) return s;
    }
    return null;
  }
}

/// Sends this person's position for the live locations they started, until each one is stopped or runs out.
///
/// It listens to the phone's position and sends a point when the person has moved about ten metres and at least five
/// seconds have passed, and one every minute when they stand still, so the people watching can tell it is still going.
/// On Android a notification keeps the phone reporting while the app is in the background, and on iPhone the location
/// background mode does the same. On the web it works while the tab stays open.
///
/// The ids of the shares started here are remembered, so after the app is reopened only these carry on. A share started on
/// another device of the same person is left to that device.
class LiveLocationController extends Notifier<LiveLocationState> {
  static const String _storeKey = 'live_location_shares';
  static const Duration _minGap = Duration(seconds: 5);
  static const Duration _stillGap = Duration(seconds: 60);

  StreamSubscription<Position>? _positions;
  Timer? _tick;
  Position? _last;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;

  MessengerRepository get _repo => ref.read(messengerRepositoryProvider);

  @override
  LiveLocationState build() {
    ref.onDispose(_halt);
    return const LiveLocationState();
  }

  // ------------------------------------------------------------------ starting

  /// Starts sending positions for a live location message that was just sent.
  void start(MMessage m) {
    final loc = m.location;
    if (loc == null || !loc.running) return;
    _add(LiveShareInfo(messageId: m.id, chatId: m.chatId, expiresAt: loc.expiresAt));
    unawaited(_begin());
  }

  /// After the app opens: picks up the live locations this device was sending before it was closed.
  Future<void> resume() async {
    try {
      final mine = await _repo.myLiveLocations();
      if (mine.isEmpty) {
        await _remember(state.shares.keys.toSet());
        return;
      }
      final here = await _remembered();
      for (final s in mine) {
        if (!s.location.running || !here.contains(s.messageId)) continue;
        _add(LiveShareInfo(messageId: s.messageId, chatId: s.chatId, expiresAt: s.location.expiresAt));
      }
      if (state.any) await _begin();
    } catch (e) {
      if (kDebugMode) debugPrint('Live location: could not resume: $e');
    }
  }

  // ------------------------------------------------------------------ stopping

  /// Stops sharing now. The place stays in the chat as the last point. Throws when the server cannot be reached,
  /// and then sharing goes on.
  Future<void> stop(String chatId, String messageId) async {
    final done = await _repo.stopLiveLocation(messageId);
    forget(messageId);
    if (done != null) {
      ref.read(messengerProvider.notifier).applyLocation(done.chatId.isEmpty ? chatId : done.chatId, messageId, done.location);
    }
  }

  /// Stops sending positions for a message without telling the server, because the server already knows: it ended, or the
  /// message was deleted.
  void forget(String messageId) {
    if (!state.shares.containsKey(messageId)) return;
    final next = Map<String, LiveShareInfo>.of(state.shares)..remove(messageId);
    state = LiveLocationState(shares: next, problem: next.isEmpty ? null : state.problem);
    unawaited(_remember(next.keys.toSet()));
    if (next.isEmpty) _halt();
  }

  /// Signing out: no more positions, and the list of shares is emptied. The shares themselves end on their own time.
  void reset() {
    _halt();
    state = const LiveLocationState();
  }

  // --------------------------------------------------------------------- sending

  void _add(LiveShareInfo info) {
    state = LiveLocationState(shares: <String, LiveShareInfo>{...state.shares, info.messageId: info}, problem: state.problem);
    unawaited(_remember(state.shares.keys.toSet()));
  }

  Future<void> _begin() async {
    _tick ??= Timer.periodic(const Duration(seconds: 15), (_) => _heartbeat());
    if (_positions != null) {
      unawaited(_push(force: true));
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _problem('Location is turned off on this device, so your live location cannot move.');
        return;
      }
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        _problem('Location permission was not granted, so your live location cannot move.');
        return;
      }
      _positions = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        _onFix,
        onError: (Object e) {
          if (kDebugMode) debugPrint('Live location: position stream: $e');
          _problem('Your position could not be read.');
        },
      );
      if (state.problem != null) state = LiveLocationState(shares: state.shares);
      final first = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 20));
      _onFix(first);
    } catch (e) {
      if (kDebugMode) debugPrint('Live location: could not start: $e');
      if (_last == null) _problem('Your position could not be read.');
    }
  }

  LocationSettings _settings() {
    const accuracy = LocationAccuracy.high;
    const distance = 10;
    if (kIsWeb) return const LocationSettings(accuracy: accuracy, distanceFilter: distance);
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: accuracy,
          distanceFilter: distance,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Sharing your live location',
            notificationText: 'Premisave is sharing where you are in a chat until the time you chose runs out.',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
        return AppleSettings(
          accuracy: accuracy,
          activityType: ActivityType.other,
          distanceFilter: distance,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
        );
      case TargetPlatform.macOS:
        return AppleSettings(accuracy: accuracy, activityType: ActivityType.other, distanceFilter: distance);
      default:
        return const LocationSettings(accuracy: accuracy, distanceFilter: distance);
    }
  }

  void _onFix(Position p) {
    _last = p;
    if (state.problem != null) state = LiveLocationState(shares: state.shares);
    unawaited(_push());
  }

  /// Every 15 seconds: lets shares that ran out go, and sends the last point again when the person has stood still for a minute.
  void _heartbeat() {
    final now = DateTime.now();
    for (final s in state.shares.values.toList()) {
      final end = s.expiresAt;
      if (end != null && !end.isAfter(now)) forget(s.messageId);
    }
    if (!state.any) return;
    if (_last != null && now.difference(_lastSent) >= _stillGap) unawaited(_push(force: true));
  }

  Future<void> _push({bool force = false}) async {
    final p = _last;
    if (p == null || !state.any || _busy) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSent) < _minGap) return;
    _busy = true;
    _lastSent = now;
    try {
      for (final share in state.shares.values.toList()) {
        final end = share.expiresAt;
        if (end != null && !end.isAfter(now)) {
          forget(share.messageId);
          continue;
        }
        try {
          final moved = await _repo.updateLiveLocation(share.messageId, p.latitude, p.longitude, accuracy: p.accuracy);
          if (moved == null) continue;
          ref.read(messengerProvider.notifier).applyLocation(moved.chatId.isEmpty ? share.chatId : moved.chatId, share.messageId, moved.location);
          if (!moved.location.running) forget(share.messageId);
        } catch (e) {
          final err = ApiException.from(e);
          final over = err.statusCode == 410 || err.code == 'LOCATION_SHARE_ENDED' || err.isNotFound || err.isForbidden;
          if (over) forget(share.messageId);
          // Anything else is a dropped connection: the next point tries again.
        }
      }
    } finally {
      _busy = false;
    }
  }

  void _problem(String text) {
    if (state.problem == text) return;
    state = LiveLocationState(shares: state.shares, problem: text);
  }

  void _halt() {
    _positions?.cancel();
    _positions = null;
    _tick?.cancel();
    _tick = null;
    _last = null;
    _busy = false;
  }

  // -------------------------------------------------------------------- memory

  Future<Set<String>> _remembered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_storeKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _remember(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_storeKey, ids.toList());
    } catch (_) {
      // Remembering is a convenience: without it a share is simply not resumed after the app is closed.
    }
  }
}

final liveLocationProvider = NotifierProvider<LiveLocationController, LiveLocationState>(LiveLocationController.new);
