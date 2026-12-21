import Foundation

// Plain assertions over the Foundation-only watch logic (StaseisWatch/Shared). Run: ./run_tests.sh

var failures = 0
var checks = 0

func check(_ cond: @autoclosure () -> Bool, _ msg: String, file: String = #file, line: Int = #line) {
    checks += 1
    if !cond() {
        failures += 1
        print("FAIL \(URL(fileURLWithPath: file).lastPathComponent):\(line): \(msg)")
    }
}

func eq<T: Equatable>(_ a: T, _ b: T, _ msg: String, file: String = #file, line: Int = #line) {
    check(a == b, "\(msg): got \(a), want \(b)", file: file, line: line)
}

// MARK: Payload validation

let good = #"{"v":1,"city":"athens","favs":[{"id":"340098","name":"ΠΑΠΑΣΠΥΡΟΥ","lines":["040","137"]}]}"#
let p = FavsPayloadValidator.validate(good)
check(p != nil, "good payload accepted")
eq(p?.city, .athens, "city")
eq(p?.favs.first?.lines ?? [], ["040", "137"], "lines")
eq(p?.favs.first?.name, "ΠΑΠΑΣΠΥΡΟΥ", "name")

check(FavsPayloadValidator.validate(#"{"v":1,"city":"thessaloniki","favs":[]}"#) != nil, "empty favs accepted")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens","favs":[{"id":"a-1_B"}]}"#)?.favs.first?.name == "a-1_B",
      "missing name falls back to id, missing lines → all")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens","favs":[{"id":"1","lines":["Α7","Χ95","ε1","ά","Ώ","ς"]}]}"#) != nil,
      "Greek line names accepted")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens","favs":[{"id":"1","lines":["Ξ"]}],"home":{"lat":1},"x":[1,2]}"#) != nil,
      "extra keys ignored")

