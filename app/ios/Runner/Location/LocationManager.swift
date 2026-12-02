import CoreLocation
import Foundation

// MARK: - LocationAuthorization
/// App-level view of location access: `CLAuthorizationStatus` plus the
/// device-wide Location Services switch.
enum LocationAuthorization {
	case notDetermined
	case denied
	case restricted
	case servicesDisabled
	case authorized
}

// MARK: - LocationError
/// Mapped to `PERMISSION_DENIED` / `PERMISSION_RESTRICTED` /
/// `LOCATION_UNAVAILABLE` by the Pigeon layer.
enum LocationError: LocalizedError {
	case permissionDenied
	case permissionRestricted
	case unavailable(underlying: Error?)

	var errorDescription: String? {
		switch self {
		case .permissionDenied:
			return "Location permission was not granted"
		case .permissionRestricted:
			return "Location access is restricted on this device"
		case .unavailable(let underlying):
			return "Location is unavailable: \(underlying?.localizedDescription ?? "no fix")"
		}
	}
}

// MARK: - LocationManager
/// Core Location as async/await + callbacks. Knows nothing about Flutter.
@MainActor
protocol LocationManager: AnyObject {
	func authorization() async -> LocationAuthorization
	func requestAuthorization() async -> LocationAuthorization
	func currentLocation() async throws -> CLLocation
	/// Continuous updates until `stopUpdates()`. Starting again replaces the
	/// previous callbacks (only one listener: the Flutter event channel).
	func startUpdates(onUpdate: @escaping (CLLocation) -> Void, onError: @escaping (LocationError) -> Void)
	func stopUpdates()
}

// MARK: - LocationManagerImpl
/// Wraps one `CLLocationManager`.
///
/// Threading: `@MainActor`. CLLocationManager must be created and used on a
/// thread with a run loop, and it delivers delegate callbacks on that same
/// thread: the main thread. The delegate methods are `nonisolated` (the
/// ObjC protocol isn't actor-aware); `MainActor.assumeIsolated` tells the
/// compiler they already run on main (it traps if not), so they handle the
/// callback synchronously and in order, with no extra hop.
///
/// Delegate callbacks → async/await: each waiting caller parks a
/// `CheckedContinuation`; the matching callback resumes it exactly once
/// (resuming twice crashes, never resuming leaks the caller).
@MainActor
final class LocationManagerImpl: NSObject, LocationManager {
	// MARK: - Properties
	/// How old a cached fix may be and still count as "current" (seconds).
	private static let maxCachedAge: TimeInterval = 60
	private let manager = CLLocationManager()
	private var authorizationWaiters: [CheckedContinuation<LocationAuthorization, Never>] = []
	private var locationWaiters: [CheckedContinuation<CLLocation, Error>] = []
	private var onUpdate: ((CLLocation) -> Void)?
	private var onError: ((LocationError) -> Void)?

	// MARK: - Initialization
	override init() {
		super.init()
		// Weak reference inside CLLocationManager: no retain cycle.
		manager.delegate = self
		// Nearby providers, not turn-by-turn: ~100 m is plenty and much
		// cheaper on battery than GPS-level accuracy.
		manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
		// Only report after moving 50 m (fewer wake-ups, fewer map redraws).
		manager.distanceFilter = 50
	}

	// MARK: - LocationManager
	func authorization() async -> LocationAuthorization {
		// Apple: this class method can block, don't call it on the main
		// thread. `Task.detached` runs it on the cooperative thread pool.
		let servicesEnabled = await Task.detached { CLLocationManager.locationServicesEnabled() }.value
		return servicesEnabled ? Self.map(manager.authorizationStatus) : .servicesDisabled
	}

	func requestAuthorization() async -> LocationAuthorization {
		guard manager.authorizationStatus == .notDetermined else {
			return await authorization()
		}
		// Parked until `locationManagerDidChangeAuthorization` reports the answer.
		return await withCheckedContinuation { continuation in
			authorizationWaiters.append(continuation)
			manager.requestWhenInUseAuthorization()
		}
	}

