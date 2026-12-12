// The live card on iOS: a Live Activity (lock screen and Dynamic Island) with the strings the rule service
// already makes for the Android card. The widget extension (ios/StaseisLive) draws it. "show" and "end"
// drive the app's own (local) card; takeEnded answers "not implemented", which the Dart side reads as nothing
// ended. A tap on a card opens the app with staseis://live?o=<payload> (the widget's URL: the card's `open`, else
// "rule:<ruleId>" for a push card); the scene hands it to `received`, and "open" tells Dart to fetch it with "takeOpen".
//
// #37: a stop alert has its own push Live Activity ("startPush", "endPush"), which push.staseis.gr
// updates over APNs with the app suspended or killed. Its attributes carry the rule id; a local card has
// none. show/end and the swipe-kill never touch a push activity.
//
// The plugin is registered in two engines (the app's and the rule service's); both run on the main
// thread and see the same activities, so each call looks the activity up again.

import Flutter
import UIKit
#if canImport(ActivityKit)
import ActivityKit
#endif

public class LiveCardPlugin: NSObject, FlutterPlugin {
    /// The app engine's channel (registered first; the rule service's engine comes later and goes): a rotated
    /// push token goes to the Dart side there.
    static var appChannel: FlutterMethodChannel?

    /// The payload of a tapped card the Dart side has not taken yet (main thread only).
    private static var pendingOpen: String?

    /// Push notifications and Live Activities share the same pending tap. A newer tap wins.
    public static func tapped(_ payload: String) {
        pendingOpen = payload
        appChannel?.invokeMethod("open", arguments: nil)
    }

    /// Resume and the foreground callback both drain takeOpen. Only one can consume the tap.
    @discardableResult
    public static func received(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "staseis", url.host == "live",
              let o = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "o" })?.value,
              !o.isEmpty, o.utf8.count <= 4000 else { return false }
        tapped(o)
        return true
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "dev.haroldpoi/live_card", binaryMessenger: registrar.messenger())
        if appChannel == nil { appChannel = channel }
        registrar.addMethodCallDelegate(LiveCardPlugin(), channel: channel)
    }

    /// The app is quitting (swiped away from the app switcher while a ride kept it running): end the local
    /// Live Activity now, or it stays on the lock screen and in the Dynamic Island for hours with nobody to
    /// update it. A stop alert's push Live Activity stays: the push server keeps updating it with the app
    /// killed. The AppDelegate calls this before its plugins' own handlers, since one of them
    /// (flutter_foreground_task) blocks the main thread for 5 s there. Waits up to 2 s.
    public static func endBeforeExit() {
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            let acts = LiveActivities.local
            if acts.isEmpty { return }
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                for act in acts { await act.end(nil, dismissalPolicy: .immediate) }
                done.signal()
            }
            _ = done.wait(timeout: .now() + 2)
        }
        #endif
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        if call.method == "takeOpen" {
            result(LiveCardPlugin.pendingOpen)
            LiveCardPlugin.pendingOpen = nil
            return
        }
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            switch call.method {
            case "show":
                return result(LiveActivities.show(call.arguments as? [String: Any] ?? [:]))
            case "end":
                return LiveActivities.end { result(nil) } // after the dismissal, so a new ride gets a new card
            case "startPush":
                return LiveActivities.startPush(call.arguments as? [String: Any] ?? [:]) { result($0) }
            case "endPush":
                let a = call.arguments as? [String: Any]
                return LiveActivities.endPush(ruleId: a?["ruleId"] as? String) { result(nil) }
            default:
                break
            }
        }
        #endif
        result(FlutterMethodNotImplemented)
    }
}

#if canImport(ActivityKit)
@available(iOS 16.2, *)
enum LiveActivities {
    /// Seen as old after this long without an update: the app stopped (killed, or no network).
    static let staleAfter: TimeInterval = 120

    /// How long startPush waits for the first push token.
    static let tokenWait: TimeInterval = 5

    /// The app's own cards (a ride, a trip): no rule id and no push token. A stop alert's push card has both.
    static var local: [Activity<LiveCardAttributes>] {
        Activity<LiveCardAttributes>.activities.filter { $0.attributes.ruleId == nil && $0.pushToken == nil }
    }

