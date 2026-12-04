import Foundation

// Foundation only: compiled into the watch app, the widget extension and the macOS test harness.

/// A lat/lon box (degrees).
struct GeoBox: Sendable, Equatable {
    let south: Double
    let west: Double
    let north: Double
    let east: Double

    func contains(lat: Double, lon: Double) -> Bool {
        lat >= south && lat <= north && lon >= west && lon <= east
    }
}

/// The cities the watch knows: Athens, Thessaloniki and the citybus.gr cities. An enum, never a URL: the hosts
/// are hardcoded here (HTTPS only). The cases and `spec` are generated from the phone's list
/// (lib/core/city.dart) by tool/gen_watch_cities.dart; a test fails when they drift.
enum City: String, CaseIterable, Codable, Sendable {
    // BEGIN GENERATED (tool/gen_watch_cities.dart)
    // Generated cases: the same ids as the phone (lib/core/city.dart).
    case athens
    case thessaloniki
    case agrinio
    case alexandroupoli
    case arta
    case veroia
    case volos
    case drama
    case heraklion
    case ioannina
    case kavala
    case kastoria
    case katerini
    case corfu
    case kozani
    case komotini
    case lamia
    case larissa
    case mesologgi
    case mitilini
    case naousa
    case xanthi
    case patras
    case ptolemaida
    case serres
    case chalkida
    case chania
    case chios
    case salamina
    case skiathos

