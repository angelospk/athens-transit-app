import SwiftUI
import WidgetKit

@main
struct StaseisWatchApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(model)
                .onAppear { model.start() }
                .onOpenURL { model.open($0) }
        }
    }
}

/// Where a stop screen points: the city is an enum and the id is validated.
struct StopRoute: Hashable {
    let city: City
    let id: String
    let name: String
    let lines: [String]
}

/// A line screen: the line, and the stop it was opened from (marked, brought to the middle).
struct LineRoute: Hashable {
    let city: City
    let line: String
    let from: String?
}

enum Screen: Hashable {
    case favourites
    case search
    case nearby
    case city
    case stop(StopRoute)
    case line(LineRoute)
}

/// The favourite button on a stop: not a favourite, added on the watch, from the phone (fixed), or full.
enum FavState { case none, watch, phone, full }

@MainActor
final class AppModel: ObservableObject {
    /// The phone's favourites (synced), the watch's own, and the watch's city (see `CityChoice`).
    @Published private(set) var favs: FavsPayload?
    @Published private(set) var ownFavs: [City: [Fav]] = [:]
    @Published private(set) var city: City = .athens
    @Published private(set) var activeTrip: ActiveTrip?
    @Published var path: [Screen] = []

    /// The favourites shown: the phone's for the city first, then the watch's own.
    var merged: [FavEntry] { FavMerge.merge(phone: favs, watch: ownFavs[city] ?? [], city: city) }

    /// A stop screen is on top: list refreshes underneath pause.
    var isStopOpen: Bool {
        if case .stop = path.last { return true }
        return false
    }

    private let store = SharedStore.shared
    private lazy var link = PhoneLink { [weak self] payload in
        Task { @MainActor in self?.apply(payload) }
    } onTrip: { [weak self] trip in
        Task { @MainActor in self?.activeTrip = trip }
    }
    private var started = false

    init() {
        reload()
    }

    private func reload() {
        favs = store.favs
        ownFavs = store.ownFavs
        city = store.city
    }

    func favState(city c: City, id: String) -> FavState {
        let entries = FavMerge.merge(phone: favs, watch: ownFavs[c] ?? [], city: c)
        if let e = entries.first(where: { $0.fav.id == id }) { return e.fromPhone ? .phone : .watch }
        return (ownFavs[c]?.count ?? 0) >= FavMerge.maxWatch ? .full : .none
    }

    func toggleFav(_ r: StopRoute) {
        switch favState(city: r.city, id: r.id) {
        case .none: store.addOwnFav(Fav(id: r.id, name: r.name.isEmpty ? r.id : r.name, lines: []), city: r.city)
        case .watch: store.removeOwnFav(r.id, city: r.city)
        case .phone, .full: return
        }
        reload()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func setCity(_ c: City) {
        guard c != city else { return }
        store.manualCity = c
        reload()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Only the city of a Nearby fix is kept, never the position.
    func noteFix(_ c: City) {
        guard store.lastFixCity != c else { return }
        store.lastFixCity = c
        let before = city
        reload()
        if city != before { WidgetCenter.shared.reloadAllTimelines() }
    }

    func start() {
        guard !started else { return }
        started = true
        link.activate()
        #if DEBUG
        demo()
        #endif
    }

    #if DEBUG
    /// Debug builds only, for simulator screenshots without a paired phone:
    /// `-demoFavs '<payload json>'` (validated like the phone's) and
    /// `-demoScreen favourites|nearby|stop:<city>:<id>`.
    private func demo() {
        // Read the raw arguments: UserDefaults would parse a JSON value as an old-style plist.
        let args = ProcessInfo.processInfo.arguments
        func arg(_ name: String) -> String? {
            guard let i = args.firstIndex(of: "-\(name)"), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if let json = arg("demoFavs"), let p = FavsPayloadValidator.validate(json) {
            store.saveFavs(p)
            reload()
        }
        switch arg("demoScreen")?.split(separator: ":").map(String.init) {
        case ["favourites"]?: path = [.favourites]
        case ["nearby"]?: path = [.nearby]
        case ["search"]?: path = [.search]
        case let parts? where parts.count == 3 && parts[0] == "stop":
            if let url = DeepLink.stop(city: City(rawValue: parts[1]) ?? .athens, id: parts[2]) { open(url) }
        default: break
        }
    }
    #endif

    private func apply(_ payload: FavsPayload) {
        reload()
    }

    /// `staseiswatch://stop?city=athens&id=340098` from the complication.
    func open(_ url: URL) {
        guard url.scheme == DeepLink.scheme, url.host == "stop",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let city = items.first(where: { $0.name == "city" })?.value.flatMap(City.init(rawValue:)),
              let id = items.first(where: { $0.name == "id" })?.value, Validation.isStopId(id) else { return }
        let fav = FavMerge.merge(phone: favs, watch: ownFavs[city] ?? [], city: city).first { $0.fav.id == id }?.fav
        path = [.favourites, .stop(StopRoute(city: city, id: id, name: fav?.name ?? "", lines: fav?.lines ?? []))]
    }
}
