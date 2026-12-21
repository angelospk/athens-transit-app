import Foundation

// Foundation only. Lines on the watch: a line's routes as ordered stop ids (from trips.json `l`), its
// directions, and its buses now (`GET {api}/v1/lines/{line}`). Same rules as Wear OS (`core/Lines.kt`).

/// One route of a line (trips.json `l[line][variant]`): its stops in order, as stop ids.
struct LineVariant: Equatable, Sendable {
    let line: String
    let id: String
    let headsign: String
    let stops: [String]
}

/// One way a line runs («→ ΣΥΝΤΑΓΜΑ»): the variants that end at (or near) the same terminus.
struct LineDirection: Equatable, Sendable {
    let to: String
    let variants: [String]
    let stops: [String]
}

/// A line's directions as on the phone and the web (`lib/core/directions.dart`): variants grouped by their
/// last stop, not by headsign. With more than two ends, the end with the fewest variants joins the nearest end
/// within 1 km, until two are left.
enum LineDirections {
    static let joinMeters = 1000.0

    /// The web's order: integer keys first, ascending, then the rest.
    static func jsOrder(_ variants: [LineVariant]) -> [LineVariant] {
        func intKey(_ s: String) -> Int? {
            guard !s.isEmpty, s.count <= 10, s.allSatisfy(\.isASCII), s.allSatisfy(\.isNumber),
                  s == "0" || !s.hasPrefix("0") else { return nil }
            return Int(s)
        }
        let ints = variants.filter { intKey($0.id) != nil }.sorted { intKey($0.id)! < intKey($1.id)! }
        return ints + variants.filter { intKey($0.id) == nil }
    }

    /// Each direction's `stops` is its longest variant, or, with `through`, the longest that serves that stop;
    /// a direction that never serves `through` is left out.
    static func of(_ variants: [LineVariant], stop: (String) -> StopEntry?, through: String? = nil) -> [LineDirection] {
        let ordered = jsOrder(variants)
        var byId: [String: LineVariant] = [:]
        for v in ordered where byId[v.id] == nil { byId[v.id] = v }
        var keys: [String] = [] // last stop ids, in order of first appearance
        var groups: [String: [String]] = [:]
        for v in ordered {
            guard let last = v.stops.last else { continue }
            if groups[last] == nil { keys.append(last) }
            groups[last, default: []].append(v.id)
        }
        while keys.count > 2 {
            let bySize = keys.enumerated().sorted {
                let a = groups[$0.element]!.count, b = groups[$1.element]!.count
                return a != b ? a < b : $0.offset < $1.offset
            }.map(\.element)
            var best: (String, String, Double)?
            for a in bySize {
                guard let pa = stop(a) else { continue }
                for b in keys where b != a {
                    guard let pb = stop(b) else { continue }
                    let d = NearestStops.haversine(lat1: pa.lat, lon1: pa.lon, lat2: pb.lat, lon2: pb.lon)
                    if d <= joinMeters && (best == nil || d < best!.2) { best = (a, b, d) }
                }
                if best != nil { break }
            }
            guard let (from, into, _) = best else { break }
            groups[into]! += groups[from]!
            groups[from] = nil
            keys.removeAll { $0 == from }
        }
        let all = keys.map { last -> (name: String, ids: [String], headsign: String) in
            let n = stop(last)?.name ?? ""
            return (n.isEmpty ? last : n, groups[last]!, byId[groups[last]![0]]!.headsign)
        }
        var out: [LineDirection] = []
        for (i, g) in all.enumerated() {
            let pool = g.ids.compactMap { byId[$0] }.filter { through == nil || $0.stops.contains(through!) }
            guard var main = pool.first else { continue }
            for v in pool.dropFirst() where v.stops.count > main.stops.count { main = v }
            // Loops in both directions can end at stops with the same name: tell them apart.
            let twin = !g.headsign.isEmpty && all.enumerated().contains { $0.offset != i && $0.element.name == g.name }
            out.append(LineDirection(to: twin ? "\(g.name) (\(g.headsign))" : g.name, variants: g.ids, stops: main.stops))
        }
        return out
    }

