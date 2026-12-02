import Flutter
import MapKit
import UIKit

// MARK: - NearbyMapViewFactory
/// Flutter asks this factory for a native view each time a
/// `UiKitView(viewType: NearbyMapViewFactory.viewType)` is built.
final class NearbyMapViewFactory: NSObject, FlutterPlatformViewFactory {
	/// Must match `viewType` on the Dart side.
	static let viewType = "serveeasy/nearby_map"

	// MARK: - Properties
	private let messenger: FlutterBinaryMessenger

	// MARK: - Initialization
	init(messenger: FlutterBinaryMessenger) {
		self.messenger = messenger
		super.init()
	}

	// MARK: - FlutterPlatformViewFactory
	func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
		NearbyMapView(frame: frame, viewId: viewId, messenger: messenger)
	}
}

// MARK: - NearbyMapView
/// One `MKMapView` embedded in Flutter, with its own Pigeon channels
/// (suffix = view id).
///
/// Threading: Flutter creates platform views and delivers channel messages
/// on the main thread; MapKit delegate callbacks are on main too. So
/// everything here runs on main and UIKit is used safely.
///
/// Memory: the channel handlers hold the API object strongly, and the
/// messenger outlives this view. Registering `self` would keep every map
/// alive forever (a leak). A weak proxy is registered instead; when Flutter
/// disposes the platform view, this object deinits and unregisters.
final class NearbyMapView: NSObject, FlutterPlatformView {
	// MARK: - Properties
	private let mapView: MKMapView
	private let messenger: FlutterBinaryMessenger
	private let channelSuffix: String
	private let flutterApi: NearbyMapFlutterApi
	private let hostApiProxy = WeakNearbyMapHostApi()

	/// Zoom to fit only on the first pins; later updates (e.g. filtering)
	/// keep the camera where the user moved it.
	private var hasFittedPins = false

	/// `selectPin` from Flutter also triggers the delegate's didSelect; this
	/// stops that echo being reported back as a user tap.
	private var isSelectingFromFlutter = false

	// MARK: - Initialization
	init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger) {
		self.mapView = MKMapView(frame: frame)
		self.messenger = messenger
		self.channelSuffix = String(viewId)
		self.flutterApi = NearbyMapFlutterApi(binaryMessenger: messenger, messageChannelSuffix: channelSuffix)
		super.init()

		mapView.delegate = self // weak inside MKMapView
		mapView.pointOfInterestFilter = .excludingAll // our pins, not cafés
		mapView.register(
			ProviderMarkerView.self,
			forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier
		)
		mapView.register(
			ProviderClusterView.self,
			forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier
		)

		hostApiProxy.target = self
		NearbyMapHostApiSetup.setUp(binaryMessenger: messenger, api: hostApiProxy, messageChannelSuffix: channelSuffix)
	}

	deinit {
		// Remove the handlers so nothing points at this map any more.
		NearbyMapHostApiSetup.setUp(binaryMessenger: messenger, api: nil, messageChannelSuffix: channelSuffix)
	}

	// MARK: - FlutterPlatformView
	func view() -> UIView {
		mapView
	}

	// MARK: - Commands from Flutter
	fileprivate func setPins(_ pins: [MapPin]) {
		mapView.removeAnnotations(mapView.annotations.filter { $0 is ProviderAnnotation })
		let annotations = pins.map(ProviderAnnotation.init)
		mapView.addAnnotations(annotations)

		if !hasFittedPins, !annotations.isEmpty {
			hasFittedPins = true
			mapView.showAnnotations(annotations, animated: false)
		}
	}

	fileprivate func setShowsUserLocation(_ shows: Bool) {
		mapView.showsUserLocation = shows
	}

	fileprivate func focus(latitude: Double, longitude: Double, spanMeters: Double) {
		let region = MKCoordinateRegion(
			center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
			latitudinalMeters: spanMeters,
			longitudinalMeters: spanMeters
		)
		mapView.setRegion(region, animated: true)
	}

	fileprivate func selectPin(id: String?) {
		isSelectingFromFlutter = true
		defer { isSelectingFromFlutter = false }

		guard let id, let annotation = annotation(withId: id) else {
			mapView.selectedAnnotations.forEach { mapView.deselectAnnotation($0, animated: true) }
			return
		}
		mapView.selectAnnotation(annotation, animated: true)
	}

	// MARK: - Helpers
	private func annotation(withId id: String) -> ProviderAnnotation? {
		mapView.annotations.lazy.compactMap { $0 as? ProviderAnnotation }.first { $0.id == id }
	}
}

// MARK: - MKMapViewDelegate
extension NearbyMapView: MKMapViewDelegate {
	func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
		switch annotation {
		case is ProviderAnnotation:
			return mapView.dequeueReusableAnnotationView(
				withIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier,
				for: annotation
			)
		case is MKClusterAnnotation:
			return mapView.dequeueReusableAnnotationView(
				withIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier,
				for: annotation
			)
		default:
			// The user's blue dot → MapKit draws its default.
			return nil
		}
	}

	func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
		// Cluster tapped → zoom in until its pins separate. Not reported to
		// Flutter: it isn't one provider.
		if let cluster = view.annotation as? MKClusterAnnotation {
			mapView.deselectAnnotation(cluster, animated: false)
			mapView.showAnnotations(cluster.memberAnnotations, animated: true)
			return
		}
		guard !isSelectingFromFlutter, let annotation = view.annotation as? ProviderAnnotation else { return }
		let id = annotation.id
		// The generated Flutter API is `@MainActor async`; we're already on main.
		Task { @MainActor [flutterApi] in
			try? await flutterApi.onPinTapped(id: id)
		}
	}
}

// MARK: - ProviderAnnotation
/// A pin that remembers which Flutter item it belongs to. Internal (not
/// private) because `ProviderMarkerView` reads its category.
final class ProviderAnnotation: NSObject, MKAnnotation {
	let id: String
	let coordinate: CLLocationCoordinate2D
	let title: String?
	let subtitle: String?
	let category: String?

	init(_ pin: MapPin) {
		id = pin.id
		coordinate = CLLocationCoordinate2D(latitude: pin.latitude, longitude: pin.longitude)
		title = pin.title
		subtitle = pin.subtitle
		category = pin.category
	}
}

// MARK: - WeakNearbyMapHostApi
/// Registered with the channels instead of the map itself. Holds the map
/// weakly, so the channels never keep a disposed map alive. Messages that
/// arrive after the map is gone are simply ignored.
private final class WeakNearbyMapHostApi: NearbyMapHostApi {
	weak var target: NearbyMapView?

	func setPins(pins: [MapPin]) throws { target?.setPins(pins) }
	func setShowsUserLocation(shows: Bool) throws { target?.setShowsUserLocation(shows) }
	func focus(latitude: Double, longitude: Double, spanMeters: Double) throws {
		target?.focus(latitude: latitude, longitude: longitude, spanMeters: spanMeters)
	}
	func selectPin(id: String?) throws { target?.selectPin(id: id) }
}
