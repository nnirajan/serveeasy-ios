import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
	// MARK: - Native modules
	/// Lives as long as the app. Pigeon's channel handlers also capture it
	/// strongly; owning it here makes that lifetime explicit and visible.
	private lazy var keychainHostApi = KeychainHostApiImpl(store: KeychainStoreImpl())
	/// One CLLocationManager for the app, shared by the calls and the stream.
	/// Created on first use, which is on the main thread (engine setup).
	private lazy var locationManager = LocationManagerImpl()
	/// Push notifications: permission, APNs token, banners, taps.
	private lazy var pushManager = PushManager()

	// MARK: - UIApplicationDelegate
	override func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
	) -> Bool {
		// Before anything (incl. the Flutter engine) can read a stale token.
		KeychainReinstallGuard.wipeIfFreshInstall()
		let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
		// After super, so the notification-center delegate is ours; before
		// returning, so a tap that launched the app isn't missed.
		pushManager.install()
		Task { await pushManager.registerIfAuthorized() }
		return launched
	}

	// MARK: - Remote notifications
	override func application(
		_ application: UIApplication,
		didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
	) {
		super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
		pushManager.didRegister(deviceToken: deviceToken)
	}

	override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
		super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
		// No token (e.g. missing entitlement). Banners from `simctl push`
		// still work; the server just can't target this device.
		NSLog("ServeEasy: APNs registration failed: %@", error.localizedDescription)
	}

	// MARK: - FlutterImplicitEngineDelegate
	/// Called once the Flutter engine exists (scene-based lifecycle). The
	/// application registrar's messenger is the channel to the Dart side.
	func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
		GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

		let messenger = engineBridge.applicationRegistrar.messenger()
		KeychainHostApiSetup.setUp(binaryMessenger: messenger, api: keychainHostApi)
		LocationHostApiSetup.setUp(binaryMessenger: messenger, api: LocationHostApiImpl(manager: locationManager))
		LocationUpdatesStreamHandler.register(
			with: messenger,
			streamHandler: LocationUpdatesStreamHandlerImpl(manager: locationManager)
		)

		pushManager.attach(messenger: messenger)
		PushHostApiSetup.setUp(binaryMessenger: messenger, api: PushHostApiImpl(manager: pushManager))

		// Native MapKit view, created by Flutter's `UiKitView`.
		engineBridge.pluginRegistry.registrar(forPlugin: "NearbyMapView")?.register(
			NearbyMapViewFactory(messenger: messenger),
			withId: NearbyMapViewFactory.viewType
		)
	}
}
