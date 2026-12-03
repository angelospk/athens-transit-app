import Foundation

struct StopEntry: Equatable, Sendable {
    let id: String
    let name: String
    let lat: Double
    let lon: Double
    /// The line ids that serve the stop, sorted (from `l`); empty when unknown.
    var lines: [String] = []
    /// The way the buses leave it (from `d`): up to two termini, «ΑΒΕΡΩΦ · ΖΩΓΡΑΦΟΥ»; empty when unknown.
    var toward: String = ""
}

/// A city's index: the stops (index order) and each line's routes as ordered stop ids.
struct StopIndexData: Equatable, Sendable {
    let stops: [StopEntry]
    let variants: [LineVariant]

    var byLine: [String: [LineVariant]] { Dictionary(grouping: variants, by: \.line) }
}

struct NearbyStop: Equatable, Sendable {
    let stop: StopEntry
    let meters: Double
}

/// `trips.json` is `{"v":..., "s":[[name,lat,lon,id],...], "l":{line:{variant:[index into s,...]}},
/// "d":{"n":[terminus names],"s":[[bearing, name index...] per stop],"h":{line:{variant:name index}}}}`.
/// The watch keeps `s` with, per stop, the sorted lines and the direction, and each variant as stop ids.
enum StopIndexParser {
    static let maxDownloadBytes = 4 * 1024 * 1024
    static let maxStops = 30_000
    /// The compact cache format; a file in another format is ignored and rebuilt.
    static let compactFormat = 3
    static let maxVariantStops = 400

    /// Reads `s` and `l` from the full `trips.json`. A malformed `l` only means no lines.
    static func parseTrips(_ data: Data) -> [StopEntry]? { parseIndex(data)?.stops }

    /// Reads `s`, `l` and `d`. A malformed `l` or `d` only means no lines, routes or directions.
    static func parseIndex(_ data: Data) -> StopIndexData? {
        guard data.count <= maxDownloadBytes,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let s = obj["s"] as? [Any] else { return nil }
        let count = min(s.count, maxStops)
        let lines = linesByStop(obj["l"], stopCount: count)
        let d = obj["d"] as? [String: Any]
        let names = (d?["n"] as? [Any])?.map { ($0 as? String) ?? "" } ?? []
        var toward: [Int: String] = [:]
        if let per = d?["s"] as? [Any] {
            for (i, e) in per.prefix(count).enumerated() {
                guard let arr = e as? [Any], arr.count > 1 else { continue }
                var t: [String] = []
                for x in arr.dropFirst() {
                    guard let k = int(x), k < names.count else { continue }
                    let n = caps(clean(names[k], max: 40))
                    if !n.isEmpty && !t.contains(n) && t.count < 2 { t.append(n) }
                }
                if !t.isEmpty { toward[i] = t.joined(separator: " · ") }
            }
        }
        guard let stops = entries(from: s, lines: lines, toward: toward) else { return nil }
        // Index → id for the rows that are valid stops.
        var ids: [Int: String] = [:]
        for (i, row) in s.prefix(count).enumerated() { if let id = validId(row) { ids[i] = id } }
        let heads = d?["h"] as? [String: Any]
        var variants: [LineVariant] = []
        for (line, vs) in (obj["l"] as? [String: Any]) ?? [:] {
            guard Validation.isLine(line), let vs = vs as? [String: Any] else { continue }
            for (v, idx) in vs {
                guard Validation.isStopId(v), let idx = idx as? [Any] else { continue }
                let stopIds = Array(idx.compactMap { int($0).flatMap { ids[$0] } }.prefix(maxVariantStops))
                guard stopIds.count >= 2 else { continue }
                let h = ((heads?[line] as? [String: Any])?[v]).flatMap(int).flatMap { $0 < names.count ? names[$0] : nil } ?? ""
                variants.append(LineVariant(line: line, id: v, headsign: caps(clean(h, max: 80)), stops: stopIds))
            }
        }
        variants.sort { ($0.line, $0.id) < ($1.line, $1.id) }
        return StopIndexData(stops: stops, variants: variants)
    }

    /// A non-negative whole JSON number (not a boolean).
    private static func int(_ x: Any) -> Int? {
        guard let n = x as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let k = n.intValue
        return k >= 0 && Double(k) == n.doubleValue ? k : nil
    }

