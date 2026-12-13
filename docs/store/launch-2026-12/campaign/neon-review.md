# Neon Copy Review Ledger · 2026-12-13

## Scope & Files Updated

- [thread.md](thread.md) (11 posts revised; companion media notes untouched)
- [play-el.txt](../copy/play-el.txt), [play-en.txt](../copy/play-en.txt), [ios-el.txt](../copy/ios-el.txt), [ios-en.txt](../copy/ios-en.txt)
- [listing.md](../../listing.md) (synced the two Google Play full-description blocks to match `play-el.txt` and `play-en.txt` verbatim; titles, short descriptions, keywords, promotional text, and iOS diff notes left untouched)

## Main Edits & Rationale

### X Thread (`thread.md`)
- **Stronger hook & continuation (1/11–2/11):** Brought the first public app release (Android & iPhone after a month of work) forward in `1/11` instead of burying it after generic phrasing, and replaced the translated-sounding closer («Πάμε μια βόλτα 🧵») with «Τι μπήκε 🧵». In `2/11`, clarified «σε 30 πόλεις, μαζί με τις 28 που προστέθηκαν στις 8/11» so newcomers know the total without implying the 28 cities are newly announced today.
- **Concrete rider language (3/11, 4/11, 6/11, 8/11, 9/11):**
  - `3/11`: Specified «Στη λίστα στάσεων κάθε γραμμής» and replaced «τρέχει νωρίτερα ή αργότερα από το πρόγραμμα» with «τι καθυστέρηση έχει» to avoid implying schedule comparison on frequent lines where live badges reflect headway gaps.
  - `4/11`: Switched «δύο λεωφορεία μαζί» to natural Greek rider phrasing «δύο λεωφορεία κολλητά και μετά κενό».
  - `6/11`: Added the rider-side motivation for why sparse lines use a different metric («δεν σε νοιάζει τόσο η ομοιομορφία, όσο αν φεύγει στην ώρα του το δρομολόγιο»).
  - `7/11`: Opened with «Δεν τα έβγαλα από το κεφάλι μου:» for a more human indie-developer voice while keeping the TCQSM 4th ed. citation and DOI intact.
  - `9/11` & `11/11`: Tightened everyday phrasing («πού μπαίνεις» instead of «πού επιβιβάζεσαι») and kept the open-source / ongoing-improvement invitation grounded in real rider examples.
- **Anti-slop pass:** Avoided corporate/hype vocabulary, invented personal anecdotes, and em-dash overuse.

### Store Copy (`play-*.txt`, `ios-*.txt`, `listing.md`)
- **Intro hook:** Surfaced «δωρεάν, χωρίς διαφημίσεις και χωρίς λογαριασμό» / «free, with no ads and no account» in the opening lines where store visitors read first.
- **Feature clarity:** Added buses-between-stops (qualified with live-data availability) under `YOUR STOP AND LINE`, explicit `(όχι το πρόγραμμα)` / `(not the published timetable)` and frequent-vs-sparse framing under `HOW YOUR LINE IS RUNNING`, and concrete departure/arrival times + step-by-step boarding/transfer/alighting under `FROM A TO B`.
- **Open source & privacy:** Framed `OPEN SOURCE` as an independent project improving from real-world use without promising fixed release cadences. Left `PRIVACY`, legal/operator disclaimers, and platform-specific alert/widget caveats intact.

## Factual Checks & Objections / Open Notes

1. **`3/11` schedule-comparison nuance (resolved):** The previous draft said «αν κάποιο τρέχει νωρίτερα ή αργότερα από το πρόγραμμα» for buses on a line. Per `athens-transit-rt/docs/QUALITY.md`, live vehicle levels on frequent lines compare headway gap against usual headway (not schedule). Softened to «τι καθυστέρηση έχει» to stay accurate alongside `buses.png` / `web-line.png`.
2. **Store build vs dev screenshots (pre-existing note in `updates.md`):** As noted in `updates.md`, the live store binaries may lag behind the latest dev commits shown in screenshots. Before updating Play/App Store descriptions, verify that the shipped store binary includes the quality history and step-by-step features described.
3. **App Store promotional text & short descriptions:** Left untouched per scope, as they are already concise and accurate.

## Character Count & Link Verification

- **X thread (`thread.md`):** All 11 posts pass `<= 280` weighted chars (URLs = 23, `staseis.gr` = 23, emoji = 2, including `N/11 ` numbering): range **212–271** weighted chars. All 5 required links (DOI, Play Store, App Store, `staseis.gr`, GitHub) verified present.
- **Store descriptions (`<= 4000` chars):** `play-el.txt` (2578), `play-en.txt` (2297), `ios-el.txt` (2506), `ios-en.txt` (2233). `listing.md` Play EL/EN blocks match `play-el.txt` / `play-en.txt` verbatim.

## Owner verification after Neon

- Accepted the stronger launch hook, rider language, trip descriptions and open-source invitation.
- Narrowed post 2: 30-city coverage does not imply live GPS in every city.
- Removed ambiguous “delay” from post 3: frequent-line quality measures observed gaps, not timetable delay.
- Corrected Greek store copy from spatial “distances” to temporal “intervals”.
- Replaced the defensive research opener with a direct personal attribution.
- Rechecked all 11 posts with URLs/domain=23, emoji=2 and numbering: 212–271 weighted characters. All four descriptions remain below 4000; Play listing blocks match exactly.

## Subsequent user direction

Angelos requested more app/widget emphasis and less research. Owner
restructured the thread to 12 posts, with a dedicated Android-widget
post and two quality posts. The Neon phrasing remains the starting point;
the final structure is an owner revision, not a second Neon review.
All 12 final posts pass the 280-character limit (160–271 weighted).
