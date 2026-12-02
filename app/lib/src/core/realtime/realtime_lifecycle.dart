import 'dart:async';

import 'package:flutter/widgets.dart';

import 'realtime_socket.dart';

/// Decides WHEN the [RealtimeSocket] is open. One rule:
///
///   open  ⇔  signed in  AND  app in the foreground
///
/// plus: back online → reconnect now instead of waiting out the backoff.
///
/// Why close in the background: iOS suspends the app a few seconds after it
/// leaves the screen and the socket dies anyway; closing it ourselves is
/// clean, and on return the reconnect + resync catches up. (Updates while
/// the app is closed are push notifications' job, step 11.)
///
/// Inputs are plain streams, so core doesn't import the auth feature:
/// bootstrap maps `SessionCubit` to `signedIn`.
class RealtimeLifecycle {
  RealtimeLifecycle({
    required this._socket,
    required bool initiallySignedIn,
    required Stream<bool> signedIn,
    required Stream<bool> online,
  }) : _signedIn = initiallySignedIn {
    _signedInSubscription = signedIn.distinct().listen((value) {
      _signedIn = value;
      _apply();
    });
    _onlineSubscription = online
        .distinct()
        .where((on) => on)
        .listen((_) => _socket.retryNow());
    // Like observing UIApplication.didBecomeActive / didEnterBackground.
    _appLifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _apply();
      },
      onHide: () {
        _foreground = false;
        _apply();
      },
    );
    _apply();
  }

  final RealtimeSocket _socket;
  late final StreamSubscription<bool> _signedInSubscription;
  late final StreamSubscription<bool> _onlineSubscription;
  late final AppLifecycleListener _appLifecycle;

  bool _signedIn;
  bool _foreground = true;

  void _apply() {
    if (_signedIn && _foreground) {
      _socket.start();
    } else {
      unawaited(_socket.stop());
    }
  }

  Future<void> dispose() async {
    _appLifecycle.dispose();
    await _signedInSubscription.cancel();
    await _onlineSubscription.cancel();
    await _socket.stop();
  }
}
