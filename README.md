# Στάσεις (athens-transit-app)

<a href="https://deepwiki.com/angelospk/athens-transit-app"><img src="https://deepwiki.com/badge.svg" alt="Ask DeepWiki"></a>

Flutter app for live public transport across **30 Greek cities** (Athens, Thessaloniki and 28
`citybus.gr` cities): live buses and trains on the map, stop arrivals, multi-modal trip planning
with Athens Metro station exits, offline timetables and maps, and background alerts & trip mode that
keep running with the app closed. Android and iOS, plus standalone Wear OS and Apple Watch apps.

<p>
  <img src="docs/screenshots/line.png" width="210" alt="Line 040 rail with live buses and stops">
  <img src="docs/screenshots/bus.png" width="210" alt="Live bus card on the map with speed, delay and next stops">
  <img src="docs/screenshots/route.png" width="210" alt="Route screen with M1/M2 rail, transfer and OSM Athens Metro station exit">
</p>
<p>
  <img src="docs/screenshots/trip.png" width="210" alt="Trip Focus Mode on the map with step-by-step guidance">
  <img src="docs/screenshots/menu.png" width="210" alt="App menu with city picker, planner, alerts, widgets, stats and about">
  <img src="docs/screenshots/about.png" width="210" alt="About screen with version, in-app feedback with screenshot and What's New">
</p>

Line rail · live bus · route with metro exit · trip focus mode · menu · about & feedback (Android
emulator `qa36`, current `main`).

## What it does

- **30 Greek cities**: Athens (OASA buses and trolleys, STASY metro and tram, Hellenic Train
  suburban rail), Thessaloniki (OASTH), and 28 `citybus.gr` cities — with a city picker, per-city
  favourites and clear service-capability notes.
- **Home & map**: full-screen MapLibre vector map with live vehicles moving smoothly along their
  routes, coloured by delay with live quality rings; metro, tram and suburban stations with next
  trains; «Κοντά σου» and «Αγαπημένα» sheet plus smart cards («Γυρνάς σπίτι», «Πάμε δουλειά»).
- **Stops, lines & buses**: 2-tap stop → bus flow with starred lines first; unified line rail
  («Στάσεις και λεωφορεία τώρα») showing live buses in place among stops, slow-stretch halos, 7-day
  service quality bars, and daily schedules with missed runs («Δεν ξεκίνησαν»); bus card with
  position age, live vs typical speed, delay, and next stops.
- **Διαδρομή (planner) & Trip Mode**: bus, metro, tram, suburban rail and transfers with list and
  timeline views, walking directions, and **Athens Metro station exits** from OpenStreetMap (60
  stations, 175 exits). «Ακολούθησε τη διαδρομή» follows the trip step by step on the map and in the
  background (Android Live Card & iOS Live Activity, vibrations at key moments, missed-bus handling,
  online or offline).
- **Alerts that run with the app closed**: minutes or stops before the bus, «Φύγε εγκαίρως» from
  your position, «Πες μου και αν αργεί», weekly rules, a lock-screen live card, «Πού κατεβαίνω;»,
  «Πες μου πότε να κατέβω», and last-bus reminders.
- **Offline mode**: downloaded timetables for starred lines and cached city map tiles, single-line
  offline bar, and estimated vehicle positions (`~`) for up to 30′ without a network.
- **Widgets, watches & feedback**: Android home-screen widgets («Η στάση μου», «Γυρνάς σπίτι»),
  standalone Wear OS and Apple Watch apps with tiles/complications, network statistics, and in-app
  «Σχετικά» with version, «Τι νέο» from GitHub Releases, and feedback with screenshot & scrubbed
  diagnostics.

Changes per version: [CHANGELOG.md](CHANGELOG.md). Manual test list: [docs/TEST-CHECKLIST.md](docs/TEST-CHECKLIST.md).
Store submission package: [docs/store/SUBMISSION.md](docs/store/SUBMISSION.md).

Sibling projects:

