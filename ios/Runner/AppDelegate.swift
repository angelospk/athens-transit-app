import Flutter
import UIKit
import UserNotifications
import WatchConnectivity
import flutter_foreground_task
import live_card

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let watch = WatchSender()
  private let apns = ApnsBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The foreground task runs its Dart handler in its own engine: register the plugins there too.
    SwiftFlutterForegroundTaskPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // Notifications (flutter_local_notifications, flutter_foreground_task) show and report taps.
    UNUserNotificationCenter.current().delegate = self
    watch.activate()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // Swiped away from the app switcher: the bus's Live Activity goes too (live_card), before the plugins'
  // own handlers run. A stop alert's push Live Activity stays: the push server updates it.
  override func applicationWillTerminate(_ application: UIApplication) {
    LiveCardPlugin.endBeforeExit()
    super.applicationWillTerminate(application)
  }

  // #37: the device token for push.staseis.gr (lib/background/ios_push.dart).
  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    apns.registered(deviceToken)
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    apns.failed(error)
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }

  // #65: a Universal Link, for an app without scenes (the scene gets it here: SceneDelegate).
  override func application(
    _ application: UIApplication, continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([any UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    if LinksBridge.shared.received(userActivity) { return true }
    return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
  }

  // A geo: link (a place from a map app), for an app without scenes (the scene gets it: SceneDelegate).
  override func application(
    _ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if LinksBridge.shared.received(url) { return true }
    return super.application(app, open: url, options: options)
  }

  // A stop alert from the push server shows also while the app is in front (the plugins leave a remote
  // notification to the app).
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if ApnsBridge.openJson(notification.request.content.userInfo) != nil {
      return completionHandler([.banner, .list, .sound])
    }
    super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
  }

  // A tap on a stop alert from the push server opens its bus (as a local alert's tap does).
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let json = ApnsBridge.openJson(response.notification.request.content.userInfo) {
      apns.tapped(json)
      return completionHandler()
    }
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The favourite stops for the Apple Watch app (lib/background/watch_sync.dart, docs/WATCH.md).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StaseisWatchSync") {
      let channel = FlutterMethodChannel(name: "gr.staseis.app/watch", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "sync" else { return result(FlutterMethodNotImplemented) }
        guard let json = call.arguments as? String, json.utf8.count <= 16_000 else {
          return result(FlutterError(code: "bad", message: "payload", details: nil))
        }
        self?.watch.send(json)
        result(nil)
      }
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StaseisApns") {
      apns.attach(FlutterMethodChannel(name: "gr.staseis.app/apns", binaryMessenger: registrar.messenger()))
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StaseisLinks") {
      LinksBridge.shared.attach(FlutterMethodChannel(name: "gr.staseis.app/links", binaryMessenger: registrar.messenger()))
    }
  }
}

/// #37: APNs for stop alerts. "register" asks iOS for the device token (after the notification permission,
/// which the Dart side asks first) and answers {"token": hex, "env": "sandbox" | "prod"}, or nil without
/// permission or token. "takeOpen" answers, once, the bus of a push alert whose tap the Dart side has not
/// taken yet; every tap also goes to the Dart side at once as "open". All on the main thread.
final class ApnsBridge {
  private var channel: FlutterMethodChannel?
  private var waiting: [FlutterResult] = []
  private var pendingOpen: String?

