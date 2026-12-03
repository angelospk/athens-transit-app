import Foundation

// Foundation only. Stop and line search on the watch, from the local stop index: a port of the phone's search
// (`lib/core/nearby.dart`: `fold`, `greeklish`, `greeklishKeys`, `stopHits`, `lineHits`), as on Wear OS
// (`core/Search.kt`). Keep the three in step (`test/search_rank_test.dart`, `test/latin_search_test.dart`).

enum StopSearch {
    static let maxStops = 8
    static let maxLines = 4
    /// A stop of the same name within this distance of a hit is the other side of the road: listed next to it.
    static let twinMeters = 150.0

    private static let plain: [Character: Character] = [
        "ά": "α", "έ": "ε", "ή": "η", "ί": "ι", "ϊ": "ι", "ΐ": "ι", "ό": "ο", "ύ": "υ", "ϋ": "υ", "ΰ": "υ", "ώ": "ω", "ς": "σ",
    ]

    /// Lower case, no Greek accents, final sigma as σ.
    static func fold(_ s: String) -> String {
        String(s.lowercased().map { plain[$0] ?? $0 })
    }

    // Greeklish: a Greek name and a Latin query fold to one rough Latin key, so «syntagma», «sintagma» and
    // «Σύνταγμα» are one. Sounds written in more than one way fold to one letter (η ι υ ει οι → i, ω → o,
    // αι → e, θ th → q, χ ch h x ξ ks → x, β b μπ mp → v, ντ nt δ → d, γγ γκ ng → g); double letters are one.
    private static let greek: [Character: String] = [
        "α": "a", "β": "v", "γ": "g", "δ": "d", "ε": "e", "ζ": "z", "η": "i", "θ": "th", "ι": "i", "κ": "k", "λ": "l",
        "μ": "m", "ν": "n", "ξ": "ks", "ο": "o", "π": "p", "ρ": "r", "σ": "s", "τ": "t", "υ": "y", "φ": "f", "χ": "ch",
        "ψ": "ps", "ω": "o",
    ]
    private static let latin: [String: String] = [
        "th": "q", "ch": "x", "kh": "x", "ks": "x", "ph": "f", "gh": "g", "dh": "d", "ou": "u", "au": "av", "eu": "ev",
        "ai": "e", "ei": "i", "oi": "i", "mp": "v", "mb": "v", "nt": "d", "gg": "g", "gk": "g", "ng": "g", "b": "v",
        "c": "k", "h": "x", "w": "o", "y": "i",
    ]
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let latinRe = re(latin.keys.sorted { $0.count > $1.count }.joined(separator: "|"))
    private static let greekDiphthong = re("[αε]υ|ου")
    private static let greekLetter = re("[α-ω]")
    private static let afBeforeConsonant = re("([ae])f(?=[^aeiouy\\s])")
    private static let doubled = re("(\\p{L})\\1+")
    private static let latinLetter = re("[a-zA-Z]")
    private static let aeF = re("[ae]f$")

    /// What a last typed letter may still become with the next one («syn» may be «synt», ΣΥΝΤ = sid).
    private static let pairStart: [Character: [String]] = [
        "n": ["d", "g"], "m": ["v"], "o": ["u", "i"], "a": ["e"], "e": ["i"], "t": ["q"], "c": ["x"], "k": ["x"],
        "p": ["f", "v"], "f": ["v"],
    ]

