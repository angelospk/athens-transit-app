# Έλεγχος νέου υλικού · 13/12/2026

Αντικαθιστά τον προηγούμενο έλεγχο καρέ χαμηλής ανάλυσης.

## Νέες αποδείξεις

- Εγκατάσταση Mi 8 στο MacBook: dev-89, `install -r` → Success.
  Επαληθεύτηκαν package/versionCode/versionName/lastUpdateTime· λεπτομέρειες
  στο `campaign/updates.md`. Δεν παρουσιάζεται ως δοκιμή GPS/push/widget.
- Νέα PNG 1080×2400 απευθείας από Android emulator, με E2E fake backend.
  Γραμμή, λεωφορείο ανάμεσα στις στάσεις, planner, timeline, βήματα,
  παρακολούθηση, στάση με τέσσερις γραμμές και Αγαπημένα.
- Ο capture runner εκτελεί τρία σενάρια με assertions. Η στάση απαιτεί
  τουλάχιστον τέσσερα ArrivalRow. Δεν αρκείται στην εμφάνιση ενός panel.
- Οι δοκιμαστικές ενδείξεις αφής σβήνουν με πραγματικά repaint πριν τη λήψη.
  Δεν γίνεται retouch του PNG. Η αρχική λήψη με σταυρό δεν χρησιμοποιείται.
- Τα ίδια τα E2E κλείνουν τον emulator που ξεκίνησαν. Ελέγχεται ξανά η
  λίστα συσκευών μετά το τέλος.
- Web: νέες live λήψεις της 040 με ενεργά οχήματα και ανοιχτό επταήμερο.
  Πραγματικές τιμές και κενά δεδομένων, χωρίς αλλαγή DOM για κατασκευή UI.
- 10 τελικά PNG Play, 1080×1920 RGB. Η οθόνη έχει μικρότερο πλάτος 700px,
  δεν γίνεται μεγέθυνση. Το ίδιο μπλε και Commissioner με τις παλιές
  συνθέσεις του Claude. Ολόκληρη οθόνη, χωρίς τεχνητές μεταφράσεις.
- 11 posts: έως 269 χαρακτήρες μαζί με αρίθμηση (URLs 23 χαρακτήρες· το
  emoji του πρώτου post δεν πλησιάζει το όριο). Περιέχουν σαφή διάκριση
  μέσης αναμονής, προγράμματος και πρόβλεψης· αναφορά TCQSM/DOI.
- Store πλήρεις περιγραφές: Play EL 2335, EN 2042· iOS EL 2263, EN 1978,
  με τελικό newline. Κάτω από 4000, ταυτόσημες με το listing.md.
- Δεν άλλαξε κώδικας του app στο `lib/`. Άλλαξαν υλικό, κείμενα και capture
  tooling. Δεν έγινε νέο release ή υποβολή σε store. Δεν χρειάζεται πλήρες
  unit/widget suite για τις αλλαγές κειμένου και εξαγωγής εικόνων.
- Το νέο iPhone screenshot set δεν υπάρχει. Τα Android PNG δεν προτείνονται
  για ανέβασμα ως iPhone. Τα νέα iOS κείμενα παραδίδονται χωριστά.

## Review ledger

| ID | Βαρύτητα | Κατάσταση | Εύρημα / αποτέλεσμα |
|---|---|---|---|
| O1 | minor | fixed | Οι παλιές λήψεις ήταν καρέ 540×1200 με φτωχή κίνηση. Νέες απευθείας λήψεις 1080×2400 και τέσσερις ενεργές γραμμές στη στάση. |
| O2 | minor | fixed | Σταυρός αφής του Flutter test binding πάνω στη λήψη βημάτων. Κοινός capture helper προκαλεί repaint πριν από κάθε λήψη, ώστε να σβήνει η ένδειξη στην πηγή. |
| O3 | factual | fixed | Ο δοκιμαστικός κωδικός στάσης αντικαταστάθηκε από τον πραγματικό 060810, ελεγμένο στο v2 API. |
| O4 | factual | fixed | Οι 28 πόλεις δεν παρουσιάζονται ως προσθήκη μετά την 8/11. Η αναμονή ομοιόμορφης υπηρεσίας δεν παρουσιάζεται ως πρόγραμμα. |
| O5 | factual | fixed | Τα stale statements για pending πρώτη διαθεσιμότητα αντικαταστάθηκαν από τον σημερινό έλεγχο των δημόσιων stores. Η πρόσβαση στους λογαριασμούς δεν θεωρείται δεδομένη. |
| D1 | — | passed | Impeccable detect στο τελικό slides.html: κανένα primary finding. |

