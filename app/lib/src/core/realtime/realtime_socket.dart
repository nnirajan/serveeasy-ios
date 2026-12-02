import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../logging/app_logger.dart';

/// Opens the socket. Swappable so tests can pass a fake channel.
typedef SocketConnector = WebSocketChannel Function(
  Uri url,
  Map<String, String> headers,
);

/// The access token to send in the handshake, or null if signed out.
///
/// [afterFailure] is true when the previous attempt failed: the token may
/// have expired, so the caller can refresh it first (a REST call through
/// the auth interceptor does that).
typedef AccessTokenProvider = Future<String?> Function({
  required bool afterFailure,
});

/// A WebSocket that **reconnects by itself** with exponential backoff and
/// jitter. Knows nothing about bookings: it hands out decoded JSON objects.
///
/// Lifecycle: [start] when signed in (and the app is in the foreground),
/// [stop] on logout/background. Both are safe to call repeatedly.
class RealtimeSocket {
  RealtimeSocket({
    required this._url,
    required this._accessToken,
    required this._logger,
    SocketConnector? connector,
    Random? random,
    this._baseDelay = const Duration(seconds: 1),
    this._maxDelay = const Duration(seconds: 30),
  }) : _connector = connector ?? _ioConnect,
       _random = random ?? Random();

  final Uri _url;
  final AccessTokenProvider _accessToken;
  final AppLogger _logger;
  final SocketConnector _connector;
  final Random _random;
  final Duration _baseDelay;
  final Duration _maxDelay;

  final _messages = StreamController<Map<String, Object?>>.broadcast();
  final _connected = StreamController<void>.broadcast();

  /// Every JSON object the server sends.
  Stream<Map<String, Object?>> get messages => _messages.stream;

  /// Fires after every successful (re)connect. Events sent while we were
  /// disconnected are lost, so listeners refetch here.
  Stream<void> get connected => _connected.stream;

  bool _running = false;

  /// Bumped by [stop]. An async step that resumes with an old value knows
  /// it belongs to a stopped run and quits (like checking a cancel token).
  int _generation = 0;

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _retryTimer;
  int _failedAttempts = 0;

  void start() {
    if (_running) return;
    _running = true;
    unawaited(_connect());
  }

  /// Skips the backoff wait, e.g. when the device comes back online.
  void retryNow() {
    if (!_running || _channel != null) return;
    _failedAttempts = 0;
    unawaited(_connect());
  }

  Future<void> stop() async {
    _running = false;
    _generation++;
    _retryTimer?.cancel();
    _failedAttempts = 0;
    await _closeChannel();
  }

  /// Called once, at app teardown (DI dispose).
  Future<void> dispose() async {
    await stop();
    await _messages.close();
    await _connected.close();
  }

  // ---------------------------------------------------------------------------

  Future<void> _connect() async {
    _retryTimer?.cancel();
    final generation = _generation;

    final token = await _accessToken(afterFailure: _failedAttempts > 0);
    if (generation != _generation || _channel != null) return;
    if (token == null) {
      // Signed out: nothing to connect with. The owner calls stop().
      _logger.warning('Realtime: no access token, not connecting');
      return;
    }

    final channel = _connector(_url, {'Authorization': 'Bearer $token'});
    _channel = channel;
    try {
      // Completes when the HTTP upgrade succeeds; throws on refused
      // connection, timeout or a non-101 answer (e.g. 401).
      await channel.ready;
    } on Object catch (error) {
      if (generation != _generation) return;
      _channel = null;
      _logger.warning('Realtime: connect failed', error: error);
      _scheduleRetry();
      return;
    }
    if (generation != _generation) {
      // stop() ran while we were waiting: close what we just opened.
      await channel.sink.close();
      return;
    }

    _logger.info('Realtime: connected');
    _failedAttempts = 0;
    _subscription = channel.stream.listen(
      _onData,
      onError: (Object error) =>
          _logger.warning('Realtime: socket error', error: error),
      onDone: () => _onClosed(generation),
    );
    _connected.add(null);
  }

  void _onData(Object? data) {
    if (data is! String) return;
    try {
      final json = jsonDecode(data);
      if (json is Map<String, Object?>) _messages.add(json);
    } on FormatException catch (error) {
      // One bad message must not kill the connection.
      _logger.warning('Realtime: ignoring non-JSON message', error: error);
    }
  }

  /// Server closed, network dropped, or a ping went unanswered.
  void _onClosed(int generation) {
    if (generation != _generation) return;
    _logger.info('Realtime: disconnected');
    _subscription = null;
    _channel = null;
    _scheduleRetry();
  }

  /// Exponential backoff with **full jitter**: wait a random time between 0
  /// and min(max, base × 2^attempt). Doubling stops us hammering a server
  /// that is down; the randomness spreads out thousands of clients that
  /// all dropped at the same moment, so they don't reconnect in one spike
  /// (the "thundering herd").
  void _scheduleRetry() {
    if (!_running) return;
    final exponent = min(_failedAttempts, 5); // 1s,2s,4s…32s → capped below
    final ceiling = min(
      _baseDelay.inMilliseconds * (1 << exponent),
      _maxDelay.inMilliseconds,
    );
    final delay = Duration(milliseconds: _random.nextInt(ceiling + 1));
    _failedAttempts++;
    _logger.info('Realtime: retry #$_failedAttempts in ${delay.inSeconds}s');
    _retryTimer = Timer(delay, () => unawaited(_connect()));
  }

  Future<void> _closeChannel() async {
    final channel = _channel;
    _channel = null;
    await _subscription?.cancel();
    _subscription = null;
    await channel?.sink.close();
  }

  /// `pingInterval`: dart:io pings every 20 s; if the pong doesn't come back
  /// the socket closes, so a silently dead connection (Wi-Fi switched,
  /// NAT timeout) is noticed and [_onClosed] reconnects.
  static WebSocketChannel _ioConnect(Uri url, Map<String, String> headers) =>
      IOWebSocketChannel.connect(
        url,
        headers: headers,
        pingInterval: const Duration(seconds: 20),
        connectTimeout: const Duration(seconds: 10),
      );
}
