import SwiftUI
import WidgetKit

/// Asks the complication to rebuild when the app has fresh arrivals for the first favourite
/// (at most every 5 min; reloads from the foreground app do not use the complication's budget).
@MainActor
enum ComplicationReloader {
    private static var last = Date.distantPast

    static func fetched(city: City, stopId: String) {
        let m = SharedStore.shared.mergedFavs()
        guard m.city == city, m.entries.first?.fav.id == stopId,
              -last.timeIntervalSinceNow > 300 else { return }
        last = Date()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

@MainActor
final class StopModel: ObservableObject {
    let route: StopRoute
    @Published private(set) var data: StopArrivals?
    @Published private(set) var lastFailed = false
    @Published private(set) var loading = true
    /// Changes on every refresh, so the minutes re-render even when the data did not change.
    @Published private(set) var tick = 0
    /// The stop's lines from the local index, each with where it goes from here («ΣΥΝΤΑΓΜΑ»).
    @Published private(set) var lines: [(line: String, toward: String)] = []
    @Published private(set) var indexName = ""

    /// Reads the stop's lines and directions from the local stop index (downloads it on first use).
    func loadLines() async {
        guard lines.isEmpty, let index = await StopIndexStore.shared.index(for: route.city),
              let stop = index.stops.first(where: { $0.id == route.id }) else { return }
        indexName = stop.name
        let id = route.id
        lines = await Task.detached(priority: .userInitiated) {
            let byId = Dictionary(index.stops.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let byLine = index.byLine
            return stop.lines.map { l in
                let dirs = LineDirections.forScreen(byLine[l] ?? [], stop: { byId[$0] }, from: id).filter { $0.stops.contains(id) }
                return (line: l, toward: dirs.map(\.to).joined(separator: " · "))
            }
        }.value
    }

    init(route: StopRoute) {
        self.route = route
        data = SharedStore.shared.arrivals(city: route.city, stopId: route.id)
    }

    func refresh() async {
        let r = await StopClient.shared.fetch(city: route.city, stopId: route.id)
        switch r {
        case .success(let a):
            data = a
            lastFailed = false
            ComplicationReloader.fetched(city: route.city, stopId: route.id)
        case .failure(.backingOff):
            break
        case .failure(.badData):
            data = nil
            lastFailed = true
        case .failure(.network):
            lastFailed = true
        }
        loading = false
        tick += 1
    }
}

struct StopView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var vm: StopModel

    init(route: StopRoute) {
        _vm = StateObject(wrappedValue: StopModel(route: route))
    }

    var body: some View {
        let now = Int(Date().timeIntervalSince1970)
        let fresh = FreshnessRule.freshness(fetchedAt: vm.data?.fetchedAt, lastRequestFailed: vm.lastFailed, now: now)
        let rows = fresh == .none ? [] : ArrivalFormat.next(vm.data?.arrivals ?? [], lines: [], now: now, count: 8)
        let name = !vm.route.name.isEmpty ? vm.route.name : (vm.data?.name ?? (vm.indexName.isEmpty ? vm.route.id : vm.indexName))
        let fav = model.favState(city: vm.route.city, id: vm.route.id)
        // Without the index (yet): the lines of the arrivals.
        let lines = !vm.lines.isEmpty ? vm.lines
            : StopIndexParser.sortLines(Set((vm.data?.arrivals ?? []).map(\.line))).map { (line: $0, toward: "") }

        List {
            Section {
                if fresh == .none {
                    Text(vm.loading && !vm.lastFailed ? L.t("stop.loading") : L.t("stop.nodata"))
                        .foregroundStyle(.secondary)
                } else if rows.isEmpty {
                    Text(L.t("stop.nobuses"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, a in
                        NavigationLink(value: Screen.line(LineRoute(city: vm.route.city, line: a.line, from: vm.route.id))) {
                            ArrivalRow(arrival: a, now: now)
                                .opacity(fresh == .offline ? 0.5 : 1)
                        }
                    }
                }
            } footer: {
                if let t = vm.data?.fetchedAt, fresh != .none {
                    Text(fresh == .offline ? L.f("stop.offline", L.time(t)) : L.f("stop.updated", L.time(t)))
                        .font(.footnote)
                }
            }
            Section {
                Button {
                    model.toggleFav(StopRoute(city: vm.route.city, id: vm.route.id, name: name == vm.route.id ? "" : name, lines: []))
                } label: {
                    Label(L.t(Self.favKey(fav)), systemImage: fav == .watch || fav == .phone ? "star.fill" : "star")
                }
                .disabled(fav == .phone || fav == .full)
            }
            if !lines.isEmpty {
                Section(L.t("stop.lines")) {
                    ForEach(lines, id: \.line) { l in
                        NavigationLink(value: Screen.line(LineRoute(city: vm.route.city, line: l.line, from: vm.route.id))) {
                            VStack(alignment: .leading, spacing: 2) {
                                LineBadge(line: l.line).fixedSize()
                                if !l.toward.isEmpty {
                                    Text(L.f("toward", l.toward))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(name)
        .liveRefresh(every: 30) { await vm.refresh() }
        .task { await vm.loadLines() }
    }

    private static func favKey(_ f: FavState) -> String {
        switch f {
        case .none: return "fav.add"
        case .watch: return "fav.remove"
        case .phone: return "fav.phone"
        case .full: return "fav.full"
        }
    }
}

struct ArrivalRow: View {
    let arrival: Arrival
    let now: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    /// From xxLarge up the minutes would squeeze the headsign: stack the row instead.
    private var stacked: Bool { typeSize >= .xxLarge }

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 2) {
                    // Badge, minutes and delay keep their size; the delay drops to its own line if they don't fit.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            badge
                            Spacer(minLength: 2)
                            minutes.fixedSize()
                            DelayBadge(delay: arrival.delay).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                badge
                                Spacer(minLength: 2)
                                minutes.fixedSize()
                            }
                            DelayBadge(delay: arrival.delay).fixedSize()
                        }
                    }
                    headsign
                }
            } else {
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        badge
                        headsign
                    }
                    Spacer(minLength: 2)
                    VStack(alignment: .trailing, spacing: 1) {
                        minutes
                        DelayBadge(delay: arrival.delay)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var badge: some View {
        LineBadge(line: arrival.line).fixedSize().layoutPriority(2)
    }

    private var minutes: some View {
        Text(ArrivalFormat.minutesText(at: arrival.at, now: now, nowWord: L.t("time.now")))
            .font(.title3.weight(.semibold).monospacedDigit())
            .foregroundStyle(arrival.live ? .primary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .layoutPriority(1)
    }

    @ViewBuilder
    private var headsign: some View {
        if !arrival.headsign.isEmpty {
            Text(arrival.headsign)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