    /// Replaces every match of `re` with `f(groups)`, where groups[0] is the whole match.
    private static func replace(_ s: String, _ re: NSRegularExpression, _ f: ([String]) -> String) -> String {
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let groups = (0..<m.numberOfRanges).map { i -> String in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
            out += f(groups)
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }

    private static func has(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    /// The Greeklish key of `s`.
    static func greeklish(_ s: String) -> String {
        var k = fold(s)
        k = replace(k, greekDiphthong) { g in (greek[g[0].first!] ?? "") + "u" } // the υ of αυ ευ ου is not an i
        k = replace(k, greekLetter) { g in greek[g[0].first!] ?? g[0] }
        k = k.replacingOccurrences(of: "ph", with: "f")
        k = replace(k, afBeforeConsonant) { g in g[1] + "v" } // «efkarpia» = «eukarpia»
        k = replace(k, latinRe) { g in latin[g[0]] ?? g[0] }
        k = replace(k, doubled) { g in g[1] }
        return k
    }

    static func hasLatin(_ q: String) -> Bool { has(latinLetter, q) }

    /// The keys of a query being typed: its own, and those its last letter may still turn into.
    static func greeklishKeys(_ query: String) -> [String] {
        let q = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let full = greeklish(q)
        // «aph» may go on as «aphr» (ΑΦΡ = avr) or «aphi» (ΑΦΙ = afi).
        var out = has(aeF, full) ? [full, String(full.dropLast()) + "v"] : [full]
        guard let lastChar = q.last, let next = pairStart[lastChar] else { return out }
        let head = greeklish(String(q.dropLast()))
        for k in [head + greeklish(String(lastChar))] + next.map({ head + $0 }) where !out.contains(k) { out.append(k) }
        return out
    }

    /// `query` is in `name` without accents and case; a Latin query also matches the Greek name.
    static func nameMatches(_ name: String, _ query: String) -> Bool {
        fold(name).contains(fold(query.trimmingCharacters(in: .whitespacesAndNewlines))) || latinMatches(name, query)
    }

    static func latinMatches(_ name: String, _ query: String) -> Bool {
        guard hasLatin(fold(query.trimmingCharacters(in: .whitespacesAndNewlines))) else { return false }
        let g = greeklish(name)
        return greeklishKeys(query).contains { g.contains($0) }
    }

    private static func wordStarts(_ name: String, _ q: String) -> Bool {
        var from = name.startIndex
        while let r = name.range(of: q, range: from..<name.endIndex) {
            if r.lowerBound == name.startIndex { return true }
            let before = name[name.index(before: r.lowerBound)]
            if !(before.isLetter || before.isNumber) { return true }
            from = name.index(after: r.lowerBound)
        }
        return false
    }

    /// Items with a rank ≥ 0, by rank, then by their order (a stable sort).
    private static func rankSort<T>(_ items: [T], _ rank: (T) -> Int) -> [T] {
        items.enumerated().compactMap { i, x -> (Int, Int, T)? in
            let r = rank(x)
            return r >= 0 ? (r, i, x) : nil
        }
        .sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
        .map { $0.2 }
    }

    /// The stops whose name matches `q`, best first: the name starts with it, a word starts with it, then the
    /// name has it (a Latin query is matched as Greeklish). Each hit pulls in the same-name stops within 150 m
    /// that follow it in the index (the other side of the road). At most `max`; from 2 letters.
    static func stopHits(_ stops: [StopEntry], _ q: String, max: Int = maxStops) -> [StopEntry] {
        let raw = fold(q.trimmingCharacters(in: .whitespacesAndNewlines))
        guard raw.count >= 2 else { return [] }
        let isLatin = hasLatin(raw)
        let qs = isLatin ? greeklishKeys(raw) : [raw]
        func rank(_ i: Int) -> Int {
            let name = isLatin ? greeklish(stops[i].name) : fold(stops[i].name)
            var best = -1
            for k in qs {
                let r = name.hasPrefix(k) ? 0 : (wordStarts(name, k) ? 2 : (name.contains(k) ? 4 : -1))
                if r >= 0 && (best < 0 || r < best) { best = r }
            }
            return best
        }
        let ranked = rankSort(Array(stops.indices), rank)
        var out: [StopEntry] = []
        var taken = Set<Int>()
        for i in ranked {
            if out.count >= max { break }
            if taken.contains(i) { continue }
            let s = stops[i]
            var k = i
            while k < stops.count && out.count < max {
                let o = stops[k]
                if o.name == s.name && !taken.contains(k)
                    && NearestStops.haversine(lat1: o.lat, lon1: o.lon, lat2: s.lat, lon2: s.lon) <= twinMeters {
                    taken.insert(k)
                    out.append(o)
                }
                k += 1
            }
        }
        return out
    }

    private static let lookalike: [Character: Character] = [
        "A": "Α", "B": "Β", "E": "Ε", "Z": "Ζ", "H": "Η", "I": "Ι", "K": "Κ", "M": "Μ", "N": "Ν", "O": "Ο", "P": "Ρ",
        "T": "Τ", "Y": "Υ", "X": "Χ",
    ]

    /// A line id as typed: capitals, Latin look-alike letters as Greek.
    static func normalizeLineId(_ id: String) -> String {
        String(id.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().map { lookalike[$0] ?? $0 })
    }

    private static func noZeros(_ s: String) -> String {
        var t = Substring(s)
        while t.count > 1 && t.first == "0" { t = t.dropFirst() }
        return String(t)
    }

    /// Lines whose number matches `q` («40» finds 040: the exact number first, then those that start with it).
    /// The watch has no line names, so it matches numbers only.
    static func lineHits(_ lines: [String], _ q: String, max: Int = maxLines) -> [String] {
        guard !fold(q.trimmingCharacters(in: .whitespacesAndNewlines)).isEmpty else { return [] }
        let qid = fold(normalizeLineId(q))
        let qz = noZeros(qid)
        let sorted = StopIndexParser.sortLines(Set(lines))
        return Array(rankSort(sorted) { line in
            let id = fold(normalizeLineId(line))
            let iz = noZeros(id)
            if id == qid || iz == qz { return 0 }
            if id.hasPrefix(qid) || iz.hasPrefix(qz) { return 1 }
            return -1
        }.prefix(max))
    }
}
