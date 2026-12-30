// The bus's Live Activity: lock screen and Dynamic Island. It draws the strings the rule service makes
// for the Android live card (lib/background/service.dart, _updateLive): the title ("040 · Πανεπιστήμιο σε
// 3′"), the line under it ("φτάνει 8:56 · 2 στάσεις · στην ώρα του"), the bar to the stop and the minutes.
// It has no network and no text of its own: the app sends everything, in the user's language.
// #60: a trip followed in the background (lib/background/trip_bg.dart) sends its stage the same way, minutes first
// ("4′ · Περπάτα ως Σύνταγμα", "6′ · Στο 040 → Πειραιάς", "Κατεβαίνεις Ομόνοια" under it). No text is cut: two
// lines and a smaller font before an ellipsis. The service sends a card only when it changed (Apple limits how
// often a Live Activity updates) and ends it on the arrival, on «Σταμάτα», and when the app quits.
// One card at a time (#37, #60): the trip, else a ride, else the stop alert whose bus comes soonest. A tap opens
// what it follows (`openURL`).

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct StaseisLiveBundle: WidgetBundle {
    var body: some Widget {
        LiveCardWidget()
        StopHomeWidget()
        PlaceHomeWidget()
    }
}

private struct HomeEntry: TimelineEntry { let date: Date; let title: String; let subtitle: String; let rows: [String]; let offline: Bool }
private struct HomeProvider: TimelineProvider {
    let place: Bool
    func placeholder(in context: Context) -> HomeEntry { HomeEntry(date: .now, title: place ? "Σπίτι" : "Η στάση μου", subtitle: "", rows: ["—"], offline: false) }
    func getSnapshot(in context: Context, completion: @escaping (HomeEntry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .after(.now.addingTimeInterval(60))))
    }
    private func read() -> HomeEntry {
        let d = UserDefaults(suiteName: "group.gr.staseis.app") ?? .standard
        let title = d.string(forKey: place ? "p_title" : "w_title") ?? (place ? "Σπίτι" : "Η στάση μου")
        let subtitle = d.string(forKey: place ? "p_sub" : "w_sub") ?? ""
        let raw = d.string(forKey: place ? "p_payload" : "w_rows") ?? "[]"
        var rows: [String] = []
        if let data = raw.data(using: .utf8), let decoded = try? JSONSerialization.jsonObject(with: data) {
            let object: [[String: Any]]? = place ? (decoded as? [String: Any])?["rows"] as? [[String: Any]] : decoded as? [[String: Any]]
            if let object {
            for row in object.prefix(4) {
                let line = row["line"] as? String ?? ""
                let at = (row["at"] as? [NSNumber])?.first?.int64Value ?? 0
                let time = at > 0 ? Date(timeIntervalSince1970: TimeInterval(at)).formatted(date: .omitted, time: .shortened) : "—"
                rows.append(line.isEmpty ? time : "\(line)  \(time)")
            }
            }
        }
        if rows.isEmpty { rows = ["—"] }
        return HomeEntry(date: .now, title: title, subtitle: subtitle, rows: rows, offline: subtitle == "Offline")
    }
}

private struct HomeWidgetView: View {
    let entry: HomeEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.headline).lineLimit(1)
            if !entry.subtitle.isEmpty { Text(entry.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            ForEach(entry.rows, id: \.self) { Text($0).font(.subheadline.monospacedDigit()).lineLimit(1) }
            if entry.offline { Text("Offline").font(.caption2).foregroundStyle(.orange) }
        }.padding(10).containerBackground(.fill.tertiary, for: .widget)
    }
}

private struct StopHomeWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "StopHomeWidget", provider: HomeProvider(place: false)) { HomeWidgetView(entry: $0) }.configurationDisplayName("Stop board").description("Next departures at your stop").supportedFamilies([.systemSmall, .systemMedium]) }
}
private struct PlaceHomeWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "PlaceHomeWidget", provider: HomeProvider(place: true)) { HomeWidgetView(entry: $0).widgetURL(URL(string: "staseis://plan?to=home")) }.configurationDisplayName("Place departures").description("Next departures for a saved place").supportedFamilies([.systemSmall, .systemMedium]) }
}

/// The app's accent (lib/ui/theme.dart): deep blue in light mode, light blue in dark mode.
private let accent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0x8A / 255, green: 0xB4 / 255, blue: 0xF8 / 255, alpha: 1)
    : UIColor(red: 0x1A / 255, green: 0x56 / 255, blue: 0xC4 / 255, alpha: 1) })

private let warn = Color(red: 1.0, green: 0.698, blue: 0.361) // the app's late colour

