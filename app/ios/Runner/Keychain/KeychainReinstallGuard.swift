import Foundation

// MARK: - KeychainReinstallGuard
/// Clears Keychain items left over from a previous install.
///
/// iOS keeps Keychain items when an app is deleted, but deletes its
/// UserDefaults. So "no flag in UserDefaults" means this is the first launch
/// of a fresh install, and any token in the Keychain belongs to an old
/// install: wipe it before Flutter can read it.
enum KeychainReinstallGuard {
	// MARK: - Properties
	private static let launchedFlagKey = "serveeasy.hasLaunchedBefore"

	// MARK: - Public
	/// Call from `application(_:didFinishLaunchingWithOptions:)`, which runs
	/// before the scene creates the Flutter engine, so Dart never sees a stale
	/// token. Synchronous on purpose: one quick delete, first launch only.
	static func wipeIfFreshInstall(
		service: String = KeychainStoreImpl.defaultService,
		defaults: UserDefaults = .standard
	) {
		guard !defaults.bool(forKey: launchedFlagKey) else { return }

		let status = KeychainStoreImpl.deleteAllItems(service: service)
		guard status == errSecSuccess || status == errSecItemNotFound else {
			// e.g. launched in the background before the first unlock: leave the
			// flag unset so the wipe is retried on the next launch.
			NSLog("[KeychainReinstallGuard] wipe failed: %d", status)
			return
		}
		defaults.set(true, forKey: launchedFlagKey)
	}
}