    /// The line's directions; when opened from a stop, each is the route through that stop, if it has one.
    static func forScreen(_ variants: [LineVariant], stop: (String) -> StopEntry?, from: String?) -> [LineDirection] {
        let all = of(variants, stop: stop)
        guard let from else { return all }
        let via = of(variants, stop: stop, through: from)
        return all.map { d in via.first { $0.variants == d.variants } ?? d }
    }
}

/// A bus of a line now: the variant it runs and the stop it heads to.
struct LineBus: Equatable, Sendable {
    let variant: String?
    let nextStop: String?
    let atTerminus: Bool
}

struct LineLive: Equatable, Sendable {
    let buses: [LineBus]
    let nextUpdate: Int?
}

enum LineLiveDecoder {
    static let maxBodyBytes = 256 * 1024
    static let maxBuses = 200

    /// Decodes the per-line JSON; nil for a malformed body. Every field is optional.
    static func decode(_ data: Data) -> LineLive? {
        guard data.count <= maxBodyBytes,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard let arr = root["vehicles"] as? [Any] else { return LineLive(buses: [], nextUpdate: nil) }
        func id(_ x: Any?) -> String? {
            let s: String?
            if let str = x as? String { s = str } else if let n = x as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                                                          n.doubleValue == n.doubleValue.rounded() { s = n.stringValue } else { s = nil }
            return s.flatMap { Validation.isStopId($0) ? $0 : nil }
        }
        let buses = arr.prefix(maxBuses).compactMap { v -> LineBus? in
            guard let o = v as? [String: Any] else { return nil }
            return LineBus(variant: id(o["variant"]), nextStop: id(o["next_stop_id"]), atTerminus: (o["at_terminus"] as? Bool) == true)
        }
        let next = (root["next_update_at"] as? NSNumber).map(\.intValue).flatMap { $0 > 0 ? $0 : nil }
        return LineLive(buses: buses, nextUpdate: next)
    }

    /// How many buses of `dir` head to each of its stops (see Wear's `LineLiveFormat.busesAt`).
    static func busesAt(_ live: LineLive, _ dir: LineDirection) -> [String: Int] {
        let onDir = Set(dir.stops)
        let variants = Set(dir.variants)
        var out: [String: Int] = [:]
        for b in live.buses {
            if let v = b.variant, !variants.contains(v) { continue }
            let stop: String
            if let n = b.nextStop, onDir.contains(n) {
                stop = n
            } else if b.atTerminus, b.variant != nil, let first = dir.stops.first {
                stop = first
            } else {
                continue
            }
            out[stop, default: 0] += 1
        }
        return out
    }

    /// Seconds until the next request: the server's `next_update_at` within 30…120 s, or the back-off.
    static func delay(_ live: LineLive?, failures: Int, now: Int) -> Int {
        guard let live else { return [30, 60, 120][min(max(failures - 1, 0), 2)] }
        return min(max((live.nextUpdate ?? 0) - now, 30), 120)
    }
}

/// `GET {api}/v1/lines/{line}`, only while a line screen is visible; an answer younger than 30 s is reused.
actor LineClient {
    static let shared = LineClient()
    private let session = Net.makeSession()
    private var memory: [String: (LineLive, Int)] = [:]

    func fetch(city: City, line: String) async -> LineLive? {
        guard Validation.isLine(line), let url = city.lineURL(line) else { return nil }
        let key = "\(city.rawValue)/\(line)"
        let now = Int(Date().timeIntervalSince1970)
        if let (live, at) = memory[key], at <= now, now - at < 30 { return live }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await Net.get(req, session: session, cap: LineLiveDecoder.maxBodyBytes),
              let live = LineLiveDecoder.decode(data) else { return nil }
        memory[key] = (live, now)
        return live
    }
}