    private static var running: [Activity<LiveCardAttributes>] {
        local.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    private static func pushed(_ ruleId: String?) -> [Activity<LiveCardAttributes>] {
        Activity<LiveCardAttributes>.activities.filter {
            ($0.attributes.ruleId != nil || $0.pushToken != nil) && (ruleId == nil || $0.attributes.ruleId == ruleId)
        }
    }

    private static func contentState(_ a: [String: Any]) -> LiveCardAttributes.ContentState {
        LiveCardAttributes.ContentState(
            title: a["title"] as? String ?? "",
            text: a["text"] as? String ?? "",
            sub: a["sub"] as? String,
            progress: a["progress"] as? Int ?? -1,
            chip: a["chip"] as? String,
            stale: a["stale"] as? String,
            open: a["open"] as? String
        )
    }

    private static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    static func show(_ a: [String: Any]) -> Bool {
        let state = contentState(a)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(staleAfter))
        let acts = running
        if let act = acts.first {
            Task {
                await act.update(content)
                for extra in acts.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            }
            return true
        }
        // iOS starts one only while the app is in front (the service's first tick is) and only when
        // the user allows Live Activities for the app; otherwise there is no card, as before.
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        return (try? Activity.request(attributes: LiveCardAttributes(), content: content, pushType: nil)) != nil
    }

    static func end(done: @escaping () -> Void) {
        let acts = local
        if acts.isEmpty { return done() }
        Task { @MainActor in
            for act in acts { await act.end(nil, dismissalPolicy: .immediate) }
            done()
        }
    }

    /// A stop alert's push card: the one of this rule if it runs, else a new one. Answers its push token
    /// (hex), or nil when Live Activities are off or no token came within [tokenWait]. A later token
    /// (ActivityKit may rotate it) goes to the Dart side as "pushToken".
    static func startPush(_ a: [String: Any], done: @escaping (String?) -> Void) {
        guard let ruleId = a["ruleId"] as? String, !ruleId.isEmpty else { return done(nil) }
        if let act = pushed(ruleId).first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            if let t = act.pushToken { return done(hex(t)) }
            return wait(for: act, ruleId: ruleId, done: done)
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return done(nil) }
        // No stale date: the server's updates say when the card is old.
        let content = ActivityContent(state: contentState(a), staleDate: nil)
        guard let act = try? Activity.request(attributes: LiveCardAttributes(ruleId: ruleId), content: content, pushType: .token) else {
            return done(nil)
        }
        wait(for: act, ruleId: ruleId, done: done)
    }

    private static func wait(for act: Activity<LiveCardAttributes>, ruleId: String, done: @escaping (String?) -> Void) {
        let once = Once(done)
        Task { @MainActor in
            for await data in act.pushTokenUpdates {
                let t = hex(data)
                // The first token answers startPush; a rotated one goes to the Dart side.
                if !once.answer(t) {
                    LiveCardPlugin.appChannel?.invokeMethod("pushToken", arguments: ["ruleId": ruleId, "token": t])
                }
            }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(tokenWait * 1_000_000_000))
            _ = once.answer(nil) // no token in time: the alert goes on without the card's updates
        }
    }

    /// End the push card of [ruleId] (the alert was deleted), or every push card (nil: «Διαγραφή όλων»).
    static func endPush(ruleId: String?, done: @escaping () -> Void) {
        let acts = pushed(ruleId)
        if acts.isEmpty { return done() }
        Task { @MainActor in
            for act in acts { await act.end(nil, dismissalPolicy: .immediate) }
            done()
        }
    }
}

/// Answers a Flutter result once. Used only from main-actor tasks.
final class Once {
    private var done: ((String?) -> Void)?
    init(_ done: @escaping (String?) -> Void) { self.done = done }

    /// false when it was answered already.
    func answer(_ t: String?) -> Bool {
        guard let d = done else { return false }
        done = nil
        d(t)
        return true
    }
}

/// Must match ios/StaseisLive/LiveCardAttributes.swift field for field: ActivityKit pairs the two by the
/// type's name and decodes the state as JSON.
@available(iOS 16.1, *)
struct LiveCardAttributes: ActivityAttributes {
    var ruleId: String? = nil // a stop alert's push card (#37); nil for the app's own card

    public struct ContentState: Codable, Hashable {
        var title: String
        var text: String
        var sub: String?
        var progress: Int // 0...100, or negative for no bar
        var chip: String? // the minutes, "3′"
        var stale: String? // shown in place of the minutes when the app stopped updating the card
        var open: String? = nil // what a tap opens (the app's payload); nil: a push card opens its rule
    }
}
#endif
