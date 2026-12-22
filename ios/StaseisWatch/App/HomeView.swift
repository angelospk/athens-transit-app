import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack(path: $model.path) {
            List {
                if let trip = model.activeTrip {
                    NavigationLink {
                        ActiveTripView(trip: trip)
                    } label: {
                        Label(trip.offline || trip.estimated ? "Εκτίμηση διαδρομής" : "Ενεργή διαδρομή", systemImage: "map")
                    }
                }
                NavigationLink(value: Screen.favourites) {
                    Label(L.t("home.favourites"), systemImage: "star.fill")
                }
                NavigationLink(value: Screen.search) {
                    Label(L.t("home.search"), systemImage: "magnifyingglass")
                }
                NavigationLink(value: Screen.nearby) {
                    Label(L.t("home.nearby"), systemImage: "location.fill")
                }
                NavigationLink(value: Screen.city) {
                    Text("\(L.t("home.city")) · \(L.cityName(model.city))")
                        .foregroundStyle(.secondary)
                }
            }
            // At accessibility sizes the icons would squeeze «Αγαπημένα» into a hyphenated break.
            .labelStyle(HomeLabelStyle(iconless: typeSize.isAccessibilitySize))
            .navigationTitle(L.t("app.title"))
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .favourites: FavouritesView()
                case .search: SearchView()
                case .nearby: NearbyView()
                case .city: CityView()
                case .stop(let route): StopView(route: route)
                case .line(let route): LineView(route: route)
                }
            }
        }
    }
}

private struct ActiveTripView: View {
    let trip: ActiveTrip
    var body: some View {
        let points = trip.polyline.filter { $0.count == 2 && $0[0].isFinite && $0[1].isFinite }
        VStack(alignment: .leading, spacing: 10) {
            Text(trip.offline || trip.estimated ? "εκτίμηση · offline" : "live").foregroundStyle(trip.offline ? .orange : .secondary)
            Text("\(trip.legs.count) σκέλη · \(points.count) σημεία").font(.caption)
            Canvas { context, size in
                guard points.count > 1,
                      let minLat = points.map({ $0[0] }).min(),
                      let maxLat = points.map({ $0[0] }).max(),
                      let minLon = points.map({ $0[1] }).min(),
                      let maxLon = points.map({ $0[1] }).max() else { return }
                let latSpan = max(maxLat - minLat, 0.00001)
                let lonSpan = max(maxLon - minLon, 0.00001)
                var path = Path()
                for (i, p) in points.enumerated() {
                    let x = (p[1] - minLon) / lonSpan * size.width
                    let y = (maxLat - p[0]) / latSpan * size.height
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(path, with: .color(.blue), lineWidth: 3)
            }.frame(height: 130).background(.gray.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 8))
        }.padding().navigationTitle("Διαδρομή")
    }
}

/// Every city; the current one is checked. Picking one goes back.
struct CityView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(City.allCases, id: \.self) { c in
            Button {
                model.setCity(c)
                dismiss()
            } label: {
                HStack {
                    Text(L.cityName(c))
                    Spacer()
                    if c == model.city { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
            }
        }
        .navigationTitle(L.t("home.city"))
    }
}

/// True while the screen is on, not dimmed and not `paused`: refresh only then.
struct LiveRefresh: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    let every: UInt64
    let paused: Bool
    let action: @MainActor () async -> Void

    func body(content: Content) -> some View {
        let live = scenePhase == .active && !isLuminanceReduced && !paused
        content.task(id: live) {
            guard live else { return }
            while !Task.isCancelled {
                await action()
                try? await Task.sleep(nanoseconds: every * 1_000_000_000)
            }
        }
    }
}

extension View {
    func liveRefresh(every seconds: UInt64, paused: Bool = false,
                     _ action: @escaping @MainActor () async -> Void) -> some View {
        modifier(LiveRefresh(every: seconds, paused: paused, action: action))
    }
}

struct HomeLabelStyle: LabelStyle {
    let iconless: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconless {
            configuration.title
        } else {
            Label(configuration)
        }
    }
}
