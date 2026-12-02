// Pigeon definition for the native push-notification module (APNs).
//
// Not compiled into the app: Pigeon generates both sides from it.
//   - Dart:  lib/src/core/platform/pigeon/push_api.g.dart
//   - Swift: ios/Runner/Pigeon/PushApi.g.swift
//
// Regenerate after editing (from app/):
//   fvm dart run pigeon --input pigeons/push_api.dart
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/core/platform/pigeon/push_api.g.dart',
    swiftOut: 'ios/Runner/Pigeon/PushApi.g.swift',
    // PigeonError already lives in KeychainApi.g.swift (same Swift module).
    swiftOptions: SwiftOptions(includeErrorClass: false),
    dartPackageName: 'serveeasy',
  ),
)
/// Maps `UNAuthorizationStatus`.
enum PushPermission {
  /// Never asked: `requestPermission` shows the system prompt.
  notDetermined,

  /// Said no; only Settings can change it.
  denied,

  /// Alerts allowed (includes provisional / ephemeral).
  authorized,
}

/// The parts of an APNs payload the app uses.
class PushMessage {
  PushMessage({this.title, this.body, this.link});

  /// `aps.alert.title` / `aps.alert.body`.
  String? title;
  String? body;

  /// Custom key `link`, e.g. `serveeasy://bookings/bkg_1`: where a tap goes.
  /// Same format as a deep link, so one code path handles both.
  String? link;
}

enum PushEventType {
  /// APNs device token (hex) arrived or changed → send it to `/devices`.
  token,

  /// Notification arrived while the app is in the foreground (it is still
  /// shown as a banner; the app may also refresh data).
  received,

  /// The user tapped a notification: foreground, background or cold start.
  opened,
}

/// One event from the native side. A flat class (type + optional fields)
/// keeps the channel simple; only the field for [type] is set.
class PushEvent {
  PushEvent({required this.type, this.token, this.message});

  PushEventType type;
  String? token;
  PushMessage? message;
}

/// Errors arrive in Dart as `PlatformException` with code
/// `PUSH_REGISTRATION_FAILED`.
@HostApi()
abstract class PushHostApi {
  /// Current permission, without prompting.
  @async
  PushPermission permissionStatus();

  /// Shows the system prompt if never asked (the app calls this after the
  /// first booking, not at launch). When allowed, also registers with APNs,
  /// so a `token` event follows.
  @async
  PushPermission requestPermission();

  /// Dart has registered its [PushFlutterApi] handler. Swift then delivers
  /// everything it buffered, in order.
  ///
  /// Why a buffer: the device token and the tap that cold-started the app
  /// both happen during launch, BEFORE Dart is running. Without it, a
  /// notification tap that opened the app would be lost.
  void listenerReady();
}

/// Swift → Dart: everything that happens on the native side, in order.
///
/// A `@FlutterApi` (Swift calls a Dart method) rather than an
/// `@EventChannelApi`: Pigeon 30 generates un-prefixed event-channel helper
/// classes, so only ONE file per Swift module may use event channels, and
/// location already does. Push events are occasional calls, not a stream.
@FlutterApi()
abstract class PushFlutterApi {
  void onPushEvent(PushEvent event);
}
