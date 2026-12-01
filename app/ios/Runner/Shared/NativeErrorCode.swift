import Foundation

// MARK: - NativeErrorCode
/// Error codes sent to Dart as `PlatformException.code`. One list for every
/// native module, so the Dart side can map them in one place.
enum NativeErrorCode {
	static let keychainError = "KEYCHAIN_ERROR"
	// Added with their modules: PERMISSION_DENIED, PERMISSION_RESTRICTED,
	// LOCATION_UNAVAILABLE (step 10), PUSH_* (step 11).
}
