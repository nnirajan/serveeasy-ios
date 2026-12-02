import Foundation

// MARK: - NativeErrorCode
/// Error codes sent to Dart as `PlatformException.code`. One list for every
/// native module, so the Dart side can map them in one place.
enum NativeErrorCode {
	static let keychainError = "KEYCHAIN_ERROR"
	static let permissionDenied = "PERMISSION_DENIED"
	static let permissionRestricted = "PERMISSION_RESTRICTED"
	static let locationUnavailable = "LOCATION_UNAVAILABLE"
	static let pushRegistrationFailed = "PUSH_REGISTRATION_FAILED"
}
