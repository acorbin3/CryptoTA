import Flutter
import UIKit
import UserNotifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Let price-alert notifications show while the app is open.
    UNUserNotificationCenter.current().delegate = self

    // Background isolates need the plugins too (http cache, prefs, notifications).
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // Identifiers must match Info.plist and lib/data/alerts.dart.
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "com.backflippedstudios.cryptota.price_alert_check",
      frequency: NSNumber(value: 15 * 60))
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "com.backflippedstudios.cryptota.market_refresh",
      frequency: NSNumber(value: 3 * 60 * 60))

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