    private static func clean(_ s: String, max: Int) -> String {
        String(s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines).prefix(max))
    }

    private static let bare: [Character: Character] = ["Ά": "Α", "Έ": "Ε", "Ή": "Η", "Ί": "Ι", "Ϊ": "Ι", "Ό": "Ο", "Ύ": "Υ", "Ϋ": "Υ", "Ώ": "Ω"]

    /// Capitals without accents, as OASA writes names (as the phone's `towardOf`).
    static func caps(_ s: String) -> String { String(s.uppercased().map { bare[$0] ?? $0 }) }

    private static func validId(_ row: Any) -> String? {
        guard let r = row as? [Any], r.count >= 4 else { return nil }
        let id: String
        if let sid = r[3] as? String { id = sid } else if let nid = r[3] as? NSNumber { id = nid.stringValue } else { return nil }
        return Validation.isStopId(id) ? id : nil
    }

    /// stop index → sorted line ids.
    static func linesByStop(_ l: Any?, stopCount: Int) -> [Int: [String]] {
        guard let byLine = l as? [String: Any] else { return [:] }
        var sets: [Int: Set<String>] = [:]
        for (line, variants) in byLine {
            guard Validation.isLine(line), let v = variants as? [String: Any] else { continue }
            for (_, stops) in v {
                guard let idx = stops as? [Any] else { continue }
                for i in idx {
                    guard let n = i as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { continue }
                    let k = n.intValue
                    if k >= 0 && k < stopCount && Double(k) == n.doubleValue { sets[k, default: []].insert(line) }
                }
            }
        }
        return sets.mapValues(sortLines)
    }

    /// Natural order: 1, 2, 11, 040, Α7, Β2…
    static func sortLines(_ lines: Set<String>) -> [String] {
        lines.sorted { $0.compare($1, options: [.numeric, .caseInsensitive]) == .orderedAscending }
    }

    /// The compact local file: `{"f":3,"s":[[name,lat,lon,id,[lines],toward],...],"v":[[line,variant,headsign,[ids]],...]}`.
    static func encodeCompact(_ index: StopIndexData) -> Data? {
        let rows: [[Any]] = index.stops.map { [$0.name, $0.lat, $0.lon, $0.id, $0.lines, $0.toward] }
        let vs: [[Any]] = index.variants.map { [$0.line, $0.id, $0.headsign, $0.stops] }
        return try? JSONSerialization.data(withJSONObject: ["f": compactFormat, "s": rows, "v": vs] as [String: Any])
    }

    /// nil for a file in an older format (it is then downloaded again).
    static func decodeCompact(_ data: Data) -> StopIndexData? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (obj["f"] as? Int) == compactFormat,
              let s = obj["s"] as? [Any] else { return nil }
        var lines: [Int: [String]] = [:]
        var toward: [Int: String] = [:]
        for (i, row) in s.prefix(maxStops).enumerated() {
            if let r = row as? [Any], r.count >= 5, let ls = r[4] as? [String] {
                let ok = ls.filter(Validation.isLine)
                if !ok.isEmpty { lines[i] = ok }
            }
            if let r = row as? [Any], r.count >= 6, let t = r[5] as? String, !t.isEmpty { toward[i] = String(t.prefix(90)) }
        }
        guard let stops = entries(from: s, lines: lines, toward: toward) else { return nil }
        var variants: [LineVariant] = []
        for row in (obj["v"] as? [Any]) ?? [] {
            guard let r = row as? [Any], r.count >= 4, let line = r[0] as? String, let id = r[1] as? String,
                  Validation.isLine(line), Validation.isStopId(id), let ids = r[3] as? [String] else { continue }
            let ok = Array(ids.filter(Validation.isStopId).prefix(maxVariantStops))
            guard ok.count >= 2 else { continue }
            variants.append(LineVariant(line: line, id: id, headsign: String(((r[2] as? String) ?? "").prefix(80)), stops: ok))
        }
        return StopIndexData(stops: stops, variants: variants)
    }

    private static func entries(from s: [Any], lines: [Int: [String]], toward: [Int: String] = [:]) -> [StopEntry]? {
        var out: [StopEntry] = []
        out.reserveCapacity(min(s.count, maxStops))
        for (i, row) in s.prefix(maxStops).enumerated() {
            guard let r = row as? [Any], r.count >= 4,
                  let name = r[0] as? String,
                  let lat = (r[1] as? NSNumber)?.doubleValue,
                  let lon = (r[2] as? NSNumber)?.doubleValue,
                  lat.isFinite, lon.isFinite, abs(lat) <= 90, abs(lon) <= 180 else { continue }
            // The id goes into a URL path: only valid ids are kept.
            let id: String
            if let sid = r[3] as? String { id = sid } else if let nid = r[3] as? NSNumber { id = nid.stringValue } else { continue }
            guard Validation.isStopId(id) else { continue }
            out.append(StopEntry(id: id, name: String(name.prefix(80)), lat: lat, lon: lon, lines: lines[i] ?? [], toward: toward[i] ?? ""))
        }
        return out.isEmpty ? nil : out
    }
}

enum NearestStops {
    static let earthRadius = 6_371_000.0

    static func haversine(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = Double.pi / 180
        let dLat = (lat2 - lat1) * r
        let dLon = (lon2 - lon1) * r
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * r) * cos(lat2 * r) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(a)))
    }

    /// The `limit` nearest stops within `maxMeters`, nearest first.
    static func nearest(_ stops: [StopEntry], lat: Double, lon: Double, limit: Int = 5, maxMeters: Double = 1000) -> [NearbyStop] {
        var found: [NearbyStop] = []
        for s in stops {
            let d = haversine(lat1: lat, lon1: lon, lat2: s.lat, lon2: s.lon)
            if d <= maxMeters { found.append(NearbyStop(stop: s, meters: d)) }
        }
        found.sort { $0.meters < $1.meters }
        return Array(found.prefix(limit))
    }
}
