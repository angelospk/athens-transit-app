import ActivityKit

/// Must match packages/live_card/ios/live_card/Sources/live_card/LiveCardPlugin.swift field for field:
/// ActivityKit pairs the two by the type's name and decodes the state as JSON.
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
