import Foundation

// Foundation only. Favourites added on the watch, and the watch's city, for users with or without the phone
// app. Same rules as Wear OS (`core/Favs.kt`); written down in docs/WATCH.md.

/// A favourite as shown: `fromPhone` ones are managed on the phone and cannot be removed on the watch.
struct FavEntry: Equatable, Sendable {
    let fav: Fav
    let fromPhone: Bool
}

/// The merge rule: the phone's favourites for the city first, in the phone's order and with its line filter;
/// then the favourites added on the watch that the phone does not have. When the phone sends a stop that was
/// added on the watch, the phone's entry takes over (and the watch's copy is dropped, see `prune`).
enum FavMerge {
    /// At most this many favourites added on the watch, per city.
    static let maxWatch = 20

    static func merge(phone: FavsPayload?, watch: [Fav], city: City) -> [FavEntry] {
        let fromPhone = phone?.city == city ? phone?.favs ?? [] : []
        let ids = Set(fromPhone.map(\.id))
        return fromPhone.map { FavEntry(fav: $0, fromPhone: true) }
            + watch.filter { !ids.contains($0.id) }.map { FavEntry(fav: $0, fromPhone: false) }
    }

    /// Adds `f` at the end (no duplicate, at most `maxWatch`); unchanged when full or already there.
    static func add(_ watch: [Fav], _ f: Fav) -> [Fav] {
        watch.contains { $0.id == f.id } || watch.count >= maxWatch ? watch : watch + [f]
    }

    static func remove(_ watch: [Fav], _ id: String) -> [Fav] { watch.filter { $0.id != id } }

    /// Drops the watch's copies of stops the phone now sends for that city.
    static func prune(_ watch: [City: [Fav]], phone: FavsPayload) -> [City: [Fav]] {
        let ids = Set(phone.favs.map(\.id))
        var out = watch
        if let list = watch[phone.city] {
            let kept = list.filter { !ids.contains($0.id) }
            out[phone.city] = kept.isEmpty ? nil : kept
        }
        return out
    }
}

/// The watch's own favourites, per city: `{"v":1,"cities":{"athens":[{"id","name"}]}}`. Written only by the
/// watch, but still validated on read (same rules as the phone payload).
enum WatchFavsFormat {
    static func encode(_ m: [City: [Fav]]) -> Data? {
        var cities: [String: Any] = [:]
        for (c, list) in m where !list.isEmpty { cities[c.rawValue] = list.map { ["id": $0.id, "name": $0.name] } }
        return try? JSONSerialization.data(withJSONObject: ["v": 1, "cities": cities] as [String: Any], options: [.sortedKeys])
    }

    static func decode(_ data: Data?) -> [City: [Fav]] {
        guard let data, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (o["v"] as? NSNumber).map({ CFGetTypeID($0) != CFBooleanGetTypeID() && $0.intValue == 1 }) == true,
              let cities = o["cities"] as? [String: Any] else { return [:] }
        var out: [City: [Fav]] = [:]
        for c in City.allCases {
            guard let arr = cities[c.rawValue] as? [Any] else { continue }
            var list: [Fav] = []
            for e in arr {
                guard let f = e as? [String: Any], let id = f["id"] as? String, Validation.isStopId(id),
                      !list.contains(where: { $0.id == id }) else { continue }
                let raw = (f["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let name = String(String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }).prefix(80))
                list.append(Fav(id: id, name: name.isEmpty ? id : name, lines: []))
                if list.count >= FavMerge.maxWatch { break }
            }
            if !list.isEmpty { out[c] = list }
        }
        return out
    }
}

/// The city picked on the watch, else the city of the phone's favourites, else the city of the last Nearby
/// fix, else Athens.
enum CityChoice {
    static func pick(manual: City?, phone: City?, lastFix: City?) -> City { manual ?? phone ?? lastFix ?? .athens }
}
