# Watch apps (Wear OS, Apple Watch)

Two native watch apps live next to the phone app: `android/wear` (Kotlin, Compose for Wear OS) and
`ios/StaseisWatch` + `ios/StaseisWatchWidgets` (SwiftUI, WidgetKit). They share no code with Flutter.

## Decision: standalone, the phone only syncs favourites

- **The watch fetches the arrivals itself** from `GET {api}/v1/stops/{id}` (server-computed live
  arrivals, every city; Cloudflare caches it for 15 s, so watch traffic does not reach OASA). It works
  on the watch's own Wi‑Fi/LTE, with the phone away or off.
- **The phone sends only the favourite stops** (`lib/background/watch_sync.dart`): Android through the
  Wearable Data Layer (`MainActivity.kt`, DataItem `/staseis/favs`), iOS through WatchConnectivity
  (`AppDelegate.swift`, `updateApplicationContext`). The phone app works as before without a watch.
- **Nearest stops** are computed on the watch from the stop index (`staseis.gr/trips.json`: the stops
  `s` and, from `l`, the lines of each stop; refreshed weekly with ETag, in the background). The position never leaves the watch; only the stop id
  being looked at goes to the server, as with the phone.
- **Without the phone app** (#36) the watch does everything on its own: search, favourites, lines, the
  tile and the complication. See [Standalone use](#standalone-use-36).
- **Alerts** ("the bus is coming") reach the watch through the system: Android bridges phone
  notifications that are not local-only to Wear OS; iOS mirrors iPhone notifications to the Watch when
  the iPhone is locked. The ongoing live card stays on the phone (Android does not bridge ongoing
  notifications).

Why not companion-only (the phone fetches and relays)? It breaks when the phone is away, doubles the
battery cost (two radios), and needs much more sync code on both platforms. Why not the phone's own ETA
engine (`lib/core/eta.dart`)? It needs per-line shapes and live vehicles; the backend already computes
the same arrivals per stop.

## Standalone use (#36)

For users who never pair a phone that runs Στάσεις. Both watches have the same screens and rules.

- **Home**: Αγαπημένα, Αναζήτηση, Κοντά μου, and «Πόλη · Αθήνα».
- **Search** (local, no request): a stop by name, in Greek or Greeklish («syntagma», «kifisia»), ranked as on
  the phone (`lib/core/nearby.dart` `stopHits`: the name starts with it, a word starts with it, then the
  name has it; each side of the road is its own hit, with «προς …» from `trips.json` `d` to tell them
  apart); a line by number («40» finds 040 first; Latin look-alikes: «a1» = Α1). Wear: system keyboard /
  voice (RemoteInput); watchOS: a text field (dictation, Scribble, keyboard). Not by the code on the stop
  sign: the stop index has only GTFS ids, the code comes only with `/v1/stops/{id}`.
- **Favourites on the watch**: a star on the stop screen. **Merge rule**: the list is the phone's favourites
  for the city first (phone order, with the phone's line filter), then the stops added on the watch that the
  phone does not have. A phone favourite cannot be removed on the watch («Αγαπημένη στο κινητό»): the phone
  owns it. When the phone sends a stop that was added on the watch, the phone's entry takes over and the
  watch's copy is dropped (so removing it on the phone later removes it everywhere). Watch favourites stay
  on the watch (no watch → phone sync), per city, at most 20. The tile / complication show the first of
  the merged list.
- **Lines**: from a stop (its arrivals or its «Γραμμές» list) or from search. The stops in order for one
  direction («προς ΣΥΝΤΑΓΜΑ»; directions by last stop as `lib/core/directions.dart`), with «Αντίθετη
  κατεύθυνση»; opened from a stop, it shows the route through that stop and brings the stop to the
  middle. A stop opens its arrivals. The order comes from the stop index (`l`); live, the stop each bus heads
  to (`next_stop_id`) from `GET {api}/v1/lines/{line}` (~1 KB): one request per open line screen, only while
  it is visible and the screen is on, at the server's `next_update_at` (at least 30 s, at most 120 s),
  back-off 30 → 60 → 120 s. Never one request per stop of the line. Like opening a line on the phone or the
  web, it raises that line's OASA polling for ~10 min.
- **Cities**: all 30 of the phone (Athens, Thessaloniki, the 28 citybus.gr cities; API `https://staseis-rt.haroldpoi.dev/{code}`,
  stop index `https://staseis.gr/trips-{slug}.json`). The lists are generated from `lib/core/city.dart`:
  `dart run tool/gen_watch_cities.dart` rewrites the marked blocks in `Model.kt` and `City.swift`;
  `test/watch_cities_test.dart` and `CityListTest.kt` fail on drift. A timetable-only city (Drama, Kastoria...)
  is on the watch too: stops and arrivals from the timetable work; there are no vehicles. Nearby picks the
  city whose box holds the fix and whose centre is nearest (the Athens box holds Salamina and Chalkida).
- **City**: the city picked on the watch, else the city of the phone's favourites, else the city of the last
  Nearby fix (only the city is kept, never the position), else Athens. Favourites, search and lines follow it.
- **Empty favourites**: «Βρες μια στάση και πάτα ☆ …» with Search and Nearby, not «open the phone».
- **Stop index cache**, format 3 (old files are removed): per stop its lines and «προς …» (`d.s`, `d.n`),
  and per line variant its stops in order as stop ids, with its headsign (`d.h`). Wear: two TSV files in
  app storage; watchOS: one compact JSON in Caches.

Deferred: search by stop-sign code (needs the code in `trips.json`), watch → phone favourites sync (a new
bridge contract), alerts on the watch on its own (background polling and a notification permission; the
phone's alerts still reach the watch), the planner, metro and rail.

## Payload (phone → watch), version 1

```json
{"v":1,"city":"athens","favs":[{"id":"340098","name":"ΠΑΠΑΣΠΥΡΟΥ","lines":["040","137"]}]}
```

`id` is the GTFS stop id from the stop index (`stopIdOf`: same name within 200 m). At most 20 stops,
12 lines each. No home/work places, no coordinates. The watches treat it as untrusted (version, city
enum, id/name/line patterns and lengths): a bad entry is skipped, a bad version/city/shape keeps the
previous list. The phone already leaves out what would fail (`watchPayload`). iOS keeps the last payload
and sends it again when the watch app gets installed.

## Refresh and battery

- Stop screen: on appear, then every 30 s while visible; stops in ambient/background. Back-off 30 → 60 →
  120 s after failures.
- Favourites list: every 60 s, at most 4 visible stops, 2 requests at a time.
- Line screen: `/v1/lines/{line}` at `next_update_at` (30–120 s) while visible; stops in ambient/background.
  Search and the stop / line lists from the index make no request.
- Tile / complication: ~15 min, from cache, with entries from the next arrivals' times so the minutes roll
  without a fetch; `—` after the last known arrival or when the data is older than 20 min.

## Security and privacy

HTTPS only (Wear: cleartext off + network security config; watchOS: no ATS exceptions, ephemeral
URLSession). Hosts are hardcoded; the synced city is an enum, never a URL. Wear permissions: INTERNET and
location (asked only on the Nearby screen; only the city of a fix is stored); no background location, no boot, no notifications
permission. watchOS: location "when in use"; each watch target has its own `PrivacyInfo.xcprivacy`. No
accounts, analytics, crash SDKs or device ids. Delay badges follow the levels in the backend's
`docs/QUALITY.md` (sparse vehicle level: > 300 s worse, > 600 s much worse).

## Ids

| | id |
|---|---|
| iPhone app (unchanged, iPhone-only) | `gr.staseis.app` |
| Watch app | `gr.staseis.app.watchkitapp` |
| Watch widgets | `gr.staseis.app.watchkitapp.widgets` |
| App Group (watch app ↔ widgets) | `group.gr.staseis.app` |
| Wear OS | `gr.staseis.app` (same as the phone: the Data Layer needs the same package and signing key; `.dev` with `-P staging=true`) |

## Recovery and sync ordering

The phone resolves only the latest city and favourites, serializes native writes and
retries unsuccessful delivery on the next resume or store change. Clearing the last
stop works offline without loading an index. A successful write means the platform
accepted the snapshot, not that a watch is online. Wear ignores a startup read
superseded by a listener event. The Apple sender also retries its latest context on
activation or pairing changes. No credentials or location are transferred.

A failed request or undecodable body keeps the last good rows with their original
timestamp. The stop screen marks them offline. The watches reject future-dated
snapshots after a clock correction, including in tiles and complications. Both
platforms reject HTTP redirects before sending another request.