| CR1 | nit | declined | Το `captured_date` είναι σταθερό για τη συγκεκριμένη, χρονολογημένη καμπάνια. Αυτόματη χρήση του εργαλείου σε μελλοντικές καμπάνιες μένει εκτός scope· για άλλη ημέρα πρέπει να αλλάξει η ημερομηνία/φάκελος. |
| CR2 | info (review: major question) | disagreed | Το `service_day` δεν καταναλώνεται πουθενά στο `lib/` (`rg service_day\|serviceDay lib`). Το parser `lib/core/plan.dart:124` χρησιμοποιεί depart_at/arrive_at. Το νέο planner E2E πέρασε στις 13/12 με την ίδια απόκριση. |
| CR3 | info (review: major question) | disagreed | Το StopBoard επιλέγει τη ρητή selected λίστα (`lib/data/stop_board.dart:32`), το StopPanel φορτώνει s.lines (`lib/ui/stop_screen.dart:91`). Οι δύο assertions ≥4 ArrivalRow πέρασαν και οι νέες λήψεις δείχνουν και τις τέσσερις γραμμές. |
| CR4 | info (review: major) | disagreed | Ο reviewer διάβασε προσωρινά capture files όσο έτρεχε ο runner. Δεν είναι checked-in (`git ls-files` κενό) και διαγράφηκαν στο finally. Ο τελικός runner ολοκλήρωσε με exit 0 και τα αρχεία δεν υπάρχουν μετά. |

Τελικό CodeRabbit review: `review_completed`, 4 findings, όπως αξιολογήθηκαν
παραπάνω. Οι δυαδικές εικόνες εξαιρέθηκαν από τον reviewer και ελέγχθηκαν
οπτικά από τον owner. Η πρώτη απόπειρα review τερματίστηκε με exit 143· η
δεύτερη ολοκληρώθηκε με exit 0. Δεν παραμένει επιβεβαιωμένο blocking finding.

Τελικές εντολές: capture runner **3/3 passed**, analyzer των δύο capture
helpers **0 issues**, Python compile, Impeccable detect και diff check
πέρασαν. Το `adb devices` μετά τη λήξη δεν δείχνει emulator.

Οι μετρήσεις Android είναι συνθετικές και επισημαίνονται πάνω στη σύνθεση,
στο post 9 και στις σημειώσεις μέσων. Οι μετρήσεις web είναι live της 13/12,
και το στατιστικό παράδειγμα αφορά την 11/12. Το νήμα παραμένει προσχέδιο.

## Neon copy review · final owner check

Neon (gemini-4-neon, medium) revised the launch thread and all four store
descriptions. Owner reviewed each change and corrected live-coverage and
time-interval wording. The current thread has 11 posts, 212–271 weighted
characters with numbering, URLs/domain at 23 and emoji at 2. Current copy
lengths including final newline: Play EL 2585, EN 2298; iOS EL 2513, EN 2234.
Play listing blocks match the standalone files exactly. This supersedes
the previous copy counts. Decisions are in `campaign/neon-review.md`.
No images, app code, store submissions or published posts changed.

## App-first revision requested by Angelos

The final thread now has 12 posts (160–271 weighted characters). App and
everyday use lead: stop arrivals/favourites, a dedicated Android-widget
post, journey planning, trip following/alerts, offline use and saved places.
Quality is reduced to two posts; TCQSM is a short citation within one of
them. This supersedes the earlier 11-post structure. Widget claims were
checked against WidgetsScreen and StopWidgetProvider. No new widget image
exists; post 4 is text-only. Media assignments and synthetic-data notes
were updated for the final numbering. No app UI or screenshots changed.
The user explicitly authorized publishing via their Brave on the MacBook
in a new thread after this revision. Publication must be verified there;
this document records authorization, not a successful post.