	func currentLocation() async throws -> CLLocation {
		try ensureAuthorized()
		// A fix from the last minute answers immediately (Apple's advice).
		// It's also REQUIRED while live updates run (e.g. the Nearby map is
		// open in another tab): Core Location then ignores requestLocation()
		// ("ongoing location"), and with the 50 m distance filter a user who
		// isn't moving gets no new update — the caller would wait forever.
		if let last = manager.location, -last.timestamp.timeIntervalSinceNow < Self.maxCachedAge {
			return last
		}
		return try await withCheckedThrowingContinuation { continuation in
			locationWaiters.append(continuation)
			// One fix, then Core Location stops by itself. Answers in a few
			// seconds or fails with an error (~10 s timeout).
			manager.requestLocation()
		}
	}

	func startUpdates(onUpdate: @escaping (CLLocation) -> Void, onError: @escaping (LocationError) -> Void) {
		do {
			try ensureAuthorized()
		} catch let error as LocationError {
			onError(error)
			return
		} catch {
			onError(.unavailable(underlying: error))
			return
		}
		self.onUpdate = onUpdate
		self.onError = onError
		manager.startUpdatingLocation()
	}

	func stopUpdates() {
		manager.stopUpdatingLocation()
		onUpdate = nil
		onError = nil
	}

	// MARK: - Helpers
	private func ensureAuthorized() throws {
		switch manager.authorizationStatus {
		case .authorizedWhenInUse, .authorizedAlways:
			return
		case .restricted:
			throw LocationError.permissionRestricted
		default:
			// .denied, or .notDetermined (Dart asks for permission first).
			throw LocationError.permissionDenied
		}
	}

	private static func map(_ status: CLAuthorizationStatus) -> LocationAuthorization {
		switch status {
		case .notDetermined: return .notDetermined
		case .restricted: return .restricted
		case .denied: return .denied
		case .authorizedAlways, .authorizedWhenInUse: return .authorized
		@unknown default: return .denied
		}
	}

	private func handleAuthorizationChange() {
		let status = manager.authorizationStatus
		// Also fires right after the manager is created (with the current
		// status); keep waiting until the user has actually answered.
		guard status != .notDetermined else { return }

		let waiters = authorizationWaiters
		authorizationWaiters.removeAll()
		waiters.forEach { $0.resume(returning: Self.map(status)) }

		// Permission revoked in Settings while the map is open → tell the
		// listener and stop.
		if onUpdate != nil, status == .denied || status == .restricted {
			onError?(status == .restricted ? .permissionRestricted : .permissionDenied)
			stopUpdates()
		}
	}

	private func handleLocations(_ locations: [CLLocation]) {
		guard let latest = locations.last else { return }
		let waiters = locationWaiters
		locationWaiters.removeAll()
		waiters.forEach { $0.resume(returning: latest) }
		onUpdate?(latest)
	}

	private func handleFailure(_ error: Error) {
		let clError = error as? CLError
		let mapped: LocationError = clError?.code == .denied
			? .permissionDenied
			: .unavailable(underlying: error)

		// A one-shot request always gets an answer.
		let waiters = locationWaiters
		locationWaiters.removeAll()
		waiters.forEach { $0.resume(throwing: mapped) }

		// `.locationUnknown` while streaming is temporary (Core Location keeps
		// trying), so only report real failures to the stream.
		if clError?.code != .locationUnknown { onError?(mapped) }
	}
}

// MARK: - CLLocationManagerDelegate
extension LocationManagerImpl: CLLocationManagerDelegate {
	nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
		MainActor.assumeIsolated { handleAuthorizationChange() }
	}

	nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
		MainActor.assumeIsolated { handleLocations(locations) }
	}

	nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
		MainActor.assumeIsolated { handleFailure(error) }
	}
}