  func attach(_ ch: FlutterMethodChannel) {
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "register": self.register(result)
      case "takeOpen":
        result(self.pendingOpen)
        self.pendingOpen = nil
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func register(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      DispatchQueue.main.async {
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return result(nil) // no permission: no alert would show
        }
        self.waiting.append(result)
        UIApplication.shared.registerForRemoteNotifications()
        // No answer from iOS (no network to Apple, simulator without APNs): give up after 10 s.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.answer(nil) }
      }
    }
  }

  func registered(_ token: Data) {
    answer(["token": token.map { String(format: "%02x", $0) }.joined(), "env": ApnsBridge.env])
  }

  func failed(_ error: Error) { answer(nil) }

  private func answer(_ value: [String: String]?) {
    let all = waiting
    waiting = []
    for r in all { r(value) }
  }

  /// A tap on a push alert, in front, from the lock screen, on resume or at a cold start: kept for "takeOpen",
  /// and sent as "open" at once. Only a Dart side that took it (no FlutterMethodNotImplemented, no FlutterError)
  /// clears it, as LinksBridge does; else "takeOpen" answers it when the Dart side comes up.
  func tapped(_ json: String) {
    pendingOpen = json
    channel?.invokeMethod("open", arguments: json) { [weak self] result in
      if let r = result as? NSObject, r === FlutterMethodNotImplemented { return }
      if result is FlutterError { return }
      if self?.pendingOpen == json { self?.pendingOpen = nil }
    }
  }

  /// The "open" object of a push alert, as the JSON the Dart side's parseOpen reads; nil for other notifications.
  static func openJson(_ userInfo: [AnyHashable: Any]) -> String? {
    if let s = userInfo["open"] as? String { return s }
    guard let o = userInfo["open"] as? [String: Any], JSONSerialization.isValidJSONObject(o),
          let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
    return String(data: d, encoding: .utf8)
  }

  /// Which APNs the token belongs to. The provisioning profile says it (Xcode builds, also Release ones on a
  /// device, are signed for development: sandbox); App Store and TestFlight builds carry no profile:
  /// production. A profile that cannot be read: a Debug build is sandbox.
  static let env: String = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") else { return "prod" }
    if let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .isoLatin1) {
      let compact = text.replacingOccurrences(of: "\\s", with: "", options: .regularExpression)
      if compact.contains("<key>aps-environment</key><string>development</string>") { return "sandbox" }
      if compact.contains("<key>aps-environment</key><string>production</string>") { return "prod" }
    }
    #if DEBUG
    return "sandbox"
    #else
    return "prod"
    #endif
  }()
}

/// #65: staseis.gr Universal Links (lib/data/links.dart). "takeLink" answers, once, the link that started the
/// app; a link while the app runs goes to the Dart side as "link". A link the Dart side does not take yet (it
/// is still starting) waits for "takeLink". All on the main thread.
final class LinksBridge {
  static let shared = LinksBridge()
  private var channel: FlutterMethodChannel?
  private var pending: String?
  private var pendingShare: String? // a geo: link: "takeShare", or "share" while the app runs

  func attach(_ ch: FlutterMethodChannel) {
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "takeLink":
        result(self?.pending)
        self?.pending = nil
      case "takeShare":
        result(self?.pendingShare.map { ["text": $0] })
        self?.pendingShare = nil
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Takes a geo: link (a place from a map app, lib/core/shared_place.dart); false for any other URL.
  @discardableResult
  func received(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "geo" else { return false }
    let text = String(url.absoluteString.prefix(4000))
    pendingShare = text
    channel?.invokeMethod("share", arguments: ["text": text]) { [weak self] result in
      if let r = result as? NSObject, r === FlutterMethodNotImplemented { return }
      if result is FlutterError { return }
      if self?.pendingShare == text { self?.pendingShare = nil }
    }
    return true
  }

  /// Takes a web link's activity; false for any other activity.
  @discardableResult
  func received(_ activity: NSUserActivity) -> Bool {
    guard activity.activityType == NSUserActivityTypeBrowsingWeb, let url = activity.webpageURL,
          url.scheme == "https" else { return false }
    let link = url.absoluteString
    pending = link
    channel?.invokeMethod("link", arguments: link) { [weak self] result in
      if let r = result as? NSObject, r === FlutterMethodNotImplemented { return } // no listener yet: "takeLink"
      if result is FlutterError { return }
      if self?.pending == link { self?.pending = nil }
    }
    return true
  }
}

/// Sends the favourites to the watch as the application context: the watch gets the latest one when it
/// next runs, even if it was not reachable now. It keeps the last payload and sends it again when the
/// watch app gets installed or a watch is paired. Without a paired watch it does nothing.
/// All its state is touched on the main queue (WCSession calls back on a background queue).
final class WatchSender: NSObject, WCSessionDelegate {
  private var last: String?

  func activate() {
    guard WCSession.isSupported() else { return }
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  func send(_ json: String) {
    guard Thread.isMainThread else { return DispatchQueue.main.async { self.send(json) } }
    last = json
    push()
  }

  private func push() {
    guard WCSession.isSupported(), let json = last else { return }
    let s = WCSession.default
    guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return } // sent later
    try? s.updateApplicationContext(["json": json])
  }

  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    DispatchQueue.main.async { self.push() }
  }

  func sessionWatchStateDidChange(_ session: WCSession) { // the watch app was installed, or a watch paired
    DispatchQueue.main.async { self.push() }
  }

  func sessionDidBecomeInactive(_ session: WCSession) {}

  func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() } // a new watch was paired
}
