# Phone test feedback, 2026-12-04 (Harold, Mi 8, dev-49, Ηράκλειο)

Raw notes from the #64 run. Not yet issues; becomes issues and mockups when the run ends.

## Missing in the citybus.gr cities
- Alerts, line statistics, planner: all off for citybus cities (`lib/core/city.dart`, `City.citybus`:
  `plan = false, alerts = false, stats = false`). Harold wants the same features as Athens.
  Needs a backend check first: arrivals for the alert service, quality day files, `/v2/plan` per city.
- Line speed sheet opens and says «Δεν υπάρχουν μετρήσεις για τη γραμμή» (`lineSpeedNoData`).
- Heraklion 12: the map shows a branching route. The backend has 5 patterns, all direction 1, all
  ending at ΕΛΜΕΠΑ (from Αεροδρόμιο ×2, Καλλιθέα–Κατσαμπά, Καλλιθέα–Αλικαρνασσός, Αμνισός). The
  card offers only 2 choices (by terminus). Needs a variant choice.

## Bus card (mockups wanted)
- Today: one dropdown with all vehicle details, then next stops, then «Πού κατεβαίνω».
- Wants: next stops first; position and statistics visible; run/timetable details small or folded
  (undecided). Maybe «Είμαι μέσα» first, then «Πού κατεβαίνω».

## Line card (mockups wanted)
- Likes the top part («τώρα» and the runs).
- The buses section after it is not recognisable as "the buses".
- «Κενά από το μπροστινό: 11 στάσεις» is unclear. Meaning in code (`busGaps`, line_panel.dart):
  stops between each bus and the bus in front of it.
- Header (back icon, line number, line name) is cut off and looks odd.
- Likes the folded stop list.

## Offline
- Likes the one bar at the bottom.
- «Χωρίς σύνδεση · τελευταία δεδομένα πριν/τώρα»: wants a clear timestamp.
- No vehicles on the map offline: the map looks empty, but stops still give estimated times.
  Undecided: show estimated (faded) vehicles, or none.

## Other
- Android back works as it should. iOS: no back (check the swipe on TestFlight).
- «Χανιόπορτα στάση λεωφορείων 12 · 3′» and «από Χανιόπορτα»: two items, unclear what each is.
  Needs a screenshot.
- Widgets: Harold was checking them.
