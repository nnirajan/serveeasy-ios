import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
	// MARK: - Native modules
	/// Lives as long as the app. Pigeon's channel handlers also capture it
	/// strongly; owning it here makes that lifetime explicit and visible.
	private lazy var keychainHostApi = KeychainHostApiImpl(store: KeychainStoreImpl())

	// MARK: - UIApplicationDelegate
	override func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
	) -> Bool {
		// Before anything (incl. the Flutter engine) can read a stale token.
		KeychainReinstallGuard.wipeIfFreshInstall()
		return super.application(application, didFinishLaunchingWithOptions: launchOptions)
	}

	// MARK: - FlutterImplicitEngineDelegate
	/// Called once the Flutter engine exists (scene-based lifecycle). The
	/// application registrar's messenger is the channel to the Dart side.
	func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
		GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

		let messenger = engineBridge.applicationRegistrar.messenger()
		KeychainHostApiSetup.setUp(binaryMessenger: messenger, api: keychainHostApi)
	}
}
