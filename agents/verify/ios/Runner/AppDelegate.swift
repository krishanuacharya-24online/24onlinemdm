import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VerifyPosture") else { return }
    let channel = FlutterMethodChannel(name: "com.e24online.verify/posture", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "collect" else { result(FlutterMethodNotImplemented); return }
      // An unmanaged iOS app cannot establish these system-wide security facts.
      // protectedDataAvailable is not proof that a passcode or full-disk policy is configured.
      result(["FIREWALL": "UNKNOWN", "DISK_ENCRYPTION": "UNKNOWN", "ANTIVIRUS": "UNKNOWN",
              "SCREEN_LOCK": "UNKNOWN", "SECURITY_PATCH": "UNKNOWN", "OS_RELEASE_METADATA": "UNKNOWN"])
    }
  }
}
