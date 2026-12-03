// The live card on iOS: a Live Activity (lock screen and Dynamic Island) with the strings the rule service
// already makes for the Android card. The widget extension (ios/StaseisLive) draws it. Only "show" and
// "end" have a native side: takeEnded and takeOpen answer "not implemented", which the Dart side reads
// as nothing ended and nothing to open.
//
// The plugin is registered in two engines (the app's and the rule service's); both run on the main
// thread and see the same activities, so each call looks the activity up again.

import Flutter
import UIKit
#if canImport(ActivityKit)
import ActivityKit
#endif

public class LiveCardPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "dev.haroldpoi/live_card", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(LiveCardPlugin(), channel: channel)
    }

    /// The app is quitting (swiped away from the app switcher while a ride kept it running): end the Live
    /// Activity now, or it stays on the lock screen and in the Dynamic Island for hours with nobody to
    /// update it. The AppDelegate calls this before its plugins' own handlers, since one of them
    /// (flutter_foreground_task) blocks the main thread for 5 s there. Waits up to 2 s.
    public static func endBeforeExit() {
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            let acts = Activity<LiveCardAttributes>.activities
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
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            switch call.method {
            case "show":
                LiveActivities.show(call.arguments as? [String: Any] ?? [:])
                return result(nil)
            case "end":
                return LiveActivities.end { result(nil) } // after the dismissal, so a new ride gets a new card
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

    private static var running: [Activity<LiveCardAttributes>] {
        Activity<LiveCardAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    static func show(_ a: [String: Any]) {
        let state = LiveCardAttributes.ContentState(
            title: a["title"] as? String ?? "",
            text: a["text"] as? String ?? "",
            sub: a["sub"] as? String,
            progress: a["progress"] as? Int ?? -1,
            chip: a["chip"] as? String,
            stale: a["stale"] as? String
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(staleAfter))
        let acts = running
        if let act = acts.first {
            Task {
                await act.update(content)
                for extra in acts.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        // iOS starts one only while the app is in front (the service's first tick is) and only when
        // the user allows Live Activities for the app; otherwise there is no card, as before.
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: LiveCardAttributes(), content: content, pushType: nil)
    }

    static func end(done: @escaping () -> Void) {
        let acts = Activity<LiveCardAttributes>.activities
        if acts.isEmpty { return done() }
        Task { @MainActor in
            for act in acts { await act.end(nil, dismissalPolicy: .immediate) }
            done()
        }
    }
}

/// Must match ios/StaseisLive/LiveCardAttributes.swift field for field: ActivityKit pairs the two by the
/// type's name and decodes the state as JSON.
@available(iOS 16.1, *)
struct LiveCardAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var text: String
        var sub: String?
        var progress: Int // 0...100, or negative for no bar
        var chip: String? // the minutes, "3′"
        var stale: String? // shown in place of the minutes when the app stopped updating the card
    }
}
#endif
