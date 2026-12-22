import Foundation

/// A phone-synced trip. It contains enough geometry and timestamps for the watch
/// to keep showing progress while it has no connection.
struct ActiveTrip: Codable, Equatable, Sendable {
    let v: Int
    let type: String
    let active: Bool?
    let city: String
    let legs: [[String: CodableValue]]
    let stops: [[String: CodableValue]]
    let polyline: [[Double]]
    let vehicle: String?
    let progress: Double?
    let now: Int?
    let estimated: Bool
    let offline: Bool

    var isCleared: Bool { active == false || legs.isEmpty }
}

enum CodableValue: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else { self = .string(try c.decode(String.self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self { case .string(let v): try c.encode(v); case .number(let v): try c.encode(v); case .bool(let v): try c.encode(v); case .null: try c.encodeNil() }
    }
}

enum ActiveTripValidator {
    static let maxBytes = 16_000
    static let maxPolylinePoints = 250

    static func validate(_ json: String) -> ActiveTrip? {
        guard json.utf8.count <= maxBytes,
              let data = json.data(using: .utf8),
              let p = try? JSONDecoder().decode(ActiveTrip.self, from: data),
              p.v == 1,
              p.type == "activeTrip",
              p.polyline.count <= maxPolylinePoints,
              p.polyline.allSatisfy({ $0.count == 2 && $0[0].isFinite && $0[1].isFinite }) else { return nil }
        if let progress = p.progress, !progress.isFinite { return nil }
        return p
    }
}
