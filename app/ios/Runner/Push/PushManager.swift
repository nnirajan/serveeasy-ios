import Flutter
import UIKit
import UserNotifications

// MARK: - PushManager
/// APNs + `UNUserNotificationCenter`: permission, device token, banners in
/// the foreground, taps. Delivers everything to Dart through
/// `PushFlutterApi`, buffering until Dart says it is listening.
///
/// Threading: `@MainActor` — UIApplication and the event queue are only
/// touched on main. The notification-center delegate methods don't promise
/// a thread, so they hop with `Task { @MainActor }`.
@MainActor
final class PushManager: NSObject {
	// MARK: - Properties
	private var flutterApi: PushFlutterApi?
	private var isListenerReady = false
	/// Events waiting for Dart (token at launch, cold-start tap), in order.
	private var pending: [PushEvent] = []
	private var isDraining = false

	// MARK: - Lifecycle (called by AppDelegate)
	/// Must run before `didFinishLaunching` returns: a tap that launched the
	/// app is delivered to the delegate right after.
	func install() {
		UNUserNotificationCenter.current().delegate = self
	}

	/// The Flutter engine exists: we can talk to Dart (once it's ready).
	func attach(messenger: FlutterBinaryMessenger) {
		flutterApi = PushFlutterApi(binaryMessenger: messenger)
	}

	/// Apple recommends registering on every launch (the token can change),
	/// but only prompt-free: if the user already allowed notifications.
	func registerIfAuthorized() async {
		if await permission() == .authorized {
			UIApplication.shared.registerForRemoteNotifications()
		}
	}

	func didRegister(deviceToken: Data) {
		// APNs token bytes → the hex string servers expect.
		let token = deviceToken.map { String(format: "%02x", $0) }.joined()
		enqueue(PushEvent(type: .token, token: token))
	}

	// MARK: - Called from Dart (via PushHostApiImpl)
	func permission() async -> PushPermission {
		let settings = await UNUserNotificationCenter.current().notificationSettings()
		switch settings.authorizationStatus {
		case .notDetermined: return .notDetermined
		case .denied: return .denied
		case .authorized, .provisional, .ephemeral: return .authorized
		@unknown default: return .denied
		}
	}

	func requestPermission() async throws -> PushPermission {
		_ = try await UNUserNotificationCenter.current()
			.requestAuthorization(options: [.alert, .badge, .sound])
		let result = await permission()
		if result == .authorized {
			UIApplication.shared.registerForRemoteNotifications()
		}
		return result
	}

	func listenerReady() {
		isListenerReady = true
		drain()
	}

	// MARK: - Event queue
	private func enqueue(_ event: PushEvent) {
		pending.append(event)
		drain()
	}

	/// Sends queued events ONE AT A TIME, awaiting each reply, so Dart sees
	/// them in the order they happened.
	private func drain() {
		guard isListenerReady, !isDraining, let flutterApi else { return }
		isDraining = true
		Task { @MainActor in
			while !pending.isEmpty {
				let event = pending.removeFirst()
				try? await flutterApi.onPushEvent(event: event)
			}
			isDraining = false
		}
	}

	// MARK: - Payload
	/// `aps.alert` is either a string (body only) or `{title, body}`; `link`
	/// is our custom top-level key.
	nonisolated static func message(from userInfo: [AnyHashable: Any]) -> PushMessage {
		let aps = userInfo["aps"] as? [String: Any]
		var title: String?
		var body: String?
		if let alert = aps?["alert"] as? [String: Any] {
			title = alert["title"] as? String
			body = alert["body"] as? String
		} else {
			body = aps?["alert"] as? String
		}
		return PushMessage(title: title, body: body, link: userInfo["link"] as? String)
	}
}

// MARK: - UNUserNotificationCenterDelegate
extension PushManager: UNUserNotificationCenterDelegate {
	/// App in the FOREGROUND: iOS would hide the banner by default. Show it
	/// anyway (the user should still see "Booking confirmed") and tell Dart.
	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		willPresent notification: UNNotification,
		withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
	) {
		let message = Self.message(from: notification.request.content.userInfo)
		Task { @MainActor in self.enqueue(PushEvent(type: .received, message: message)) }
		completionHandler([.banner, .list, .sound])
	}

	/// The user TAPPED a notification: foreground, background, or the tap
	/// that cold-started the app (then Dart isn't ready yet → queued).
	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		didReceive response: UNNotificationResponse,
		withCompletionHandler completionHandler: @escaping () -> Void
	) {
		let message = Self.message(from: response.notification.request.content.userInfo)
		Task { @MainActor in self.enqueue(PushEvent(type: .opened, message: message)) }
		completionHandler()
	}
}

// MARK: - PushHostApiImpl
/// Implements the Pigeon `PushHostApi` by forwarding to `PushManager`.
/// Separate from it because the generated protocol isn't main-actor
/// isolated (same split as `LocationHostApiImpl`).
final class PushHostApiImpl: PushHostApi {
	// MARK: - Properties
	private let manager: PushManager

	// MARK: - Initialization
	init(manager: PushManager) {
		self.manager = manager
	}

	// MARK: - PushHostApi
	func permissionStatus() async throws -> PushPermission {
		await manager.permission()
	}

	func requestPermission() async throws -> PushPermission {
		do {
			return try await manager.requestPermission()
		} catch {
			throw PigeonError(
				code: NativeErrorCode.pushRegistrationFailed,
				message: error.localizedDescription,
				details: nil
			)
		}
	}

	/// Sync Pigeon handlers run on the main thread.
	func listenerReady() throws {
		MainActor.assumeIsolated { manager.listenerReady() }
	}
}
