import 'dart:async';

import '../logging/app_logger.dart';
import '../platform/pigeon/push_api.g.dart' as pigeon;

/// Where the app stands with notifications (our type; Pigeon stays here).
enum PushAccess { notDetermined, denied, granted }

/// Push notifications from our Swift module.
///
/// - Device token → [registerToken] (POST /devices), but only while signed
///   in (the server ties the token to the user); re-sent after each login.
/// - Tap on a notification (foreground, background or cold start) → its
///   `link` goes to [openLink], the same path as a `serveeasy://` deep link.
/// - Permission is NOT asked at launch: [askIfNeeded] is called after the
///   user's first booking, when "we'll tell you when it's confirmed" makes
///   sense (Apple HIG: ask in context).
class PushService implements pigeon.PushFlutterApi {
  PushService({
    required this._registerToken,
    required this._openLink,
    required this._logger,
    pigeon.PushHostApi? api,
  }) : _api = api ?? pigeon.PushHostApi();

  final Future<void> Function(String token) _registerToken;
  final void Function(String link) _openLink;
  final AppLogger _logger;
  final pigeon.PushHostApi _api;

  String? _token;
  bool _signedIn = false;
  StreamSubscription<bool>? _signedInSubscription;

  /// Call once at startup. Registers the Dart handler FIRST, then tells
  /// Swift it may deliver what it buffered (token, cold-start tap).
  Future<void> start({
    required bool initiallySignedIn,
    required Stream<bool> signedIn,
  }) async {
    _signedIn = initiallySignedIn;
    _signedInSubscription = signedIn.distinct().listen((value) {
      _signedIn = value;
      if (value) unawaited(_syncToken()); // new login → register again
    });
    pigeon.PushFlutterApi.setUp(this);
    await _api.listenerReady();
  }

  /// After a booking. Prompts only if never asked. Returns the user's
  /// answer, or null when no prompt was shown (already decided) — so the
  /// caller explains a denial once, right after it happened, never again.
  Future<PushAccess?> askIfNeeded() async {
    try {
      final current = _access(await _api.permissionStatus());
      if (current != PushAccess.notDetermined) return null;
      return _access(await _api.requestPermission());
    } on Object catch (error) {
      _logger.warning('Push permission request failed', error: error);
      return null;
    }
  }

  // pigeon.PushFlutterApi — called from Swift, in order.
  @override
  void onPushEvent(pigeon.PushEvent event) {
    switch (event.type) {
      case pigeon.PushEventType.token:
        _token = event.token;
        // Never log the token itself.
        _logger.info('Push: device token received');
        unawaited(_syncToken());
      case pigeon.PushEventType.received:
        // Shown as a banner by iOS; live data already comes over the
        // WebSocket, so nothing else to do here.
        _logger.info('Push: notification received in foreground');
      case pigeon.PushEventType.opened:
        final link = event.message?.link;
        _logger.info('Push: notification opened');
        if (link != null && link.isNotEmpty) _openLink(link);
    }
  }

  Future<void> dispose() async {
    pigeon.PushFlutterApi.setUp(null);
    await _signedInSubscription?.cancel();
  }

  // ---------------------------------------------------------------------------

  Future<void> _syncToken() async {
    final token = _token;
    if (token == null || !_signedIn) return;
    try {
      await _registerToken(token);
    } on Object catch (error) {
      // Not fatal: the next login or token refresh tries again.
      _logger.warning('Push: could not register device', error: error);
    }
  }

  static PushAccess _access(pigeon.PushPermission permission) =>
      switch (permission) {
        pigeon.PushPermission.notDetermined => PushAccess.notDetermined,
        pigeon.PushPermission.denied => PushAccess.denied,
        pigeon.PushPermission.authorized => PushAccess.granted,
      };
}
