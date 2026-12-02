import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../location/location_service.dart';
import '../platform/pigeon/nearby_map_api.g.dart' as pigeon;

/// One pin on [NativeMap]. Our own type, so screens don't import Pigeon.
class MapMarker extends Equatable {
  const MapMarker({
    required this.id,
    required this.title,
    required this.position,
    this.subtitle,
    this.category,
  });

  final String id;
  final String title;
  final String? subtitle;
  final GeoPoint position;

  /// Chooses the pin's icon on the native side (e.g. "Plumbing" → wrench).
  final String? category;

  @override
  List<Object?> get props => [id, title, subtitle, position, category];
}

/// Imperative commands (camera moves), handed out by [NativeMap.onCreated].
/// Like `GoogleMapController` in google_maps_flutter.
class NativeMapController {
  NativeMapController._(this._api);

  final pigeon.NearbyMapHostApi _api;

  /// Animates the camera to [center], about [spanMeters] across.
  Future<void> focus(GeoPoint center, {double spanMeters = 2000}) =>
      _api.focus(center.latitude, center.longitude, spanMeters);
}

/// The native iOS `MKMapView` (Swift `NearbyMapView`) as a Flutter widget.
///
/// Declarative: pass [markers] / [showsUserLocation] / [selectedMarkerId]
/// and the widget sends only what changed to Swift in [didUpdateWidget].
class NativeMap extends StatefulWidget {
  const NativeMap({
    required this.markers,
    this.showsUserLocation = false,
    this.selectedMarkerId,
    this.onMarkerTapped,
    this.onCreated,
    super.key,
  });

  /// Must match `NearbyMapViewFactory.viewType` in Swift.
  static const viewType = 'serveeasy/nearby_map';

  final List<MapMarker> markers;
  final bool showsUserLocation;
  final String? selectedMarkerId;
  final ValueChanged<String>? onMarkerTapped;
  final ValueChanged<NativeMapController>? onCreated;

  @override
  State<NativeMap> createState() => _NativeMapState();
}

class _NativeMapState extends State<NativeMap>
    implements pigeon.NearbyMapFlutterApi {
  /// Null until the native view exists. Changes before that are not lost:
  /// [_onPlatformViewCreated] sends the current values.
  pigeon.NearbyMapHostApi? _api;
  String? _channelSuffix;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Map of nearby service providers',
      child: UiKitView(
        viewType: NativeMap.viewType,
        onPlatformViewCreated: _onPlatformViewCreated,
        // Without this, a parent scroll view / page swipe could win the
        // gesture arena and the map wouldn't pan or pinch.
        gestureRecognizers: const {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      ),
    );
  }

  /// [id] is the same view id Swift received: both sides use it as the
  /// Pigeon channel suffix, so this widget talks only to its own map.
  void _onPlatformViewCreated(int id) {
    if (!mounted) return;
    final suffix = '$id';
    final api = pigeon.NearbyMapHostApi(messageChannelSuffix: suffix);
    _channelSuffix = suffix;
    _api = api;
    pigeon.NearbyMapFlutterApi.setUp(this, messageChannelSuffix: suffix);

    _send(() => api.setPins(_pins(widget.markers)));
    _send(() => api.setShowsUserLocation(widget.showsUserLocation));
    if (widget.selectedMarkerId != null) {
      _send(() => api.selectPin(widget.selectedMarkerId));
    }
    widget.onCreated?.call(NativeMapController._(api));
  }

  @override
  void didUpdateWidget(NativeMap old) {
    super.didUpdateWidget(old);
    final api = _api;
    if (api == null) return;
    // Equatable markers → cheap "did anything change" check, so a rebuild
    // with the same data doesn't resend every pin.
    if (!listEquals(old.markers, widget.markers)) {
      _send(() => api.setPins(_pins(widget.markers)));
    }
    if (old.showsUserLocation != widget.showsUserLocation) {
      _send(() => api.setShowsUserLocation(widget.showsUserLocation));
    }
    if (old.selectedMarkerId != widget.selectedMarkerId) {
      _send(() => api.selectPin(widget.selectedMarkerId));
    }
  }

  @override
  void dispose() {
    // Stop listening for taps from this map. (Swift unregisters its side
    // when the platform view is disposed.)
    if (_channelSuffix case final suffix?) {
      pigeon.NearbyMapFlutterApi.setUp(null, messageChannelSuffix: suffix);
    }
    super.dispose();
  }

  // pigeon.NearbyMapFlutterApi — called from Swift.
  @override
  void onPinTapped(String id) => widget.onMarkerTapped?.call(id);

  // ---------------------------------------------------------------------------

  static List<pigeon.MapPin> _pins(List<MapMarker> markers) => [
    for (final marker in markers)
      pigeon.MapPin(
        id: marker.id,
        title: marker.title,
        subtitle: marker.subtitle,
        latitude: marker.position.latitude,
        longitude: marker.position.longitude,
        category: marker.category,
      ),
  ];

  /// Fire-and-forget, but never silently: a channel error here would mean
  /// the native view is gone mid-update, which is safe to ignore in release
  /// and worth seeing in debug.
  void _send(Future<void> Function() call) {
    call().catchError((Object error) {
      assert(false, 'NativeMap channel call failed: $error');
    });
  }
}