struct LiveCardWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveCardAttributes.self) { context in
            LockScreenCard(state: context.state.shown(stale: context.isStale), stale: context.isStale)
                .padding(16)
                .activitySystemActionForegroundColor(accent)
                .widgetURL(openURL(context.attributes, context.state))
        } dynamicIsland: { context in
            let s = context.state.shown(stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BusMark(size: 36).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let chip = s.chip { Minutes(chip: chip, font: .title2) }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(s.title).font(.headline).lineLimit(2).minimumScaleFactor(0.75)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(s.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.8)
                        if let note = s.note { Text(note).font(.caption).foregroundStyle(warn).lineLimit(1) }
                        if s.progress >= 0 { Bar(progress: s.progress) }
                    }
                }
            } compactLeading: {
                Image(systemName: "bus.fill").foregroundStyle(accent)
            } compactTrailing: {
                if let chip = s.chip {
                    Minutes(chip: chip, font: .body)
                } else if context.isStale {
                    Image(systemName: "exclamationmark.arrow.circlepath").foregroundStyle(warn)
                }
            } minimal: {
                if let chip = s.chip {
                    Minutes(chip: chip, font: .caption)
                } else if context.isStale {
                    Image(systemName: "exclamationmark.arrow.circlepath").foregroundStyle(warn)
                } else {
                    Image(systemName: "bus.fill").foregroundStyle(accent)
                }
            }
            .widgetURL(openURL(context.attributes, context.state))
        }
    }
}

/// What a tap opens: the app with the card's target (lib/background/live_pick.dart), handed over by
/// live_card's LiveCardPlugin.received. A push card (a stop alert, its text from the server) opens its rule.
private func openURL(_ a: LiveCardAttributes, _ s: LiveCardAttributes.ContentState) -> URL? {
    guard let o = s.open ?? a.ruleId.map({ "rule:" + $0 }) else { return nil }
    var allowed = CharacterSet.urlQueryAllowed
    allowed.remove(charactersIn: "&=+?#") // the payload is JSON: these would split or change the query
    var c = URLComponents()
    c.scheme = "staseis"
    c.host = "live"
    c.percentEncodedQueryItems = [URLQueryItem(name: "o", value: o.addingPercentEncoding(withAllowedCharacters: allowed))]
    return c.url
}

extension LiveCardAttributes.ContentState {
    /// The service sends "live" when the data is current and a sentence when it is not (offline).
    var note: String? {
        guard let sub, !sub.isEmpty, sub != "live" else { return nil }
        return sub
    }

    /// What to draw. Old data (the app stopped updating: killed, or suspended without the trip stream)
    /// keeps the line and stop but drops every estimate: the minutes, the bar, and the time line, which
    /// gives way to the service's "not updating, open the app".
    func shown(stale: Bool) -> Self {
        guard stale else { return self }
        var s = self
        if let chip, title.hasPrefix(chip + " · ") {
            s.title = String(title.dropFirst(chip.count + 3)) // a trip's stage: "4′ · Περπάτα ως Σύνταγμα" → its words
        } else {
            s.title = title.components(separatedBy: " · ").first ?? title // "040 · Πανεπιστήμιο σε 3′" → "040"
        }
        s.text = self.stale ?? text
        s.sub = nil
        s.progress = -1
        s.chip = nil
        return s
    }
}

private struct LockScreenCard: View {
    let state: LiveCardAttributes.ContentState
    let stale: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            BusMark(size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(state.title).font(.headline).lineLimit(2).minimumScaleFactor(0.75)
                Text(state.text).font(.subheadline).foregroundStyle(stale ? warn : .secondary).lineLimit(2).minimumScaleFactor(0.8)
                if let note = state.note { Text(note).font(.caption).foregroundStyle(warn).lineLimit(1) }
                if state.progress >= 0 { Bar(progress: state.progress).padding(.top, 4) }
            }
            Spacer(minLength: 0)
            if let chip = state.chip { Minutes(chip: chip, font: .title) }
        }
    }
}

private struct BusMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "bus.fill")
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(accent))
            .accessibilityHidden(true)
    }
}

/// The minutes to the stop (never drawn from old data: see `shown`).
private struct Minutes: View {
    let chip: String
    let font: Font

    var body: some View {
        Text(chip)
            .font(font.weight(.bold).monospacedDigit())
            .foregroundStyle(accent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct Bar: View {
    let progress: Int

    var body: some View {
        ProgressView(value: Double(min(max(progress, 0), 100)), total: 100)
            .tint(accent)
    }
}
