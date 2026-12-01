import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// App-wide online/offline state. Screens show an offline banner, keep showing
/// cached data, disable server actions, and refresh when this turns online.
///
/// Two signals, because "has a network" ≠ "server reachable":
/// 1. The OS network path (connectivity_plus → `NWPathMonitor` on iOS):
///    Wi-Fi/cellular appeared or disappeared.
/// 2. Our own requests: a connection error/timeout means offline even with
///    Wi-Fi (captive portal, server down); any response means online.
///    Reported by the network layer via [reportRequestFailed] /
///    [reportRequestSucceeded].
///
/// While offline it checks the server every [probeInterval], so the app
/// notices when it's back even if the OS path never changed.
class ConnectivityCubit extends Cubit<bool> {
  ConnectivityCubit({
    required this._connectivity,
    required this._pingServer,
    this.probeInterval = const Duration(seconds: 10),
  }) : super(true); // assume online until told otherwise: no false banner

  final Connectivity _connectivity;

  /// Returns true if the server answered (e.g. `GET /health`).
  final Future<bool> Function() _pingServer;
  final Duration probeInterval;

  StreamSubscription<List<ConnectivityResult>>? _pathSubscription;
  Timer? _probeTimer;

  bool get isOnline => state;

  /// Called once at app start (bootstrap).
  Future<void> start() async {
    _pathSubscription = _connectivity.onConnectivityChanged.listen(
      _onPathChanged,
    );
    _onPathChanged(await _connectivity.checkConnectivity());
  }

  /// Network layer: a request failed to reach the server.
  void reportRequestFailed() => _setOnline(false);

  /// Network layer: the server answered (any status code).
  void reportRequestSucceeded() => _setOnline(true);

  void _onPathChanged(List<ConnectivityResult> results) {
    final hasPath = results.any((r) => r != ConnectivityResult.none);
    if (!hasPath) {
      _setOnline(false);
    } else {
      // A path appeared — confirm the server is really reachable.
      unawaited(_probe());
    }
  }

  Future<void> _probe() async {
    final reachable = await _pingServer();
    if (!isClosed) _setOnline(reachable);
  }

  void _setOnline(bool online) {
    if (isClosed) return;
    // Probe periodically only while offline (no polling when all is well).
    if (online) {
      _probeTimer?.cancel();
      _probeTimer = null;
    } else {
      _probeTimer ??= Timer.periodic(probeInterval, (_) => _probe());
    }
    emit(online); // equal states are skipped automatically
  }

  @override
  Future<void> close() async {
    await _pathSubscription?.cancel();
    _probeTimer?.cancel();
    return super.close();
  }
}