    /// Generated data per city: api host, stop index, box and centre of the phone's `City`.
    private var spec: Spec {
        switch self {
        case .athens:
            return Spec(nameEl: "Αθήνα", nameEn: "Athens", api: "https://transit.haroldpoi.dev", index: "https://staseis.gr/trips.json",
                        box: GeoBox(south: 37.5, west: 22.9, north: 38.5, east: 24.5), lat: 37.9755, lon: 23.7348)
        case .thessaloniki:
            return Spec(nameEl: "Θεσσαλονίκη", nameEn: "Thessaloniki", api: "https://transit-thess.haroldpoi.dev", index: "https://staseis.gr/trips-thessaloniki.json",
                        box: GeoBox(south: 40.3, west: 22.6, north: 41.0, east: 23.4), lat: 40.6325, lon: 22.9409)
        case .agrinio:
            return Spec(nameEl: "Αγρίνιο", nameEn: "Agrinio", api: "https://staseis-rt.haroldpoi.dev/agq", index: "https://staseis.gr/trips-agrinio.json",
                        box: GeoBox(south: 38.49, west: 20.87, north: 38.81, east: 21.64), lat: 38.617, lon: 21.415)
        case .alexandroupoli:
            return Spec(nameEl: "Αλεξανδρούπολη", nameEn: "Alexandroupoli", api: "https://staseis-rt.haroldpoi.dev/axd", index: "https://staseis.gr/trips-alexandroupoli.json",
                        box: GeoBox(south: 40.81, west: 25.65, north: 41.05, east: 26.08), lat: 40.855, lon: 25.875)
        case .arta:
            return Spec(nameEl: "Άρτα", nameEn: "Arta", api: "https://staseis-rt.haroldpoi.dev/art", index: "https://staseis.gr/trips-arta.json",
                        box: GeoBox(south: 38.99, west: 20.83, north: 39.21, east: 21.12), lat: 39.131, lon: 20.983)
        case .veroia:
            return Spec(nameEl: "Βέροια", nameEn: "Veria", api: "https://staseis-rt.haroldpoi.dev/ver", index: "https://staseis.gr/trips-veroia.json",
                        box: GeoBox(south: 40.43, west: 22.12, north: 40.64, east: 22.35), lat: 40.538, lon: 22.211)
        case .volos:
            return Spec(nameEl: "Βόλος", nameEn: "Volos", api: "https://staseis-rt.haroldpoi.dev/vol", index: "https://staseis.gr/trips-volos.json",
                        box: GeoBox(south: 39.27, west: 22.86, north: 39.42, east: 23.09), lat: 39.367, lon: 22.95)
        case .drama:
            return Spec(nameEl: "Δράμα", nameEn: "Drama", api: "https://staseis-rt.haroldpoi.dev/dra", index: "https://staseis.gr/trips-drama.json",
                        box: GeoBox(south: 41.06, west: 24.04, north: 41.22, east: 24.26), lat: 41.147, lon: 24.143)
        case .heraklion:
            return Spec(nameEl: "Ηράκλειο", nameEn: "Heraklion", api: "https://staseis-rt.haroldpoi.dev/her", index: "https://staseis.gr/trips-heraklion.json",
                        box: GeoBox(south: 35.21, west: 25.02, north: 35.37, east: 25.24), lat: 35.324, lon: 25.135)
        case .ioannina:
            return Spec(nameEl: "Ιωάννινα", nameEn: "Ioannina", api: "https://staseis-rt.haroldpoi.dev/ioa", index: "https://staseis.gr/trips-ioannina.json",
                        box: GeoBox(south: 39.51, west: 20.69, north: 39.79, east: 21.0), lat: 39.65, lon: 20.847)
        case .kavala:
            return Spec(nameEl: "Καβάλα", nameEn: "Kavala", api: "https://staseis-rt.haroldpoi.dev/kva", index: "https://staseis.gr/trips-kavala.json",
                        box: GeoBox(south: 40.89, west: 24.35, north: 40.98, east: 24.47), lat: 40.939, lon: 24.404)
        case .kastoria:
            return Spec(nameEl: "Καστοριά", nameEn: "Kastoria", api: "https://staseis-rt.haroldpoi.dev/kso", index: "https://staseis.gr/trips-kastoria.json",
                        box: GeoBox(south: 40.45, west: 21.1, north: 40.6, east: 21.35), lat: 40.512, lon: 21.258)
        case .katerini:
            return Spec(nameEl: "Κατερίνη", nameEn: "Katerini", api: "https://staseis-rt.haroldpoi.dev/kat", index: "https://staseis.gr/trips-katerini.json",
                        box: GeoBox(south: 40.13, west: 22.37, north: 40.37, east: 22.63), lat: 40.27, lon: 22.5)
        case .corfu:
            return Spec(nameEl: "Κέρκυρα", nameEn: "Corfu", api: "https://staseis-rt.haroldpoi.dev/cfu", index: "https://staseis.gr/trips-corfu.json",
                        box: GeoBox(south: 39.5, west: 19.77, north: 39.74, east: 19.96), lat: 39.614, lon: 19.88)
        case .kozani:
            return Spec(nameEl: "Κοζάνη", nameEn: "Kozani", api: "https://staseis-rt.haroldpoi.dev/kzi", index: "https://staseis.gr/trips-kozani.json",
                        box: GeoBox(south: 40.14, west: 21.67, north: 40.38, east: 21.94), lat: 40.292, lon: 21.79)
        case .komotini:
            return Spec(nameEl: "Κομοτηνή", nameEn: "Komotini", api: "https://staseis-rt.haroldpoi.dev/kom", index: "https://staseis.gr/trips-komotini.json",
                        box: GeoBox(south: 40.97, west: 25.25, north: 41.21, east: 25.56), lat: 41.116, lon: 25.401)
        case .lamia:
            return Spec(nameEl: "Λαμία", nameEn: "Lamia", api: "https://staseis-rt.haroldpoi.dev/lam", index: "https://staseis.gr/trips-lamia.json",
                        box: GeoBox(south: 38.78, west: 22.32, north: 38.97, east: 22.54), lat: 38.894, lon: 22.432)
        case .larissa:
            return Spec(nameEl: "Λάρισα", nameEn: "Larissa", api: "https://staseis-rt.haroldpoi.dev/lra", index: "https://staseis.gr/trips-larissa.json",
                        box: GeoBox(south: 39.53, west: 22.26, north: 39.8, east: 22.53), lat: 39.631, lon: 22.421)
        case .mesologgi:
            return Spec(nameEl: "Μεσολόγγι", nameEn: "Messolonghi", api: "https://staseis-rt.haroldpoi.dev/mes", index: "https://staseis.gr/trips-mesologgi.json",
                        box: GeoBox(south: 38.32, west: 21.2, north: 38.53, east: 21.62), lat: 38.394, lon: 21.424)
        case .mitilini:
            return Spec(nameEl: "Μυτιλήνη", nameEn: "Mytilene", api: "https://staseis-rt.haroldpoi.dev/mjt", index: "https://staseis.gr/trips-mitilini.json",
                        box: GeoBox(south: 38.98, west: 26.38, north: 39.21, east: 26.65), lat: 39.103, lon: 26.543)
        case .naousa:
            return Spec(nameEl: "Νάουσα", nameEn: "Naoussa", api: "https://staseis-rt.haroldpoi.dev/nao", index: "https://staseis.gr/trips-naousa.json",
                        box: GeoBox(south: 40.57, west: 21.99, north: 40.75, east: 22.28), lat: 40.635, lon: 22.125)
        case .xanthi:
            return Spec(nameEl: "Ξάνθη", nameEn: "Xanthi", api: "https://staseis-rt.haroldpoi.dev/xan", index: "https://staseis.gr/trips-xanthi.json",
                        box: GeoBox(south: 41.03, west: 24.82, north: 41.18, east: 24.98), lat: 41.124, lon: 24.898)
        case .patras:
            return Spec(nameEl: "Πάτρα", nameEn: "Patras", api: "https://staseis-rt.haroldpoi.dev/pat", index: "https://staseis.gr/trips-patras.json",
                        box: GeoBox(south: 38.12, west: 21.6, north: 38.34, east: 21.87), lat: 38.23, lon: 21.741)
        case .ptolemaida:
            return Spec(nameEl: "Πτολεμαΐδα", nameEn: "Ptolemaida", api: "https://staseis-rt.haroldpoi.dev/pto", index: "https://staseis.gr/trips-ptolemaida.json",
                        box: GeoBox(south: 40.42, west: 21.51, north: 40.63, east: 21.88), lat: 40.515, lon: 21.675)
        case .serres:
            return Spec(nameEl: "Σέρρες", nameEn: "Serres", api: "https://staseis-rt.haroldpoi.dev/ser", index: "https://staseis.gr/trips-serres.json",
                        box: GeoBox(south: 40.96, west: 23.42, north: 41.14, east: 23.68), lat: 41.087, lon: 23.552)
        case .chalkida:
            return Spec(nameEl: "Χαλκίδα", nameEn: "Chalkida", api: "https://staseis-rt.haroldpoi.dev/cha", index: "https://staseis.gr/trips-chalkida.json",
                        box: GeoBox(south: 38.33, west: 23.49, north: 38.55, east: 23.73), lat: 38.459, lon: 23.632)
        case .chania:
            return Spec(nameEl: "Χανιά", nameEn: "Chania", api: "https://staseis-rt.haroldpoi.dev/chq", index: "https://staseis.gr/trips-chania.json",
                        box: GeoBox(south: 35.44, west: 23.92, north: 35.58, east: 24.12), lat: 35.507, lon: 24.029)
        case .chios:
            return Spec(nameEl: "Χίος", nameEn: "Chios", api: "https://staseis-rt.haroldpoi.dev/jkh", index: "https://staseis.gr/trips-chios.json",
                        box: GeoBox(south: 38.27, west: 26.05, north: 38.45, east: 26.19), lat: 38.348, lon: 26.132)
        case .salamina:
            return Spec(nameEl: "Σαλαμίνα", nameEn: "Salamina", api: "https://staseis-rt.haroldpoi.dev/sal", index: "https://staseis.gr/trips-salamina.json",
                        box: GeoBox(south: 37.85, west: 23.39, north: 38.03, east: 23.57), lat: 37.958, lon: 23.48)
        case .skiathos:
            return Spec(nameEl: "Σκιάθος", nameEn: "Skiathos", api: "https://staseis-rt.haroldpoi.dev/jsi", index: "https://staseis.gr/trips-skiathos.json",
                        box: GeoBox(south: 39.11, west: 23.37, north: 39.22, east: 23.54), lat: 39.152, lon: 23.455)
        }
    }
    // END GENERATED

