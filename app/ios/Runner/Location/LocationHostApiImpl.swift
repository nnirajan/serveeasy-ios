import CoreLocation
import Foundation
import UIKit

// MARK: - LocationHostApiImpl
/// Implements the Pigeon-generated `LocationHostApi` (what Dart calls) by
/// delegating to `LocationManager`, and turns Swift errors into typed codes.
///
/// Threading: Pigeon calls these from `Task { @MainActor in ... }` and
/// replies on the main actor; `LocationManager` is `@MainActor` too, so
/// Core Location is only ever touched on the main thread.
final class LocationHostApiImpl: LocationHostApi {
	// MARK: - Properties
	private let manager: LocationManager

	// MARK: - Initialization
	init(manager: LocationManager) {
		self.manager = manager
	}

	// MARK: - LocationHostApi
	func permissionStatus() async throws -> LocationPermission {
		Self.map(await manager.authorization())
	}

	func requestPermission() async throws -> LocationPermission {
		Self.map(await manager.requestAuthorization())
	}

	func currentLocation() async throws -> LocationFix {
		do {
			return Self.fix(from: try await manager.currentLocation())
		} catch {
			throw Self.pigeonError(from: error)
		}
	}

	/// Sync Pigeon handlers run on the main thread, where UIApplication
	/// must be used.
	func openSettings() throws {
		guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
		UIApplication.shared.open(url)
	}

	// MARK: - Mapping (shared with the stream handler)
	static func map(_ authorization: LocationAuthorization) -> LocationPermission {
		switch authorization {
		case .notDetermined: return .notDetermined
		case .denied: return .denied
		case .restricted: return .restricted
		case .servicesDisabled: return .servicesDisabled
		case .authorized: return .authorized
		}
	}

	static func fix(from location: CLLocation) -> LocationFix {
		LocationFix(
			latitude: location.coordinate.latitude,
			longitude: location.coordinate.longitude,
			accuracyMeters: location.horizontalAccuracy,
			timestampMillis: Int64(location.timestamp.timeIntervalSince1970 * 1000)
		)
	}

	/// Any error → `PigeonError` with a stable code; Dart receives it as a
	/// `PlatformException` and never sees a raw Swift/CLError.
	static func pigeonError(from error: Error) -> PigeonError {
		let code: String
		switch error as? LocationError {
		case .permissionDenied: code = NativeErrorCode.permissionDenied
		case .permissionRestricted: code = NativeErrorCode.permissionRestricted
		case .unavailable, nil: code = NativeErrorCode.locationUnavailable
		}
		return PigeonError(code: code, message: error.localizedDescription, details: nil)
	}
}

// MARK: - LocationUpdatesStreamHandlerImpl
/// The `locationUpdates` event channel. Dart `listen` → `onListen` → start
/// Core Location; Dart `cancel` (screen disposed) → `onCancel` → stop it.
///
/// Flutter calls `onListen`/`onCancel` on the main thread but they aren't
/// marked `@MainActor`; `MainActor.assumeIsolated` states that fact to the
/// compiler (and traps if it were ever false) so we can call the manager
/// synchronously, in order, without an extra `Task` hop.
final class LocationUpdatesStreamHandlerImpl: LocationUpdatesStreamHandler {
	// MARK: - Properties
	private let manager: LocationManager

	// MARK: - Initialization
	init(manager: LocationManager) {
		self.manager = manager
	}

	// MARK: - LocationUpdatesStreamHandler
	override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<LocationFix>) {
		MainActor.assumeIsolated {
			manager.startUpdates(
				onUpdate: { location in
					sink.success(LocationHostApiImpl.fix(from: location))
				},
				onError: { error in
					let pigeonError = LocationHostApiImpl.pigeonError(from: error)
					sink.error(code: pigeonError.code, message: pigeonError.message, details: nil)
				}
			)
		}
	}

	override func onCancel(withArguments arguments: Any?) {
		MainActor.assumeIsolated {
			manager.stopUpdates()
		}
	}
}