| Repo | Local path | What |
|---|---|---|
| [staseis-map](https://github.com/angelospk/staseis-map) | `~/athens-transit-map` | Web map (`staseis.gr` / `bus.haroldpoi.dev`), feedback Apps Script, push bot and `trips.json` / `metro.json`. |
| [staseis-rt](https://github.com/angelospk/staseis-rt) | `~/athens-transit-rt` | Go backend (`transit.haroldpoi.dev`), `/v2` API, planner, daily stats and `docs/CONTRACT.md` / `docs/QUALITY.md`. |

## Install

Signed APKs are on the [releases page](https://github.com/angelospk/athens-transit-app/releases):

- **Release builds (`v*`)**: `arm64-v8a` for most phones, `armeabi-v7a` for older ones, `universal`
  when unsure. Built by `.github/workflows/release.yml` on `v*` tags (the tag message becomes the
  release notes).
- **Staging builds (`dev-*`)**: built automatically on every push to `main` (`.github/workflows/staging.yml`)
  as **Στάσεις dev** (`gr.staseis.app.dev`), installing alongside the released app. Works with
  Obtainium (enable prereleases, filter titles `^Στάσεις dev`).

Release certificate SHA-256: `1F:D3:91:FC:BA:70:5F:B3:A6:48:F1:4D:D6:55:B0:AB:10:BF:BC:6F:95:09:5C:EC:CE:1C:3C:AD:90:B5:A7:63`.
The signing key is not in the repo: CI reads `ANDROID_KEYSTORE_B64` / `ANDROID_KEYSTORE_PASSWORD`,
and local builds read `~/.config/athens-transit-app/key.properties` (without it, release builds use
the debug key).

## Data

- **Live & planner (`/v2` and `/v1`)**: `https://transit.haroldpoi.dev` (Athens) and
  `https://transit-thess.haroldpoi.dev` (Thessaloniki) — live vehicle tiles, per-line live feeds,
  schedules, rail/suburban departures, municipal lines, `/v2/plan`, and daily stats.
  API reference: [docs/API.md](https://github.com/angelospk/staseis-rt/blob/main/docs/API.md).
- **Static & stop indexes**: `https://angelospk.github.io/staseis-rt/static/v1/` (lines, shapes,
  stops), `https://bus.haroldpoi.dev/trips.json` & `metro.json`, and bundled `assets/metro_exits.json`
  (Athens Metro station exits from OpenStreetMap, ODbL).
- **Map**: OpenFreeMap vector styles (OpenStreetMap data) rendered with MapLibre, with optional
  offline tile caching.

Static files, offline timetables and the last live copy of each line are cached on disk; without a
network the app falls back cleanly to estimates (`~`).

## Layout

- `lib/core/` — pure Dart, unit-tested: city registry, models, geometry, smooth motion, ETA from
  typical speeds, nearby stops, planner & route steps, metro exits, service quality, alert rules,
  and the pure trip-mode engine (`trip_run.dart`).
- `lib/data/` — HTTP client with scrubbed diagnostics (`diag.dart`), disk cache, offline packs &
  map caching, GitHub releases & feedback submission, saved state, live polling.
- `lib/background/` — foreground service & iOS background location (`service.dart`, `trip_bg.dart`,
  `trip_location.dart`), alarms, Android home-screen widgets (`widget.dart`) and watch sync.
- `lib/ui/` — screens and sheets (map, stop/line/bus panels, planner & route screen, trip focus
  mode, alerts, stats, settings, about & feedback).
- `packages/live_card/` & `ios/StaseisLive/` — Android Live Update card and iOS ActivityKit Live
  Activity.
- `android/wear/` & `ios/StaseisWatch/` — standalone Wear OS and Apple Watch apps.
- `integration_test/` & `tool/e2e.sh` — end-to-end Android emulator scenarios against a fake Dart
  backend (`E2E_VIDEO=1` records `.mp4` demos).

## Run & Test

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

End-to-end tests on Android emulator (`qa36` AVD):

```bash
tool/e2e.sh
E2E_VIDEO=1 tool/e2e.sh integration_test/planner_test.dart
```

Android builds require JDK 21 (`flutter config --jdk-dir <jdk21>`).
