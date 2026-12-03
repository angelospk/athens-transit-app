import SwiftUI

/// Search a stop by name (Greek, or Greeklish: «syntagma») or a line by number, in the local stop index of the
/// watch's city. Nothing leaves the watch. The text field opens the system input (dictation, Scribble, keyboard).
@MainActor
final class SearchModel: ObservableObject {
    enum State: Equatable {
        case empty
        case loading
        case noIndex
        case tooShort
        case results(lines: [String], stops: [StopEntry])
    }

    @Published private(set) var state: State = .empty
    private var task: Task<Void, Never>?

    func search(_ raw: String, city: City) {
        task?.cancel()
        let q = String(raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(40))
        guard !q.isEmpty else {
            state = .empty
            return
        }
        state = .loading
        task = Task {
            guard let index = await StopIndexStore.shared.index(for: city) else {
                if !Task.isCancelled { state = .noIndex }
                return
            }
            let r = await Task.detached(priority: .userInitiated) { () -> State in
                let lines = StopSearch.lineHits(Array(Set(index.variants.map(\.line))), q)
                let stops = StopSearch.stopHits(index.stops, q)
                if lines.isEmpty && stops.isEmpty && StopSearch.fold(q).count < 2 { return .tooShort }
                return .results(lines: lines, stops: stops)
            }.value
            if !Task.isCancelled { state = r }
        }
    }
}

struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var vm = SearchModel()
    @State private var query = ""

    var body: some View {
        List {
            TextField(L.t("search.hint"), text: $query)
                .textContentType(nil)
                .autocorrectionDisabled()
                .onSubmit { vm.search(query, city: model.city) }
            switch vm.state {
            case .empty:
                EmptyView()
            case .loading:
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            case .noIndex:
                note(L.t("nearby.indexFailed"))
                Button(L.t("action.retry")) { vm.search(query, city: model.city) }
            case .tooShort:
                note(L.t("search.short"))
            case .results(let lines, let stops):
                if lines.isEmpty && stops.isEmpty { note(L.t("search.none")) }
                ForEach(lines, id: \.self) { line in
                    NavigationLink(value: Screen.line(LineRoute(city: model.city, line: line, from: nil))) {
                        Label { Text(L.f("search.line", line)) } icon: { Image(systemName: "bus.fill") }
                    }
                }
                ForEach(stops, id: \.id) { s in
                    NavigationLink(value: Screen.stop(StopRoute(city: model.city, id: s.id, name: s.name, lines: []))) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name.isEmpty ? s.id : s.name)
                                .font(.headline)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                            let second = [s.toward.isEmpty ? "" : L.f("toward", s.toward), ArrivalFormat.linesText(s.lines)]
                                .filter { !$0.isEmpty }.joined(separator: " · ")
                            if !second.isEmpty {
                                Text(second)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(L.t("home.search"))
        .onChange(of: model.city) { _, c in vm.search(query, city: c) }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
    }
}
