import SwiftUI

/// A line's stops in order, one direction at a time («→ ΣΥΝΤΑΓΜΑ»), from the local index; the stop it was opened
/// from is marked and brought to the middle. Buses heading to each stop come from `GET {api}/v1/lines/{line}`,
/// only while the screen is on and visible, at the server's `next_update_at` (30…120 s). A stop opens its arrivals.
@MainActor
final class LineModel: ObservableObject {
    let route: LineRoute
    @Published private(set) var index: StopIndexData?
    @Published private(set) var failed = false
    @Published private(set) var dirs: [LineDirection] = []
    @Published private(set) var live: LineLive?
    @Published var pick = 0
    private var failures = 0

    init(route: LineRoute) {
        self.route = route
    }

    func load() async {
        guard index == nil else { return }
        guard let ix = await StopIndexStore.shared.index(for: route.city) else {
            failed = true
            return
        }
        let byId = Dictionary(ix.stops.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let d = LineDirections.forScreen(ix.byLine[route.line] ?? [], stop: { byId[$0] }, from: route.from)
        index = ix
        dirs = d
        pick = d.firstIndex { route.from != nil && $0.stops.contains(route.from!) } ?? 0
    }

    /// Fetches the buses; returns the seconds to wait before the next request.
    func refresh() async -> Int {
        let got = await LineClient.shared.fetch(city: route.city, line: route.line)
        if let got {
            live = got
            failures = 0
        } else {
            failures += 1
        }
        return LineLiveDecoder.delay(got, failures: failures, now: Int(Date().timeIntervalSince1970))
    }
}

struct LineView: View {
    @StateObject private var vm: LineModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    init(route: LineRoute) {
        _vm = StateObject(wrappedValue: LineModel(route: route))
    }

    var body: some View {
        let title = L.f("search.line", vm.route.line)
        Group {
            if let dir = vm.dirs.indices.contains(vm.pick) ? vm.dirs[vm.pick] : nil, let ix = vm.index {
                stops(dir, ix)
            } else if vm.failed || vm.index != nil {
                Text(L.t(vm.failed ? "stop.nodata" : "line.none"))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(title)
        .task { await vm.load() }
        .task(id: scenePhase == .active && !isLuminanceReduced && !vm.dirs.isEmpty) {
            guard scenePhase == .active && !isLuminanceReduced && !vm.dirs.isEmpty else { return }
            while !Task.isCancelled {
                let wait = await vm.refresh()
                try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
            }
        }
    }

    private func stops(_ dir: LineDirection, _ ix: StopIndexData) -> some View {
        let names = Dictionary(ix.stops.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let buses = vm.live.map { LineLiveDecoder.busesAt($0, dir) } ?? [:]
        return ScrollViewReader { proxy in
            List {
                Section {
                    Text(L.f("toward", dir.to))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .listRowBackground(Color.clear)
                    if vm.dirs.count > 1 {
                        Button {
                            vm.pick = (vm.pick + 1) % vm.dirs.count
                        } label: {
                            Label(L.t("line.other"), systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
                ForEach(Array(dir.stops.enumerated()), id: \.offset) { i, id in
                    let here = id == vm.route.from
                    let n = buses[id] ?? 0
                    let name = names[id].flatMap { $0.isEmpty ? nil : $0 } ?? id
                    NavigationLink(value: Screen.stop(StopRoute(city: vm.route.city, id: id, name: name, lines: []))) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if n > 0 { Image(systemName: "bus.fill").foregroundStyle(.tint) }
                                Text("\(i + 1). \(name)")
                                    .font(here ? .headline : .body)
                                    .lineLimit(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            let second = [here ? L.t("line.here") : "",
                                          n == 1 ? L.t("line.bus") : (n > 1 ? L.f("line.buses", "\(n)") : "")]
                                .filter { !$0.isEmpty }.joined(separator: " · ")
                            if !second.isEmpty {
                                Text(second).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listItemTint(here ? Color.accentColor : nil)
                    .id(i)
                }
            }
            .onAppear {
                if let from = vm.route.from, let i = dir.stops.firstIndex(of: from) { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }
}