check(FavsPayloadValidator.validate(#"{"v":2,"city":"athens","favs":[]}"#) == nil, "bad version rejected")
check(FavsPayloadValidator.validate(#"{"v":true,"city":"athens","favs":[]}"#) == nil, "bool version rejected")
check(FavsPayloadValidator.validate(#"{"v":"1","city":"athens","favs":[]}"#) == nil, "string version rejected")
check(FavsPayloadValidator.validate(#"{"city":"athens","favs":[]}"#) == nil, "missing version rejected")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"atlantis","favs":[]}"#) == nil, "unknown city rejected")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"patras","favs":[]}"#) != nil, "citybus city accepted")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"https://evil.example","favs":[]}"#) == nil, "URL as city rejected")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"Athens","favs":[]}"#) == nil, "city is case-sensitive")
// Invalid favourites are skipped (the valid ones stay); the payload is still accepted.
func ids(_ json: String) -> [String]? { FavsPayloadValidator.validate(json)?.favs.map(\.id) }
let okFav = #"{"id":"OK1","name":"ok"}"#
for badId in ["../x", "a/b", "", "12345678901234567", "a b", "σ1", "a?b", "a%2F"] {
    eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"\#(badId)","name":"x"},\#(okFav)]}"#), ["OK1"], "bad id skipped: \(badId)")
}
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":340098},\#(okFav)]}"#), ["OK1"], "numeric id skipped")
eq(ids(#"{"v":1,"city":"athens","favs":[{"name":"no id"},\#(okFav)]}"#), ["OK1"], "missing id skipped")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1234567890123456"}]}"#), ["1234567890123456"], "16-char id accepted")
eq(ids(#"{"v":1,"city":"athens","favs":[17,null,"x",[1],\#(okFav)]}"#), ["OK1"], "non-object entries skipped")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","name":5},{"id":"2","lines":"040"},{"id":"3","lines":[40]},\#(okFav)]}"#),
   ["OK1"], "wrong-type name/lines → favourite skipped")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","name":null,"lines":null}]}"#), ["1"], "null name/lines = missing")

let tooMany = (0..<21).map { #"{"id":"s\#($0)"}"# }.joined(separator: ",")
eq(ids(#"{"v":1,"city":"athens","favs":[\#(tooMany)]}"#)?.count, 20, "21 favs → first 20 kept")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"../x"},\#(tooMany)]}"#)?.first, "s0", "cap counts valid favourites only")
let twenty = (0..<20).map { #"{"id":"s\#($0)"}"# }.joined(separator: ",")
eq(ids(#"{"v":1,"city":"athens","favs":[\#(twenty)]}"#)?.count, 20, "20 favs accepted")
let hundredOne = (0..<101).map { #"{"id":"s\#($0)"}"# }.joined(separator: ",")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens","favs":[\#(hundredOne)]}"#) == nil, "101 raw entries → bad shape, rejected")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens","favs":{"id":"1"}}"#) == nil, "favs not an array → rejected")
check(FavsPayloadValidator.validate(#"{"v":1,"city":"athens"}"#) == nil, "missing favs → rejected")

let longName = String(repeating: "Α", count: 81)
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","name":"\#(longName)"},\#(okFav)]}"#), ["OK1"], "81-char name skipped")
let okName = String(repeating: "Α", count: 80)
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","name":"\#(okName)"}]}"#), ["1"], "80-char name accepted")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","name":"a\u0007b"},\#(okFav)]}"#), ["OK1"], "control char in name skipped")
let thirteen = (0..<13).map { #""L\#($0)""# }.joined(separator: ",")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","lines":[\#(thirteen)]},\#(okFav)]}"#), ["OK1"], "13 lines skipped")
for badLine in ["123456789", "", "a b", "<b>", "Ä", "040/1"] {
    eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1","lines":["040","\#(badLine)"]},\#(okFav)]}"#), ["OK1"],
       "bad line → favourite skipped (not widened to all lines): \(badLine)")
}
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"../x"}]}"#), [], "all invalid → accepted, empty")
check(FavsPayloadValidator.validate("not json") == nil, "malformed rejected")
check(FavsPayloadValidator.validate("[]") == nil, "array rejected")
check(FavsPayloadValidator.validate(String(repeating: " ", count: 40_000) + good) == nil, "oversized rejected")
eq(ids(#"{"v":1,"city":"athens","favs":[{"id":"1"},{"id":"1"},{"id":"2"}]}"#) ?? [], ["1", "2"], "duplicate ids dropped")

// MARK: Arrivals decoding

let now = 1_795_540_000
let body = """
{"stop":{"id":"340098","name":" ΠΑΠΑΣΠΥΡΟΥ ","lat":37.95,"lon":23.71},
 "lines":["040","137"],
 "arrivals":[
  {"line":"137","headsign":"ΑΓ. ΙΩΑΝΝΗΣ","eta_s":720,"source":"schedule"},
  {"line":"040","headsign":"ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ","eta_s":180,"at":\(now + 180),"delay_s":1571,"source":"live","stops_away":3},
  {"headsign":"no line","eta_s":60},
  {"line":"B1"},
  {"line":"X","eta_s":99999},
  {"line":"Y","eta_s":-50},
  {"line":"Z","at":"soon","eta_s":"x"},
  {"line":"W","eta_s":"5","at":\(now + 300),"delay_s":"late"},
  17, null, "x"
 ]}
"""
let dec = ArrivalsDecoder.decode(Data(body.utf8), city: .athens, stopId: "340098", now: now)
check(dec != nil, "body decoded")
eq(dec?.name, "ΠΑΠΑΣΠΥΡΟΥ", "stop name trimmed")
eq(dec?.arrivals.map(\.line) ?? [], ["Y", "040", "W", "137", "X"], "skips without line/time, sorted by time")
eq(dec?.arrivals.first(where: { $0.line == "X" })?.at, now + 7200, "eta clamped to 7200")
eq(dec?.arrivals.first(where: { $0.line == "Y" })?.at, now, "negative eta clamped to 0")
eq(dec?.arrivals.first(where: { $0.line == "040" })?.live, true, "live source")
eq(dec?.arrivals.first(where: { $0.line == "040" })?.delay, 1571, "delay kept")
eq(dec?.arrivals.first(where: { $0.line == "W" })?.delay, nil, "bad-type delay → missing")
eq(dec?.arrivals.first(where: { $0.line == "137" })?.at, now + 720, "eta → at")

let farAt = ArrivalsDecoder.decode(Data(#"{"arrivals":[{"line":"1","at":\#(now + 50_000)}]}"#.utf8), city: .athens, stopId: "1", now: now)
eq(farAt?.arrivals.first?.at, now + 7200, "far at clamped")
let empty = ArrivalsDecoder.decode(Data("{}".utf8), city: .athens, stopId: "1", now: now)
check(empty != nil && empty!.arrivals.isEmpty && empty!.name == nil, "empty object → no arrivals")
check(ArrivalsDecoder.decode(Data(#"{"arrivals":"nope","stop":5}"#.utf8), city: .athens, stopId: "1", now: now)?.arrivals.isEmpty == true,
      "wrong-type fields tolerated")
check(ArrivalsDecoder.decode(Data("{\"arrivals\":[".utf8), city: .athens, stopId: "1", now: now) == nil, "malformed JSON → nil")
check(ArrivalsDecoder.decode(Data("[1,2]".utf8), city: .athens, stopId: "1", now: now) == nil, "array root → nil")
check(ArrivalsDecoder.decode(Data(), city: .athens, stopId: "1", now: now) == nil, "empty body → nil")
check(ArrivalsDecoder.decode(Data(repeating: 0x20, count: 256 * 1024 + 1), city: .athens, stopId: "1", now: now) == nil, "over cap → nil")

// MARK: Minutes formatting

eq(ArrivalFormat.minutesText(at: now + 44, now: now, nowWord: "τώρα"), "τώρα", "44 s → now")
eq(ArrivalFormat.minutesText(at: now + 45, now: now, nowWord: "τώρα"), "1′", "45 s → 1′")
eq(ArrivalFormat.minutesText(at: now + 89, now: now, nowWord: "now"), "1′", "89 s → 1′")
eq(ArrivalFormat.minutesText(at: now + 90, now: now, nowWord: "now"), "2′", "90 s → 2′")
eq(ArrivalFormat.minutesText(at: now + 720, now: now, nowWord: "now"), "12′", "720 s → 12′")
eq(ArrivalFormat.minutesText(at: now - 100, now: now, nowWord: "now"), "now", "past → now")
eq(ArrivalFormat.secondsUntil(now - 5, now: now), 0, "max(0, at-now)")

eq(ArrivalFormat.delayLevel(nil), .none, "missing delay")
eq(ArrivalFormat.delayLevel(-600), .none, "early → nothing")
eq(ArrivalFormat.delayLevel(-60), .none, "−60 → nothing")
eq(ArrivalFormat.delayLevel(90), .none, "90 → nothing")
eq(ArrivalFormat.delayLevel(300), .none, "300 → nothing")
eq(ArrivalFormat.delayLevel(301), .worse(minutes: 5), "301 → amber +5′")
eq(ArrivalFormat.delayLevel(600), .worse(minutes: 10), "600 → amber +10′")
eq(ArrivalFormat.delayLevel(601), .muchWorse(minutes: 10), "601 → red")
eq(ArrivalFormat.delayLevel(1571), .muchWorse(minutes: 26), "1571 → red +26′")
eq(ArrivalFormat.delayText(.worse(minutes: 7)), "+7′", "delay text")
eq(ArrivalFormat.delayText(.none), nil, "no delay text")

let arr = [
    Arrival(line: "040", headsign: "", at: now + 180, delay: nil, live: true),
    Arrival(line: "B1", headsign: "", at: now + 200, delay: nil, live: false),
    Arrival(line: "137", headsign: "", at: now + 720, delay: nil, live: false),
    Arrival(line: "040", headsign: "", at: now + 900, delay: nil, live: false),
]
eq(ArrivalFormat.summary(arr, lines: ["040", "137"], now: now, nowWord: "τώρα"), "040\u{00A0}3′ · 137\u{00A0}12′", "summary, chosen lines")
eq(ArrivalFormat.summary(arr, lines: [], now: now, nowWord: "τώρα"), "040\u{00A0}3′ · B1\u{00A0}3′", "summary, all lines")
eq(ArrivalFormat.summary(arr, lines: ["999"], now: now, nowWord: "τώρα"), "", "summary, none")
eq(ArrivalFormat.summary(arr, lines: ["b1"], now: now, nowWord: "τώρα"), "B1\u{00A0}3′", "line match ignores case")

eq(ArrivalFormat.distanceText(118), "120 m", "distance rounding")
eq(ArrivalFormat.distanceText(2), "10 m", "distance minimum")

// MARK: Freshness and back-off

eq(FreshnessRule.freshness(fetchedAt: now - 60, lastRequestFailed: false, now: now), .fresh, "fresh")
eq(FreshnessRule.freshness(fetchedAt: now - 60, lastRequestFailed: true, now: now), .offline, "offline")
eq(FreshnessRule.freshness(fetchedAt: now - 1201, lastRequestFailed: true, now: now), .none, "older than 20 min")
eq(FreshnessRule.freshness(fetchedAt: nil, lastRequestFailed: false, now: now), .none, "nothing")

var b = Backoff()
check(b.allows(now: now), "back-off starts open")
b.fail(now: now); check(!b.allows(now: now + 29) && b.allows(now: now + 30), "30 s")
b.fail(now: now); check(!b.allows(now: now + 59) && b.allows(now: now + 60), "60 s")
b.fail(now: now); check(!b.allows(now: now + 119) && b.allows(now: now + 120), "120 s")
b.fail(now: now); check(b.allows(now: now + 120), "capped at 120 s")
b.succeed(); check(b.allows(now: now), "reset on success")

// MARK: Nearest stops and city boxes

let syntagma = (lat: 37.9755, lon: 23.7348)
let stops = [
    StopEntry(id: "far", name: "Far", lat: 37.9900, lon: 23.7348),     // ~1.6 km
    StopEntry(id: "c", name: "C", lat: 37.9780, lon: 23.7348),         // ~278 m
    StopEntry(id: "a", name: "A", lat: 37.9756, lon: 23.7348),         // ~11 m
    StopEntry(id: "edge", name: "Edge", lat: 37.9845, lon: 23.7348),   // ~1001 m
    StopEntry(id: "b", name: "B", lat: 37.9755, lon: 23.7368),         // ~176 m
    StopEntry(id: "d", name: "D", lat: 37.9700, lon: 23.7348),         // ~612 m
    StopEntry(id: "e", name: "E", lat: 37.9755, lon: 23.7448),         // ~879 m
    StopEntry(id: "f", name: "F", lat: 37.9800, lon: 23.7348),         // ~500 m
]
let near = NearestStops.nearest(stops, lat: syntagma.lat, lon: syntagma.lon)
eq(near.map(\.stop.id), ["a", "b", "c", "f", "d"], "5 nearest, ordered")
check(near.allSatisfy { $0.meters <= 1000 }, "within 1 km")
eq(NearestStops.nearest(stops, lat: syntagma.lat, lon: syntagma.lon, limit: 10).map(\.stop.id),
   ["a", "b", "c", "f", "d", "e"], "1 km cut drops far and edge")
check(NearestStops.nearest(stops, lat: 40.64, lon: 22.94).isEmpty, "nothing near Thessaloniki")
let d1 = NearestStops.haversine(lat1: 37.9755, lon1: 23.7348, lat2: 40.6401, lon2: 22.9444)
check(abs(d1 - 302_000) < 5_000, "Athens–Thessaloniki ≈ 302 km (\(Int(d1)))")

eq(City.containing(lat: 37.9755, lon: 23.7348), .athens, "Syntagma in Athens")
eq(City.containing(lat: 40.6401, lon: 22.9444), .thessaloniki, "Aristotelous in Thessaloniki")
eq(City.containing(lat: 38.2466, lon: 21.7346), .patras, "Patras")
eq(City.containing(lat: 38.46, lon: 23.60), .chalkida, "Chalkida: inside the Athens box, the nearer centre wins")
eq(City.containing(lat: 37.958, lon: 23.48), .salamina, "Salamina")
eq(City.containing(lat: 51.5, lon: -0.12), nil, "London outside all")
eq(City.containing(lat: 39.0, lon: 23.0), nil, "between boxes")
eq(City.patras.apiBase.absoluteString, "https://staseis-rt.haroldpoi.dev/pat", "citybus api base")
eq(City.patras.stopIndexURL.absoluteString, "https://staseis.gr/trips-patras.json", "citybus stop index")
eq(City.patras.stopURL(id: "572")?.absoluteString, "https://staseis-rt.haroldpoi.dev/pat/v1/stops/572", "citybus stop URL")
eq(City.allCases.count, 30, "30 cities")
eq(City.containing(lat: 37.5, lon: 22.9), .athens, "box edge inclusive")
eq(City.athens.stopURL(id: "340098")?.absoluteString, "https://transit.haroldpoi.dev/v1/stops/340098", "stop URL")
eq(City.thessaloniki.stopURL(id: "../x"), nil, "bad id → no URL")

// MARK: Stop index

let trips = #"{"v":"2026-11-20","s":[["ΣΥΝΤΑΓΜΑ",37.9755,23.7348,"400010"],["NUM",37.1,23.1,12345],["BAD",91,0,"x"],["EVIL",37,23,"../a"],["SHORT",1],"junk"],"l":[[1,2]],"d":{"a":1}}"#
let idx = StopIndexParser.parseTrips(Data(trips.utf8))
eq(idx?.map(\.id) ?? [], ["400010", "12345"], "index keeps valid rows only")
let compact = StopIndexParser.parseIndex(Data(trips.utf8)).flatMap(StopIndexParser.encodeCompact)
eq(compact.flatMap(StopIndexParser.decodeCompact)?.stops, idx, "compact round trip")
check(StopIndexParser.parseTrips(Data("{\"s\":5}".utf8)) == nil, "bad index → nil")
eq(idx?.map(\.lines) ?? [], [[], []], "no l → no lines")

// Lines from `l` (line → variant → indices into `s`).
let tripsL = #"""
{"v":"x","s":[["ΣΥΝΤΑΓΜΑ",37.9755,23.7348,"A1"],["ΣΥΝΤΑΓΜΑ",37.9757,23.7349,"A2"],["ΣΥΝΤΑΓΜΑ",37.9760,23.7350,"A3"],["FAR",38.2,23.9,"Z"]],
 "l":{"11":{"v1":[0,1],"v2":[1]},"2":{"a":[0]},"1":{"a":[0,2]},"4":{"a":[0]},"Α7":{"a":[0]},"040":{"a":[0,1]},"Χ95":{"a":[0]},
      "bad line!":{"a":[2]},"9":{"a":[99,-1,1.5,true,"0"]},"8":"junk","7":{"a":"junk"}}}
"""#
let withLines = StopIndexParser.parseTrips(Data(tripsL.utf8))
eq(withLines?.first?.lines ?? [], ["1", "2", "4", "11", "040", "Α7", "Χ95"], "lines sorted naturally")
eq(withLines?[1].lines ?? [], ["11", "040"], "lines deduplicated across variants")
eq(withLines?[2].lines ?? [], ["1"], "invalid line ids and bad indices skipped")
eq(withLines?[3].lines ?? [], [], "stop without lines")
let nearL = NearestStops.nearest(withLines ?? [], lat: 37.9755, lon: 23.7348)
eq(nearL.map(\.stop.id), ["A1", "A2", "A3"], "nearest with lines, ordered")
eq(nearL.first?.stop.lines.count, 7, "nearest stops carry their lines")
eq(ArrivalFormat.linesText(nearL[0].stop.lines), "1, 2, 4, 11\u{00A0}+3", "lines text with +N (no-break space)")
eq(ArrivalFormat.linesText(["1", "2"]), "1, 2", "short lines text")
eq(ArrivalFormat.linesText([]), "", "no lines text")
eq("\(ArrivalFormat.distanceText(nearL[0].meters)) · \(ArrivalFormat.linesText(nearL[0].stop.lines))", "10 m · 1, 2, 4, 11\u{00A0}+3", "row text")
for badL in [#""l":5"#, #""l":[[1,2]]"#, #""l":{"1":[0]}"#, #""l":null"#, #""l":{"1":{"a":{"b":0}}}"#] {
    let j = #"{"s":[["A",37.9,23.7,"A1"]],\#(badL)}"#
    let r = StopIndexParser.parseTrips(Data(j.utf8))
    check(r?.count == 1 && r?.first?.lines == [], "malformed l → no lines: \(badL)")
}
let indexL = StopIndexParser.parseIndex(Data(tripsL.utf8))
let compactL = indexL.flatMap(StopIndexParser.encodeCompact)
eq(compactL.flatMap(StopIndexParser.decodeCompact), indexL, "compact round trip keeps lines and variants")
eq(indexL?.variants.first { $0.line == "040" }?.stops ?? [], ["A1", "A2"], "variant as ordered stop ids")
check(indexL?.variants.contains { $0.line == "9" } == false, "variant with bad indices dropped")
check(StopIndexParser.decodeCompact(Data(#"{"f":2,"s":[["A",37.9,23.7,"A1",[]]]}"#.utf8)) == nil, "format 2 cache ignored")

// MARK: Stop index format 3: variants in order and the direction from `d` (#36)
let tripsD = #"""
{"s":[["ΣΥΝΤΑΓΜΑ",37.9755,23.7348,"S"],["X",0,0,"../bad"],["ΚΑΛΛΙΘΕΑ",37.955,23.70,"K"],["ΠΕΙΡΑΙΑΣ",37.942,23.6465,"P"]],
 "l":{"040":{"5512":[3,1,2,0],"5513":[0,2,3]}},
 "d":{"n":["Πειραιάς","ΣΥΝΤΑΓΜΑ","ΑΓ. ΒΑΡΒΑΡΑ"],"s":[[90,0,2],[],[null,1],[12,99]],"h":{"040":{"5512":1}}}}
"""#
let ixD = StopIndexParser.parseIndex(Data(tripsD.utf8))
eq(ixD?.stops.map(\.toward) ?? [], ["ΠΕΙΡΑΙΑΣ · ΑΓ. ΒΑΡΒΑΡΑ", "ΣΥΝΤΑΓΜΑ", ""], "toward: capitals, two termini")
eq(ixD?.variants.first { $0.id == "5512" }?.stops ?? [], ["P", "K", "S"], "bad row skipped, order kept")
eq(ixD?.variants.first { $0.id == "5512" }?.headsign, "ΣΥΝΤΑΓΜΑ", "headsign from d.h")
let dirsD = LineDirections.of(ixD?.variants ?? [], stop: { id in ixD?.stops.first { $0.id == id } })
eq(dirsD.map(\.to), ["ΣΥΝΤΑΓΜΑ", "ΠΕΙΡΑΙΑΣ"], "directions by terminus, web order")

// MARK: Directions (same cases as Wear's LinesTest)
let dStops: [String: StopEntry] = [
    "P": StopEntry(id: "P", name: "ΠΕΙΡΑΙΑΣ", lat: 37.9420, lon: 23.6465),
    "K": StopEntry(id: "K", name: "ΚΑΛΛΙΘΕΑ", lat: 37.9550, lon: 23.7000),
    "S": StopEntry(id: "S", name: "ΣΥΝΤΑΓΜΑ", lat: 37.9755, lon: 23.7348),
    "S2": StopEntry(id: "S2", name: "ΣΥΝΤΑΓΜΑ (ΕΝΑΛΛΑΚΤΙΚΗ)", lat: 37.9790, lon: 23.7300),
    "A": StopEntry(id: "A", name: "ΑΚΑΔΗΜΙΑ", lat: 37.9800, lon: 23.7330),
    "S3": StopEntry(id: "S3", name: "ΣΥΝΤΑΓΜΑ", lat: 38.5, lon: 23.0),
]
func lv(_ id: String, _ s: [String], h: String = "") -> LineVariant { LineVariant(line: "040", id: id, headsign: h, stops: s) }
let g1 = LineDirections.of([lv("5513", ["S", "K", "P"]), lv("5512", ["P", "K", "S"]), lv("5535", ["P", "S"])], stop: { dStops[$0] })
eq(g1.map(\.to), ["ΣΥΝΤΑΓΜΑ", "ΠΕΙΡΑΙΑΣ"], "grouped by terminus")
eq(g1.first?.variants ?? [], ["5512", "5535"], "variants of a direction")
eq(g1.first?.stops ?? [], ["P", "K", "S"], "longest variant")
let g2 = LineDirections.of([lv("1", ["P", "K", "S"]), lv("4", ["K", "S"]), lv("2", ["S", "K", "P"]), lv("3", ["P", "K", "A", "S2"])], stop: { dStops[$0] })
eq(g2.count, 2, "third end joins")
eq(g2.first { $0.to == "ΣΥΝΤΑΓΜΑ" }?.variants ?? [], ["1", "4", "3"], "end within 1 km joins the bigger one")
let g3 = LineDirections.of([lv("1", ["P", "K", "S"]), lv("2", ["P", "A", "S"]), lv("3", ["S", "P"])], stop: { dStops[$0] }, through: "K")
eq(g3.map(\.stops), [["P", "K", "S"]], "through a stop: only routes that serve it")
let g4 = LineDirections.of([lv("1", ["P", "S"], h: "ΑΠΟ ΠΑΤΗΣΙΩΝ"), lv("2", ["K", "S3"], h: "ΑΠΟ ΣΤΑΔΙΟΥ")], stop: { dStops[$0] })
eq(g4.map(\.to), ["ΣΥΝΤΑΓΜΑ (ΑΠΟ ΠΑΤΗΣΙΩΝ)", "ΣΥΝΤΑΓΜΑ (ΑΠΟ ΣΤΑΔΙΟΥ)"], "same-name termini get the headsign")

let liveJ = #"{"line":"040","next_update_at":1796082000,"vehicles":[{"variant":"5512","next_stop_id":"K"},{"variant":5513,"next_stop_id":"S"},{"variant":null,"next_stop_id":"S"},{"variant":"5512","next_stop_id":null,"at_terminus":true},{"variant":"5512","next_stop_id":"bad id!"},"garbage"]}"#
let live = LineLiveDecoder.decode(Data(liveJ.utf8))
eq(live?.buses.count, 5, "live buses decoded")
eq(live?.nextUpdate, 1796082000, "next_update_at")
check(LineLiveDecoder.decode(Data("nope".utf8)) == nil, "bad live body → nil")
eq(live.map { LineLiveDecoder.busesAt($0, LineDirection(to: "ΣΥΝΤΑΓΜΑ", variants: ["5512"], stops: ["P", "K", "S"])) } ?? [:],
   ["K": 1, "S": 1, "P": 1], "buses per stop of a direction")
eq(LineLiveDecoder.delay(LineLive(buses: [], nextUpdate: 1000), failures: 0, now: 990), 30, "at least 30 s")
eq(LineLiveDecoder.delay(LineLive(buses: [], nextUpdate: 1500), failures: 0, now: 1000), 120, "at most 120 s")
eq(LineLiveDecoder.delay(nil, failures: 3, now: 0), 120, "back-off")
eq(City.athens.lineURL("Χ95")?.absoluteString, "https://transit.haroldpoi.dev/v1/lines/%CE%A795", "line URL percent-encoded")
eq(City.athens.lineURL("../x"), nil, "bad line → no URL")

// MARK: Search (same cases as the phone and Wear)
for (name, q) in [("ΣΥΝΤΑΓΜΑ", "syntagma"), ("ΣΥΝΤΑΓΜΑ", "sintagma"), ("ΚΗΦΙΣΙΑ", "Kifisia"), ("ΠΕΙΡΑΙΑΣ", "peir"),
                  ("ΧΑΛΑΝΔΡΙ", "chalandri"), ("ΧΑΛΑΝΔΡΙ", "halandri"), ("ΘΗΣΕΙΟ", "thiseio"), ("ΜΑΡΟΥΣΙ", "marousi"),
                  ("ΒΟΥΛΑ", "voula"), ("ΗΛΙΟΥΠΟΛΗ", "ilioupoli"), ("ΑΙΓΑΛΕΩ", "egaleo"), ("ΑΙΓΑΛΕΩ", "aigaleo"),
                  ("ΕΙΡΗΝΗ", "irini"), ("ΕΥΑΓΓΕΛΙΣΜΟΣ", "evangelismos"), ("ΞΕΝΙΑ", "ksenia"), ("ΞΕΝΙΑ", "xenia"),
                  ("ΜΠΡΑΧΑΜΙ", "brahami"), ("ΝΤΑΒΑΚΗ", "davaki"), ("ΑΜΠΕΛΟΚΗΠΟΙ", "ampelokipi"), ("ΑΜΠΕΛΟΚΗΠΟΙ", "abelokipoi"),
                  ("ΣΥΝΤΑΓΜΑ", "syn"), ("ΣΥΝΤΑΓΜΑ", "synt"), ("ΑΜΠΕΛΟΚΗΠΟΙ", "amp"), ("ΣΥΝΤΑΓΜΑ", "σύνταγ"), ("ΣΥΝΤΑΓΜΑ", "Σύνταγμα")] {
    check(StopSearch.nameMatches(name, q), "\(q) finds \(name)")
}
for (name, q) in [("ΑΚΡΟΠΟΛΗ", "syntagma"), ("ΑΚΡΟΠΟΛΗ", "egaleo"), ("ΣΥΝΤΑΓΜΑ", "ομον")] {
    check(!StopSearch.nameMatches(name, q), "\(q) does not find \(name)")
}
check(!StopSearch.latinMatches("ΔΙΑΣΤΑΥΡΩΣΗ", "ταυρ"), "a Greek query is not Greeklish")
let sStops = [
    StopEntry(id: "0", name: "ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ", lat: 37.975, lon: 23.735),
    StopEntry(id: "1", name: "ΑΣΥΝΤΑΓΜΑΤΙΣΤΟΙ", lat: 37.990, lon: 23.700),
    StopEntry(id: "2", name: "ΣΥΝΤΑΓΜΑ", lat: 37.976, lon: 23.736),
    StopEntry(id: "3", name: "ΣΥΝΤΑΓΜΑ", lat: 37.9761, lon: 23.7362),
]
for q in ["συνταγμ", "syntagm", "Σύνταγμ"] {
    eq(StopSearch.stopHits(sStops, q).map(\.id), ["2", "3", "0", "1"], "ranked: \(q)")
}
let kStops = (0..<8).map { StopEntry(id: "\($0)", name: "ΟΔΟΣ ΚΗΦΙΣΙΑΣ \($0)", lat: 37.9 + Double($0) * 0.01, lon: 23.7) }
    + [StopEntry(id: "8", name: "ΚΗΦΙΣΙΑ", lat: 38.07, lon: 23.81)]
eq(StopSearch.stopHits(kStops, "κηφισια", max: 3).first?.id, "8", "a cap keeps the best")
eq(StopSearch.stopHits(sStops, "σ"), [], "one letter: no stop search")
let lineIds = ["400", "040", "140", "Α1", "Χ95", "1"]
eq(StopSearch.lineHits(lineIds, "40"), ["040", "400"], "«40» finds 040 first")
eq(StopSearch.lineHits(lineIds, "040"), ["040", "400"], "«040»")
eq(StopSearch.lineHits(lineIds, "a1"), ["Α1"], "Latin look-alike")
eq(StopSearch.lineHits(lineIds, "x95"), ["Χ95"], "x95")
eq(StopSearch.lineHits(lineIds, "syntagma"), [], "a word is no line")
eq(StopSearch.lineHits(["01A", "01", "10"], "01a"), ["01A"], "Thessaloniki: Latin letter in the id")

// MARK: Favourites merge and city (#36)
let fa = Fav(id: "1", name: "ΣΥΝΤΑΓΜΑ", lines: ["040"])
let fb = Fav(id: "2", name: "ΠΑΠΑΣΠΥΡΟΥ", lines: [])
let fc = Fav(id: "3", name: "ΚΗΦΙΣΙΑ", lines: [])
let phoneP = FavsPayload(v: 1, city: .athens, favs: [fa, fb])
let merged = FavMerge.merge(phone: phoneP, watch: [fc, Fav(id: "1", name: "x", lines: [])], city: .athens)
eq(merged.map(\.fav.id), ["1", "2", "3"], "phone first, then watch-only")
eq(merged.map(\.fromPhone), [true, true, false], "phone entries are fixed")
eq(merged.first?.fav.lines ?? [], ["040"], "phone's line filter wins")
eq(FavMerge.merge(phone: nil, watch: [fc], city: .athens).map(\.fav.id), ["3"], "no phone")
eq(FavMerge.merge(phone: phoneP, watch: [fc], city: .thessaloniki).map(\.fav.id), ["3"], "phone favourites of another city hidden")
eq(FavMerge.add([fc], fc), [fc], "no duplicate")
let fullList = (1...FavMerge.maxWatch).map { Fav(id: "\($0)", name: "", lines: []) }
eq(FavMerge.add(fullList, Fav(id: "99", name: "", lines: [])).count, FavMerge.maxWatch, "cap")
eq(FavMerge.prune([.athens: [fb, fc], .thessaloniki: [fb]], phone: phoneP), [.athens: [fc], .thessaloniki: [fb]], "phone takes over")
let wm: [City: [Fav]] = [.athens: [fc], .thessaloniki: [fb]]
eq(WatchFavsFormat.decode(WatchFavsFormat.encode(wm)), wm, "watch favourites round trip")
eq(WatchFavsFormat.decode(Data("junk".utf8)), [:], "junk → none")
eq(WatchFavsFormat.decode(Data(#"{"v":2,"cities":{"athens":[{"id":"1"}]}}"#.utf8)), [:], "other version → none")
eq(WatchFavsFormat.decode(Data(#"{"v":1,"cities":{"athens":[{"id":"bad id!"},{"id":"5","name":"Α\u0007Β"},{"id":"5"},7],"rome":[{"id":"1"}]}}"#.utf8)),
   [.athens: [Fav(id: "5", name: "ΑΒ", lines: [])]], "watch favourites validated")
eq(CityChoice.pick(manual: nil, phone: nil, lastFix: nil), .athens, "default Athens")
eq(CityChoice.pick(manual: nil, phone: nil, lastFix: .thessaloniki), .thessaloniki, "last Nearby fix")
eq(CityChoice.pick(manual: nil, phone: .athens, lastFix: .thessaloniki), .athens, "phone's city")
eq(CityChoice.pick(manual: .thessaloniki, phone: .athens, lastFix: .athens), .thessaloniki, "picked on the watch")
let oldFormat = try! JSONSerialization.data(withJSONObject: [["ΣΥΝΤΑΓΜΑ", 37.9755, 23.7348, "A1"]])
check(StopIndexParser.decodeCompact(oldFormat) == nil, "old cache format → rebuilt")
check(StopIndexParser.decodeCompact(Data(#"{"f":1,"s":[["A",37.9,23.7,"A1"]]}"#.utf8)) == nil, "other format number → rebuilt")

// MARK: Complication timeline

let cached = StopArrivals(city: .athens, stopId: "340098", name: "ΠΑΠΑΣΠΥΡΟΥ", arrivals: arr, fetchedAt: now)
eq(FreshnessRule.freshness(fetchedAt: now + 1, lastRequestFailed: false, now: now), .none, "clock rollback")
eq(ComplicationTimeline.slots(cached, lines: [], now: now - 1, nowWord: "now").map(\.line), [nil], "future cache → —")
let huge = Data(#"{"arrivals":[{"line":"A","at":1e100},{"line":"B","eta_s":-1e100}]}"#.utf8)
eq(ArrivalsDecoder.decode(huge, city: .athens, stopId: "1", now: now)?.arrivals.map(\.at),
   [now, now + ArrivalsDecoder.maxEta], "clamp before converting to Int")
let slots = ComplicationTimeline.slots(cached, lines: ["040", "137"], now: now, nowWord: "τώρα")
eq(slots.first?.line, "040", "first slot → next bus")
eq(slots.first?.minutes, "3′", "first slot minutes")
eq(slots.first(where: { $0.date == now + 240 })?.line, "137", "after the first bus leaves, the next one")
eq(slots.last?.line, nil, "ends with —")
check(slots.last!.date <= now + 20 * 60, "— by 20 min")
check(zip(slots, slots.dropFirst()).allSatisfy { $0.date < $1.date }, "dates increase")
let old = StopArrivals(city: .athens, stopId: "1", name: nil, arrivals: arr, fetchedAt: now - 1300)
eq(ComplicationTimeline.slots(old, lines: [], now: now, nowWord: "now").map(\.line), [nil], "old data → —")
eq(ComplicationTimeline.slots(nil, lines: [], now: now, nowWord: "now").map(\.line), [nil], "no data → —")

// MARK: Shared store

let suite = "staseis.watch.tests.\(getpid())"
let ud = UserDefaults(suiteName: suite)!
let store = SharedStore(defaults: ud)
check(store.favs == nil, "store starts empty")
check(store.saveFavs(p!), "first save changes")
check(!store.saveFavs(p!), "same save does not change")
eq(store.favs, p, "favs round trip")
store.saveArrivals(cached)
eq(store.arrivals(city: .athens, stopId: "340098"), cached, "arrivals round trip")
eq(store.arrivals(city: .thessaloniki, stopId: "340098"), nil, "arrivals keyed by city")
// Two stores on the same defaults stand in for the app and the extension: neither write loses the other's.
let other = SharedStore(defaults: ud)
let athensB = StopArrivals(city: .athens, stopId: "B", name: nil, arrivals: [], fetchedAt: now + 1)
other.saveArrivals(athensB)
store.saveArrivals(StopArrivals(city: .athens, stopId: "C", name: nil, arrivals: [], fetchedAt: now + 2))
check(store.arrivals(city: .athens, stopId: "340098") != nil && store.arrivals(city: .athens, stopId: "B") != nil
      && other.arrivals(city: .athens, stopId: "C") != nil, "writes from two stores both kept")
check(ud.data(forKey: SharedStore.key(.athens, "B")) != nil, "one key per stop")
ud.set(Data("legacy".utf8), forKey: "watch.arrivals.v1")
for i in 0..<30 { store.saveArrivals(StopArrivals(city: .thessaloniki, stopId: "T\(i)", name: nil, arrivals: [], fetchedAt: now + 10 + i)) }
let kept = ud.dictionaryRepresentation().keys.filter { $0.hasPrefix(SharedStore.arrivalsPrefix) }
eq(kept.count, 24, "keeps the newest 24")
check(store.arrivals(city: .thessaloniki, stopId: "T29") != nil && store.arrivals(city: .athens, stopId: "340098") == nil, "oldest dropped")
check(ud.object(forKey: "watch.arrivals.v1") == nil, "legacy blob removed")
store.saveArrivals(StopArrivals(city: .athens, stopId: "late", name: nil, arrivals: [], fetchedAt: now + 4000))
check(store.arrivals(city: .thessaloniki, stopId: "T0") == nil && store.arrivals(city: .athens, stopId: "late") != nil, "older than 1 h dropped")
ud.removePersistentDomain(forName: suite)

print("\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
