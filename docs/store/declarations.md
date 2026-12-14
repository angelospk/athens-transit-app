# Δηλώσεις και σημειώσεις για το review

Πηγή των απαντήσεων: ο κώδικας στις 2026-11-11. Η ακριβής θέση χρησιμοποιείται μόνο τοπικά
(`lib/background/service.dart`). Η εφαρμογή στέλνει στο Tachyon το κείμενο αναζήτησης και το κέντρο και τα όρια της επιλεγμένης πόλης
(`Api.places` στο `lib/data/api.dart`). Τα πλακίδια λεωφορείων (`Api.tile`) δείχνουν την περιοχή του
χάρτη: δηλώνονται ως κατά προσέγγιση θέση. Το Android δεν κρατά αντίγραφο στο cloud
(`android:allowBackup="false"`). Το «Λάθος θέση;» στέλνει αναφορά με έναν τυχαίο κωδικό
εφαρμογής (`Api.sendFeedback`, `lib/core/stopfix.dart`, `lib/data/stopfix_store.dart`). Αν αλλάξει
κάτι από αυτά, ξαναδές αυτό το αρχείο, την πολιτική απορρήτου και το
`ios/Runner/PrivacyInfo.xcprivacy`.

## Google Play · Data safety

- Συλλέγει ή μοιράζεται η εφαρμογή δεδομένα χρηστών; **Ναι**, μόνο με την αναφορά «Λάθος θέση;»
  και την αναζήτηση διευθύνσεων, που τις κάνει ο χρήστης:
  - **App activity → Other user-generated content**: η αναφορά (στάση, το σημείο που έδειξε στον
    χάρτη, έκδοση εφαρμογής και λειτουργικού). Collected, **όχι** Shared (το Google Apps Script
    είναι service provider μας). Προαιρετικό. Σκοπός: App functionality. Όχι ephemeral.
  - **Device or other IDs**: ο τυχαίος κωδικός της εφαρμογής (12 hex, `stopfix.dev`). Collected,
    όχι Shared, προαιρετικό, App functionality. Δεν είναι το Android ID ούτε advertising ID.
  - **Location → Approximate location**: Collected, όχι Shared, **υποχρεωτικό** (ο χάρτης το
    κάνει μόνος του), σκοπός App functionality, όχι ephemeral. Τα πλακίδια λεωφορείων (περίπου
    5 × 5 χλμ.) ακολουθούν τον χάρτη, που ανοίγει στη θέση του χρήστη, και τα logs μας τα κρατούν
    με την IP 14 ημέρες. Η Google ορίζει approximate location κάθε περιοχή από 3 τ.χλμ. και πάνω.
  - **Location → Precise location**: Collected, όχι Shared, προαιρετικό, App functionality,
    **ephemeral: Ναι** (2026-12-03, #38). Η «Διαδρομή» στέλνει στο `/v2/plan` την αρχή και το
    τέλος, στο κέντρο ενός κελιού ~250 × 250 μ. (`approxPoint`, `lib/data/store.dart`), και όταν η
    αρχή είναι «Η θέση μου». Η Google λέει precise κάθε περιοχή κάτω από 3 τ.χλμ., άρα αυτό είναι
    precise. Ο backend δεν γράφει τα αιτήματα στα logs (το `atrt` καταγράφει μόνο μετρητές, έλεγχος
    2026-12-03), άρα η επεξεργασία είναι ephemeral. Το ακριβές GPS δεν φεύγει ποτέ από τη συσκευή.
    Το σημείο της αναφοράς «Λάθος θέση;» είναι η θέση της στάσης που δείχνει ο χρήστης, όχι η θέση του.
  - **App activity → In-app search history**: το κείμενο της αναζήτησης διευθύνσεων φεύγει από το
    κινητό προς τον δικό μας διακομιστή Tachyon μέσω Cloudflare. Collected, **όχι Shared**
    (η Cloudflare παρέχει τη μεταφορά), προαιρετικό, σκοπός App functionality. Δεν θεωρούμε
    την επεξεργασία ephemeral χωρίς επιβεβαίωση για όλη τη διαδρομή του αιτήματος.
    Το ίδιο δηλώνει και η Apple («Search History») και το `PrivacyInfo.xcprivacy` (έλεγχος 2026-11-16).
- Κρυπτογράφηση κατά τη μεταφορά: **Ναι** (μόνο HTTPS).
- Διαγραφή δεδομένων: ο χρήστης ζητά διαγραφή των αναφορών του από την επαφή της πολιτικής απορρήτου.
  Όλα τα άλλα μένουν στο κινητό και σβήνονται με την απεγκατάσταση ή το «Διαγραφή όλων».

## Google Play · Foreground service (Play Console → App content)

Η εφαρμογή ξεκινά foreground service μόνο όταν ο χρήστης ορίζει ειδοποίηση. Βίντεο (55 s, YouTube):
https://youtube.com/shorts/0Y5P6Zeynyg . Δείχνει: στάση → «Ειδοποίησέ με» → η μόνιμη ειδοποίηση εμφανίζεται →
κλείσιμο εφαρμογής → η ειδοποίηση «έρχεται σε 5′».

**dataSync**:
> The user sets an alert for a bus at a stop. While the alert is active, the service checks live arrival
> times (a 10-second tick, each line fetched when its data is due) and posts a notification when the bus is the chosen number of minutes or
> stops away. The user starts it and sees it in a persistent notification with a Stop action. It ends
> when the bus arrives or the user stops it. Deferring the work would make the alert late, so
> WorkManager does not fit.

**location**:
> Only for "Leave on time", "Where do I get off?", "Follow me" and "Follow the trip", started by the user.
> While the alert or the trip runs, the service reads the device position to compute walking time to the
> stop, to detect that the user boarded and is one stop before the destination, or to move a planned trip
> on stage by stage (walk, wait, ride, change) until the user arrives. Uses while-in-use permission only (no
> background location). The trip ends by itself on arrival or with the Stop button. The position never
> leaves the device.

**Κίνδυνος**: η Google μπορεί να κρίνει ότι το polling αφίξεων δεν είναι «data sync». Αν το
απορρίψει, η λύση είναι αλλαγή τύπου σε `shortService` ή `specialUse` με αιτιολόγηση. Είναι
αλλαγή κώδικα και θα χρειαστεί νέα έκδοση.
Το Android 15 δίνει στο `dataSync` όριο 6 ωρών ανά 24 ώρες. Για ειδοποιήσεις λεωφορείων αρκεί.

## Google Play · Location permissions (ACCESS_FINE_LOCATION), προθεσμία 27/1/2027

Πολιτική «Minimum Scope» (https://support.google.com/googleplay/android-developer/answer/17033915):
κάθε εφαρμογή με `ACCESS_FINE_LOCATION` υποβάλλει δήλωση. Play Console → Monitor and improve → Policy
and programs → App content → Location Permissions, μετά Publishing overview → Send for review. Μία
δήλωση για το `gr.staseis.app` (κινητό και Wear, ίδιο applicationId· το Wear ζητά
`PRIORITY_BALANCED_POWER_ACCURACY`, ~100 m).

Το location button δεν μας αφορά ακόμα: είναι υποχρεωτικό μόνο για `targetSdk` 37+ (Android 17). Εμείς
έχουμε 36 (Flutter 3.47 default, `android/wear/build.gradle.kts`). Όταν ανέβουμε στο 37, ξανακοιτάμε.

**Κατάσταση**: υποβλήθηκε 2026-12-03 (Antonios, λογαριασμός frerisdev), «Changes in review». Το Publishing
overview τη γράφει «Update Background location permissions» declaration. Αν η Google ρωτήσει για
background location: δεν ζητάμε `ACCESS_BACKGROUND_LOCATION` (δες `android/app/src/main/AndroidManifest.xml`).

**1. Use cases**: Live tracking, Search nearby.

**2. Why coarse location or the location button is not enough**:
> Bus stops in Greek cities stand 200 to 400 m apart, often on both sides of the same street. Coarse
> location (about 2 km on Android) cannot tell which stop the user is at, which bus they boarded, or
> when they are one stop before their destination.
> Live tracking: "Where do I get off?", "Follow me" and "Follow the trip" (a planned trip followed stage by
> stage until arrival) are started by the user for one ride or one trip. A
> foreground service of type location (while-in-use permission only, no background location) reads the
> position for the whole ride, to detect that the user boarded the bus and to alert one stop before
> the stop they chose. The screen is usually off during the ride, so a one-session location button
> does not cover it.
> Search nearby: the main screen lists the nearest stops with walking metres and minutes, and the map
> shows the user's dot as they walk to the stop (with an optional compass mode). This is the app's
> default view, not a one-time request.
> The exact position never leaves the device. The journey planner sends only the centre of a
> ~250 m grid cell for the trip ends, which the server does not store or log. No ads, no analytics,
> location data is never sold.

## Google Play · Λοιπά

- **Exact alarms**: `SCHEDULE_EXACT_ALARM` (όχι `USE_EXACT_ALARM`). Ο χρήστης το δίνει στις
  ρυθμίσεις· χωρίς αυτό οι κανόνες ξεκινούν λίγο αργά (`lib/ui/rules_screen.dart:191`). Δεν θέλει
  δήλωση· αν τη ζητήσει: «user-set weekly reminders for a bus at a set time».
- **Content rating**: IARC ερωτηματολόγιο, όλα «Όχι» → PEGI 3 / Everyone.
- **Ads**: Όχι. **Target audience**: 13-15, 16-17, 18+ (όχι κάτω των 13: θα έφερνε τους κανόνες Families· η πολιτική λέει «όχι για παιδιά κάτω των 13»).
- **Government app**: Όχι. Ανεπίσημη εφαρμογή.

## App Store · App Privacy (nutrition labels)

- Data types, όλα not linked to user, not used for tracking, App Functionality:
  - **Coarse Location**: τα πλακίδια λεωφορείων του χάρτη (περίπου 5 × 5 χλμ.), που κρατούν τα logs
    μας με την IP 14 ημέρες (ίδιος λόγος με το Google Play παραπάνω). Τα σημεία της «Διαδρομής»
    (κελί ~250 μ., λιγότερο από 3 δεκαδικά) είναι coarse για την Apple, και δεν είναι «collected»,
    γιατί ο διακομιστής τα κρατά μόνο όσο απαντά στο αίτημα.
  - **Search History**: το κείμενο της αναζήτησης διευθύνσεων (Tachyon).
  - **Other User Content**: η αναφορά «Λάθος θέση;».
  - **Device ID**: ο τυχαίος κωδικός της εφαρμογής στην αναφορά, και το APNs device token των
    ειδοποιήσεων (#37).
  - **Other User Content**: και η στάση, οι γραμμές και οι ώρες μιας ειδοποίησης στο iPhone (#37).
  Ταιριάζει με το `ios/Runner/PrivacyInfo.xcprivacy`.
- Ειδοποιήσεις στο iPhone (#37): στο iPhone, το device token της συσκευής, η στάση, οι γραμμές και οι ώρες
  πηγαίνουν στο `push.staseis.gr` και σβήνονται όταν τελειώσει η ειδοποίηση. Η ίδια πρόταση μπαίνει
  στην πολιτική απορρήτου (`privacy-policy.md`) και στο https://staseis.gr/privacy/.
- Τίποτα άλλο. Precise Location: **Not collected** (το ακριβές GPS δεν φεύγει από τη συσκευή· το
  σημείο της αναφοράς είναι η θέση της στάσης).
- Export compliance: `ITSAppUsesNonExemptEncryption = false` στο `Info.plist` (μόνο HTTPS). Δεν θα
  ρωτά σε κάθε build.

## App Store · Review notes

> Staseis shows live public transport in Athens and Thessaloniki, Greece. Outside Greece the map still
> works: pan to Athens, or use the search to open "Σύνταγμα" (Syntagma), then tap any stop to see live
> arrivals. No login is needed. Alerts (Athens): open a stop, tap a line, choose "Ειδοποίησέ με" (notify
> me). The app is unofficial and not affiliated with any operator. Data sources: OASA GTFS (CC BY-NC,
> geodata.gov.gr) and OASA telematics, OASTH GTFS (data.gov.gr), STASY GTFS, Hellenic Train
> (railway.gov.gr). Map: OpenFreeMap, © OpenStreetMap contributors.

**Background location (guideline 2.5.4)**, πρόσθεσέ το στα review notes (#57 ride, #60 trip mode):

> Background location is used only while the user follows a ride or a trip they started. A ride: on a bus
> card, "Πες μου πότε να κατέβω" (tell me when to get off). A trip: in the journey planner ("Διαδρομή"), open
> a trip, tap "Βήματα" (steps), then "Ακολούθησε τη διαδρομή" (follow the trip). The app then follows each
> stage (walk, wait, ride, change) with the phone locked, shows it in a Live Activity, and vibrates when it is
> time to leave, when the bus comes, one stop before getting off and at a change. It stops by itself on
> arrival, or with "Σταμάτα" (stop) in the app; quitting the app ends it too. The blue location indicator is
> shown the whole time. The position never leaves the device.

Ο χάρτης ανοίγει στη θέση του χρήστη (`lib/ui/map_screen.dart:716`). Ένας reviewer στις ΗΠΑ θα δει
άδειο χάρτη. Έλεγξε σε simulator με θέση στις ΗΠΑ πριν την υποβολή: τι δείχνει το «Κοντά σου»;

## Λογαριασμός του φίλου

- **Play Console**: ο ιδιοκτήτης σε προσθέτει στο Users and permissions (Admin ή Release manager για
  την εφαρμογή). Αν ο λογαριασμός είναι προσωπικός και ανοίχτηκε μετά τις 13/11/2023, ισχύει ο
  κανόνας closed test: 12 testers για 14 μέρες πριν το production.
- **App Store Connect**: σε προσθέτει στο Users and Access (App Manager). Για builds από το Mac
  χρειάζεσαι και πρόσβαση στο developer team (certificates, `DEVELOPMENT_TEAM` στο Xcode).
- **Bundle ID / applicationId**: `gr.staseis.app` και στις δύο πλατφόρμες (αλλαγή 2026-11-06). Δεν
  αλλάζει ποτέ μετά την πρώτη δημοσίευση· φαίνεται στο link του Play.
- **Play App Signing**: το upload key είναι στο `~/.config/athens-transit-app/key.properties`. Κράτα
  αντίγραφο ασφαλείας του keystore εκτός του mini PC.
