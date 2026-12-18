import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  // Explicit engines and UIKit scene delegates are supported by Flutter 3.29.
  // Avoid newer implicit-engine protocols so this runner builds on both SDKs.
  let flutterEngine = FlutterEngine(name: "screen_size_adapter")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    guard flutterEngine.run() else { return false }
    GeneratedPluginRegistrant.register(with: flutterEngine)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

@objc class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene,
      let appDelegate = UIApplication.shared.delegate as? AppDelegate
    else { return }
    let window = UIWindow(windowScene: windowScene)
    window.rootViewController = FlutterViewController(
      engine: appDelegate.flutterEngine, nibName: nil, bundle: nil
    )
    self.window = window
    appDelegate.window = window
    window.makeKeyAndVisible()
  }
}
