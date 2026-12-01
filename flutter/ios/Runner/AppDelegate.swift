import UIKit
import Flutter
import AVFoundation
import LocalAuthentication

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    do {
      // Mix remote audio with other apps while still respecting silent mode.
      try AVAudioSession.sharedInstance().setCategory(.ambient)
    } catch {
      NSLog("Failed to configure audio mixing: %@", error.localizedDescription)
    }
    dummyMethodToEnforceBundling();
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // With the UIScene life cycle, the FlutterViewController only exists once the scene
  // connects, and FlutterAppDelegate reaches its engine through `window`. A launch URL
  // also arrives with the scene instead of in launchOptions, so forward it to plugins here.
  func sceneWillConnect(window: UIWindow?, launchURL: URL?) {
    self.window = window
    GeneratedPluginRegistrant.register(with: self)
    registraBlocco()
    var launchOptions: [UIApplication.LaunchOptionsKey: Any] = [:]
    if let launchURL = launchURL {
      launchOptions[.url] = launchURL
    }
    _ = super.application(UIApplication.shared, didFinishLaunchingWithOptions: launchOptions)
  }
    
  // CondividOS: blocco dell'app con Face ID o Touch ID (lib/mobile/widgets/blocco_app.dart)
  private func registraBlocco() {
    guard let registrar = registrar(forPlugin: "CondividOSBlocco") else { return }
    let canale = FlutterMethodChannel(
      name: "it.condividos/blocco", binaryMessenger: registrar.messenger())
    canale.setMethodCallHandler { call, result in
      let contesto = LAContext()
      switch call.method {
      case "biometria":
        guard contesto.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        else { return result(nil) }
        switch contesto.biometryType {
        case .faceID: result("Face ID")
        case .touchID: result("Touch ID")
        default: result(nil)
        }
      case "sblocca":
        // Senza codice del telefono non c'è niente con cui sbloccare: meglio aprire che chiudere fuori
        guard contesto.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        else { return result(true) }
        contesto.evaluatePolicy(
          .deviceOwnerAuthentication,
          localizedReason: call.arguments as? String ?? "CondividOS"
        ) { ok, _ in
          DispatchQueue.main.async { result(ok) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  public func dummyMethodToEnforceBundling() {
      dummy_method_to_enforce_bundling();
    session_get_rgba(nil, 0);
  }
}