    private struct Spec {
        let nameEl: String
        let nameEn: String
        let api: String
        let index: String
        let box: GeoBox
        let lat: Double
        let lon: Double
    }

    var apiBase: URL { URL(string: spec.api)! }

    var stopIndexURL: URL { URL(string: spec.index)! }

    var box: GeoBox { spec.box }

    /// The name in Greek or English (Athens and Thessaloniki use the localized strings: `L.cityName`).
    func name(greek: Bool) -> String { greek ? spec.nameEl : spec.nameEn }

    /// `GET {api}/v1/stops/{id}`; nil for an id that is not a valid stop id.
    func stopURL(id: String) -> URL? {
        guard Validation.isStopId(id) else { return nil }
        return apiBase.appendingPathComponent("v1").appendingPathComponent("stops").appendingPathComponent(id)
    }

    /// `GET {api}/v1/lines/{line}` (the line id percent-encoded); nil for an id that is not a valid line.
    func lineURL(_ line: String) -> URL? {
        guard Validation.isLine(line) else { return nil }
        return apiBase.appendingPathComponent("v1").appendingPathComponent("lines").appendingPathComponent(line)
    }

    /// The city whose box holds the point and whose centre is the nearest (the boxes overlap: Athens holds
    /// Salamina and Chalkida); nil outside all ("No stops nearby").
    static func containing(lat: Double, lon: Double) -> City? {
        func dist2(_ c: City) -> Double {
            let dx = (lon - c.spec.lon) * cos(lat * .pi / 180)
            let dy = lat - c.spec.lat
            return dx * dx + dy * dy
        }
        return allCases.filter { $0.box.contains(lat: lat, lon: lon) }.min { dist2($0) < dist2($1) }
    }
}

enum Validation {
    /// `^[A-Za-z0-9_-]{1,16}$`
    static func isStopId(_ s: String) -> Bool {
        let scalars = s.unicodeScalars
        guard (1...16).contains(scalars.count) else { return false }
        return scalars.allSatisfy { c in
            switch c.value {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F, 0x2D: return true
            default: return false
            }
        }
    }

    /// `^[A-Za-z0-9Α-Ωα-ωΆ-Ώά-ώ_-]{1,8}$`
    static func isLine(_ s: String) -> Bool {
        let scalars = s.unicodeScalars
        guard (1...8).contains(scalars.count) else { return false }
        return scalars.allSatisfy { c in
            switch c.value {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F, 0x2D: return true
            case 0x0391...0x03A9, 0x03B1...0x03C9, 0x0386...0x038F, 0x03AC...0x03CE: return true
            default: return false
            }
        }
    }
}
