import Foundation

// MARK: - KeychainHostApiImpl
/// Implements the Pigeon-generated `KeychainHostApi` (what Dart calls) by
/// delegating to `KeychainStore`, and turns Swift errors into typed codes.
///
/// Threading: Pigeon invokes these methods from `Task { @MainActor in ... }`
/// and replies on the main actor. Each `await store...` hops to the
/// `KeychainStoreImpl` actor, so the blocking Keychain work runs off the main
/// thread and the UI never stalls.
final class KeychainHostApiImpl: KeychainHostApi {
	// MARK: - Properties
	private let store: KeychainStore

	// MARK: - Initialization
	init(store: KeychainStore) {
		self.store = store
	}

	// MARK: - KeychainHostApi
	func save(key: String, value: String) async throws {
		try await mappingErrors { try await store.save(value, forKey: key) }
	}

	func read(key: String) async throws -> String? {
		try await mappingErrors { try await store.read(forKey: key) }
	}

	func delete(key: String) async throws {
		try await mappingErrors { try await store.delete(forKey: key) }
	}

	func deleteAll() async throws {
		try await mappingErrors { try await store.deleteAll() }
	}

	// MARK: - Helpers
	/// Any error → `PigeonError(code: "KEYCHAIN_ERROR")`, which Pigeon sends to
	/// Dart as a `PlatformException`. Dart never sees a raw Swift error.
	private func mappingErrors<T>(_ operation: () async throws -> T) async throws -> T {
		do {
			return try await operation()
		} catch {
			throw PigeonError(
				code: NativeErrorCode.keychainError,
				message: error.localizedDescription,
				details: nil
			)
		}
	}
}
