import Foundation
import Security

// MARK: - KeychainError
/// Errors from Keychain Services, surfaced to Dart as `KEYCHAIN_ERROR`.
enum KeychainError: LocalizedError {
	case unexpectedStatus(OSStatus)
	case invalidData

	var errorDescription: String? {
		switch self {
		case .unexpectedStatus(let status):
			// Apple's own text for the code, e.g. "User interaction is not allowed."
			let message = SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error"
			return "Keychain error \(status): \(message)"
		case .invalidData:
			return "Keychain item is not valid UTF-8 text"
		}
	}
}

// MARK: - KeychainStore
/// Secure string storage. "Not found" is not an error: `read` returns nil and
/// `delete` succeeds.
protocol KeychainStore: Sendable {
	func save(_ value: String, forKey key: String) async throws
	func read(forKey key: String) async throws -> String?
	func delete(forKey key: String) async throws
	func deleteAll() async throws
}

// MARK: - KeychainStoreImpl
/// `kSecClassGenericPassword` items, one per key, scoped to this app by
/// `kSecAttrService`.
///
/// An `actor` so that:
/// - calls run OFF the main thread (SecItem* is blocking I/O), and
/// - calls run one at a time (no interleaved save/delete races).
actor KeychainStoreImpl: KeychainStore {
	// MARK: - Properties
	private let service: String

	// MARK: - Initialization
	init(service: String = KeychainStoreImpl.defaultService) {
		self.service = service
	}

	// MARK: - KeychainStore
	func save(_ value: String, forKey key: String) throws {
		let attributes: [String: Any] = [
			kSecValueData as String: Data(value.utf8),
			// Readable after the first unlock since boot (so background work such
			// as a push handler can use it while locked); never leaves this device
			// (excluded from backups / migration to a new phone).
			kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
		]

		// Update first; if there's nothing to update, add. Avoids delete+add,
		// which would leave a moment with no item.
		let updateStatus = SecItemUpdate(query(forKey: key) as CFDictionary, attributes as CFDictionary)
		switch updateStatus {
		case errSecSuccess:
			return
		case errSecItemNotFound:
			let newItem = query(forKey: key).merging(attributes) { _, new in new }
			let addStatus = SecItemAdd(newItem as CFDictionary, nil)
			guard addStatus == errSecSuccess else {
				throw KeychainError.unexpectedStatus(addStatus)
			}
		default:
			throw KeychainError.unexpectedStatus(updateStatus)
		}
	}

	func read(forKey key: String) throws -> String? {
		var search = query(forKey: key)
		search[kSecReturnData as String] = true
		search[kSecMatchLimit as String] = kSecMatchLimitOne

		var result: AnyObject?
		let status = SecItemCopyMatching(search as CFDictionary, &result)
		switch status {
		case errSecSuccess:
			guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
				throw KeychainError.invalidData
			}
			return value
		case errSecItemNotFound:
			return nil
		default:
			throw KeychainError.unexpectedStatus(status)
		}
	}

	func delete(forKey key: String) throws {
		let status = SecItemDelete(query(forKey: key) as CFDictionary)
		guard status == errSecSuccess || status == errSecItemNotFound else {
			throw KeychainError.unexpectedStatus(status)
		}
	}

	func deleteAll() throws {
		let status = Self.deleteAllItems(service: service)
		guard status == errSecSuccess || status == errSecItemNotFound else {
			throw KeychainError.unexpectedStatus(status)
		}
	}

	// MARK: - Shared
	static let defaultService = Bundle.main.bundleIdentifier ?? "com.nirajan.serveeasy"

	/// Deletes every item of [service]. `nonisolated static` so it can also run
	/// synchronously at launch (see `KeychainReinstallGuard`).
	nonisolated static func deleteAllItems(service: String) -> OSStatus {
		// No account attribute → matches every item of this service.
		let everything: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
		]
		return SecItemDelete(everything as CFDictionary)
	}

	// MARK: - Helpers
	/// Identifies one item: class + service (this app) + account (the key).
	private func query(forKey key: String) -> [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: key,
		]
	}
}
