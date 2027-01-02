// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Modern Greek (`el`).
class AppLocalizationsEl extends AppLocalizations {
  AppLocalizationsEl([String locale = 'el']) : super(locale);

  @override
  String get appName => 'Στάσεις';

  @override
  String get commonCancel => 'Άκυρο';

  @override
  String get commonDelete => 'Διαγραφή';

  @override
  String get commonSave => 'Αποθήκευση';

  @override
  String get commonRetry => 'Δοκίμασε ξανά';

  @override
  String get commonLess => 'Λιγότερο';

  @override
  String get commonMore => 'Περισσότερο';

  @override
  String get commonClose => 'Κλείσιμο';

  @override
  String get commonNext => 'Επόμενο';

  @override
  String get commonOk => 'Εντάξει';

  @override
  String get commonNow => 'τώρα';

  @override
  String get commonAtStop => 'στη στάση';

  @override
  String get commonOnTime => 'στην ώρα του';

  @override
  String get commonSearching => 'Αναζήτηση…';

  @override
  String get commonLocating => 'Αναζήτηση θέσης…';

  @override
  String get commonHome => 'Σπίτι';

  @override
  String get commonWork => 'Δουλειά';

  @override
  String get commonMetro => 'Μετρό';

  @override
  String get commonTram => 'Τραμ';

  @override
  String get commonSuburban => 'Προαστιακός';

  @override
  String get commonBuses => 'Λεωφορεία';

  @override
  String get commonNoNotificationPermission =>
      'Για να σε ειδοποιήσουμε, χρειάζεται άδεια ειδοποιήσεων.';

  @override
  String stopsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count στάσεις',
      one: '1 στάση',
    );
    return '$_temp0';
  }

  @override
  String minutesShort(int n) {
    return '$n′';
  }

  @override
  String mapOnBusSnack(String line) {
    return 'Είσαι στο $line; Διάλεξε πού κατεβαίνεις.';
  }

  @override
  String get mapOnBusSnackAction => 'Άνοιξέ το';

  @override
  String get mapOutsideCities =>
      'Είσαι εκτός των πόλεών μας: δεν έχουμε δρομολόγια εδώ.';

  @override
  String get mapLayersMine => 'Χάρτης: οι γραμμές μου';

  @override
  String get mapLayers => 'Τι δείχνει ο χάρτης';

  @override
  String get mapWhereAmI => 'Πού είμαι';

  @override
  String get mapMenu => 'Μενού';

  @override
  String get mapTitle => 'Χάρτης';

  @override
  String get mapLegend => 'Τι σημαίνει κάθε σύμβολο';

  @override
  String get mapBusesAllHint =>
      'Λεωφορεία: όλα. Βάλε αστέρι σε μια γραμμή για να βλέπεις μόνο τις δικές σου.';

  @override
  String get mapAllBuses => 'Όλα τα λεωφορεία';

  @override
  String get mapMyLines => 'Οι γραμμές μου';

  @override
  String get mapAdvanced => 'Για προχωρημένους';

  @override
  String get mapOthersWhenSelected =>
      'Όταν πατάς ένα λεωφορείο ή μια γραμμή, τα άλλα:';

  @override
  String get mapOthersNormal => 'Φαίνονται';

  @override
  String get mapOthersDim => 'Αχνά';

  @override
  String get mapOthersHide => 'Κρύβονται';

  @override
  String get mapRecentOnly => 'Μόνο με πρόσφατη θέση';

  @override
  String get mapRecentOnlyHint => 'Έστειλαν θέση τα τελευταία 1½ λεπτά.';

  @override
  String get mapOnTimeOnly => 'Μόνο στην ώρα τους';

  @override
  String get mapOnTimeOnlyHint => 'Έως 5 λεπτά καθυστέρηση.';

  @override
  String get mapShowAge => 'Πόσο παλιά είναι η θέση';

  @override
  String get mapShowAgeHint =>
      'Δίπλα σε κάθε λεωφορείο. Οι παλιές φαίνονται πάντα.';

  @override
  String get mapAttribution =>
      'Χάρτης: © OpenStreetMap contributors · OpenFreeMap';

  @override
  String get mapSeeNearby => 'Δες τι περνάει κοντά σου';

  @override
  String get mapLocationPitch =>
      'Με την τοποθεσία σου βλέπεις τις πιο κοντινές στάσεις και πότε έρχεται το λεωφορείο. Η θέση μένει στο κινητό.';

  @override
  String get mapUseMyLocation => 'Χρήση της θέσης μου';

  @override
  String get mapOrSearch => 'Ή γράψε μια στάση ή γραμμή στην αναζήτηση.';

  @override
  String get mapLoadingStops => 'Φόρτωση στάσεων…';

  @override
  String get mapLoadingVehicles => 'Φορτώνουμε τα οχήματα…';

  @override
  String get mapLoadFailed => 'Δεν φορτώθηκαν τα οχήματα ·';

  @override
  String get mapLoadRetry => 'Ξανά';

  @override
  String get mapNoStopWithin => 'Καμία στάση σε 2,5 χλμ.';

  @override
  String get mapDragForMore => 'σύρε για περισσότερες στάσεις';

  @override
  String get mapNoSavedStops =>
      'Καμία αποθηκευμένη στάση ακόμη. Άνοιξε μια στάση και πάτα το αστέρι.';

  @override
  String get mapFavorites => 'Αγαπημένα';

  @override
  String get mapAllFavorites => 'Όλα τα αγαπημένα · προσθήκη, σπίτι, δουλειά';

  @override
  String get mapNearPin => 'Κοντά στην πινέζα';

  @override
  String get mapAreaSearch => 'Σε ποια περιοχή ψάχνεις;';

  @override
  String get mapTapPoint => 'Ή πάτησε ένα σημείο στον χάρτη.';

  @override
  String get mapAreaEmpty => 'Δεν βρέθηκε περιοχή.';

  @override
  String get mapNearYou => 'Κοντά σου';

  @override
  String mapQuietLines(String lines) {
    return '$lines: κανένα λεωφορείο με GPS τώρα';
  }

  @override
  String get mapWalkDirections => 'Οδηγίες με τα πόδια';

  @override
  String mapWalkDirectionsMin(int m) {
    String _temp0 = intl.Intl.pluralLogic(
      m,
      locale: localeName,
      other: 'Οδηγίες με τα πόδια, $m λεπτά',
      one: 'Οδηγίες με τα πόδια, 1 λεπτό',
    );
    return '$_temp0';
  }

  @override
  String get mapCancelled => 'ακυρώθηκε';

  @override
  String get mapRailLive => 'live από railway.gov.gr';

  @override
  String get mapMetroSchedule => 'πρόγραμμα ΣΤΑΣΥ, όχι live';

  @override
  String get mapModeAll => 'Όλα';

  @override
  String get mapSheetCollapse => 'Μάζεμα';

  @override
  String get mapSheetExpand => 'Άνοιγμα';

  @override
  String get mapStopsNear => 'Στάσεις κοντά';

  @override
  String get mapPlanToPlace => 'Διαδρομή προς εδώ';

  @override
  String get mapPlanFromPlace => 'Από εδώ';

  @override
  String get addressCheck => 'Έλεγξε το σημείο: η διεύθυνση δεν είναι βέβαιη.';

  @override
  String get addressAmbiguous => 'Έλεγξε το σημείο';

  @override
  String addressNumberUnconfirmed(String number) {
    return 'Δεν επιβεβαιώθηκε ο αριθμός $number';
  }

  @override
  String get addressNumberUnknown => 'Δεν επιβεβαιώθηκε ο αριθμός';

  @override
  String get addressPickPin => 'Επιλογή σημείου στον χάρτη';

  @override
  String get addressPinHint => 'Επίλεξε το ακριβές σημείο στον χάρτη.';

  @override
  String get addressConfirmPin => 'Επιβεβαίωση σημείου';

  @override
  String get addressSelectedPoint => 'Επιλεγμένο σημείο';

  @override
  String addressPlannerChoose(String reason) {
    return '$reason. Άνοιξε την αναζήτηση και επίλεξε σημείο στον χάρτη.';
  }

  @override
  String get shareNoPlace => 'Δεν βρήκαμε το μέρος που κοινοποίησες.';

  @override
  String get mapNoStopWithin600 => 'Καμία στάση σε 600 μ.';

  @override
  String mapStopDistLines(int dist, String lines) {
    return '$dist μ. · $lines';
  }

  @override
  String mapBusesOnRoad(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count λεωφορεία στον δρόμο',
      one: '1 λεωφορείο στον δρόμο',
    );
    return '$_temp0';
  }

  @override
  String get mapAllOnTime => 'όλα στην ώρα τους';

  @override
  String mapLateCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count αργούν πάνω από 5′',
      one: '1 αργεί πάνω από 5′',
    );
    return '$_temp0';
  }

  @override
  String get mapMyLinesNow => 'Οι γραμμές μου τώρα';

  @override
  String get mapMyLinesHint =>
      'τα άλλα λεωφορεία κρυμμένα · πάτα μια γραμμή για τη διαδρομή της';

  @override
  String get mapNoLineSelected =>
      'Καμία γραμμή επιλεγμένη. Διάλεξε από το κουμπί του χάρτη (σύρε το πλαίσιο προς τα κάτω).';

  @override
  String get plannerTitle => 'Διαδρομή';

  @override
  String get plannerMyLocation => 'Η θέση μου';

  @override
  String get plannerClear => 'Καθαρισμός';

  @override
  String get stopPlanTo => 'Πώς πάω εκεί';

  @override
  String get stopPlanFrom => 'Ταξίδι από εδώ';

  @override
  String get plannerPickOnMap => 'Διάλεξε στον χάρτη';

  @override
  String get plannerTapOrigin => 'Πάτα στον χάρτη την αφετηρία';

  @override
  String get plannerTapDestination => 'Πάτα στον χάρτη τον προορισμό';

  @override
  String get plannerMapOrigin => 'Αφετηρία στον χάρτη';

  @override
  String get plannerMapDestination => 'Προορισμός στον χάρτη';

  @override
  String get plannerFrom => 'Από';

  @override
  String get plannerTo => 'Προς';

  @override
  String get plannerWhereAreYou => 'Πού είσαι;';

  @override
  String get plannerWhereTo => 'Πού πας; στάση, περιοχή, κατάστημα, διεύθυνση';

  @override
  String get plannerSwap => 'Αντιστροφή';

  @override
  String get plannerNow => 'Τώρα';

  @override
  String get plannerLater => 'Αργότερα';

  @override
  String plannerLeaveAt(String time) {
    return 'Φεύγω $time';
  }

  @override
  String get plannerWithMetro => 'Μετρό, τραμ, προαστιακός';

  @override
  String get plannerSamePoint =>
      'Αφετηρία και προορισμός είναι το ίδιο σημείο.';

  @override
  String get plannerChangeTo => 'Άλλαξε προορισμό';

  @override
  String get plannerWalkTitle => 'Με τα πόδια';

  @override
  String plannerWalkEstimate(int m, int min) {
    return '$m μ. · περίπου $min′';
  }

  @override
  String get plannerShowTransit => 'Δείξε και συγκοινωνία';

  @override
  String get plannerLinesFailed =>
      'Δεν φόρτωσαν οι γραμμές. Χρειάζεται σύνδεση την πρώτη φορά.';

  @override
  String get plannerPickFrom =>
      'Διάλεξε από πού φεύγεις ή δώσε άδεια τοποθεσίας: έτσι υπολογίζεται πόσο περπατάς ως τη στάση.';

  @override
  String get plannerPickTo =>
      'Διάλεξε πού πας. Θα δεις λεωφορεία χωρίς αλλαγή ή με μία, και μετρό, τραμ ή προαστιακό όταν σε βολεύει.';

  @override
  String get plannerNoBus =>
      'Δεν βρέθηκε λεωφορείο σε 500 μ. από την αφετηρία και τον προορισμό σου, ούτε με μία αλλαγή. Δοκίμασε μια κοντινή στάση, το μετρό, το τραμ ή τον προαστιακό.';

  @override
  String get plannerPickToBus =>
      'Διάλεξε πού πας. Θα δεις λεωφορεία χωρίς αλλαγή ή με μία.';

  @override
  String get plannerNoBusOnly =>
      'Δεν βρέθηκε λεωφορείο σε 500 μ. από την αφετηρία και τον προορισμό σου, ούτε με μία αλλαγή. Δοκίμασε μια κοντινή στάση.';

  @override
  String get plannerModeBus => 'Λεωφορείο';

  @override
  String get plannerNoSelectedModes => 'Δεν βρέθηκε διαδρομή με αυτά τα μέσα.';

  @override
  String get plannerDirect => 'Χωρίς αλλαγή';

  @override
  String get plannerOneChange => 'Με μία αλλαγή';

  @override
  String plannerTimeBreakdown(int walk, int wait, int ride) {
    return 'Περπάτημα $walk′ · Αναμονή $wait′ · Διαδρομή $ride′';
  }

  @override
  String get plannerTimesLive =>
      'Χρόνοι: περπάτημα 4,5 χλμ/ώ, λεωφορείο 15 χλμ/ώ με τις στάσεις· η αναμονή είναι live από το GPS των λεωφορείων.';

  @override
  String get plannerTimesLater =>
      'Για αργότερα δεν ξέρουμε ποιο λεωφορείο θα έρθει: οι χρόνοι είναι χωρίς αναμονή.';

  @override
  String plannerMetroWalk(int walk) {
    return 'Περπάτημα $walk′ συνολικά · τρένο κάθε λίγα λεπτά (πρόγραμμα, όχι live)';
  }

  @override
  String get plannerMetroWait =>
      'Μετρό με το πρόγραμμα (όχι live), αναμονή ~5′.';

  @override
  String plannerBoardChange(String board, String change) {
    return 'Ανεβαίνεις: $board · αλλαγή: $change';
  }

  @override
  String plannerTransferWalk(int m) {
    return ' ($m μ. με τα πόδια)';
  }

  @override
  String plannerStopsWalk(int stops, int walk) {
    return '$stops στάσεις · περπάτημα $walk′';
  }

  @override
  String plannerBoard(String stop) {
    return 'Ανεβαίνεις: $stop';
  }

  @override
  String plannerGetOff(String stop) {
    return 'Κατεβαίνεις: $stop';
  }

  @override
  String get plannerNearMyLocation => 'κοντά στη θέση σου';

  @override
  String plannerNearStop(String stop) {
    return 'κοντά σε $stop';
  }

  @override
  String get plannerNearMeApprox => 'Κοντά στη θέση μου (περίπου)';

  @override
  String plannerPlaceHint(String name) {
    return '$name: διεύθυνση ή περιοχή';
  }

  @override
  String get plannerFromHint => 'Από: στάση, περιοχή, διεύθυνση';

  @override
  String get plannerToHint => 'Προς: στάση, περιοχή, κατάστημα, διεύθυνση';

  @override
  String get plannerPlacePrivacy =>
      'Αρκεί μια περιοχή κοντά. Δεν κρατάμε τίποτα: το μέρος μένει μόνο στο κινητό σου.';

  @override
  String get plannerNoLocation =>
      'Δεν βρέθηκε η θέση σου. Ενεργοποίησε την τοποθεσία ή διάλεξε ένα μέρος.';

  @override
  String routeArrive(String time) {
    return 'φτάνεις ~$time';
  }

  @override
  String routeEstimateMetro(int wait) {
    return 'Εκτίμηση με αναμονή ~$wait′ για το τρένο.';
  }

  @override
  String get routeEstimateLive =>
      'Εκτίμηση χωρίς την αναμονή του πρώτου λεωφορείου· η αναμονή φαίνεται live στο βήμα του.';

  @override
  String get routeEstimateLater => 'Για αργότερα: εκτίμηση χωρίς αναμονή.';

  @override
  String get routeWalkToDest => 'Περπάτα ως τον προορισμό';

  @override
  String routeStationExit(String name) {
    return 'Έξοδος από τον σταθμό $name';
  }

  @override
  String routeStationEntry(String name) {
    return 'Στην αποβάθρα · σταθμός $name';
  }

  @override
  String routeStationChange(String line, String name) {
    return 'Αλλαγή στη $line · $name';
  }

  @override
  String routeWalkToStation(String name) {
    return 'Περπάτα ως τον σταθμό $name';
  }

  @override
  String routeWalkToStop(String name) {
    return 'Περπάτα ως τη στάση $name';
  }

  @override
  String routeWalkTo(String name) {
    return 'Περπάτα ως $name';
  }

  @override
  String routeBoard(String line) {
    return 'Ανέβα στο $line';
  }

  @override
  String routeBoardToward(String line, String toward) {
    return 'Ανέβα στο $line προς $toward';
  }

  @override
  String routeStop(String name) {
    return 'Στάση: $name';
  }

  @override
  String routeGetOff(String name) {
    return 'Κατέβα: $name';
  }

  @override
  String routeChangeWait(int wait) {
    return 'Αλλαγή: αναμονή ~$wait′';
  }

  @override
  String routeTrainEvery(int wait) {
    return 'Τρένο κάθε λίγα λεπτά (πρόγραμμα, όχι live), αναμονή ~$wait′';
  }

  @override
  String get routeWhereGetOff => 'Πού κατεβαίνω;';

  @override
  String get routeLeaveInTime => 'Φύγε εγκαίρως';

  @override
  String get routeNoBusNear => 'Κανένα λεωφορείο με GPS κοντά τώρα';

  @override
  String get routeCantCatch => 'Δεν προλαβαίνεις αυτά που έρχονται τώρα';

  @override
  String routeJustMissed(Object eta, Object walk) {
    return 'σε $eta · θέλει $walk′ περπάτημα';
  }

  @override
  String get routeSearchingNext => 'Αναζήτηση επόμενου λεωφορείου…';

  @override
  String routeNextCatch(String eta, String clock) {
    return 'Το επόμενο που προλαβαίνεις σε $eta ($clock)';
  }

  @override
  String routePlannedBus(String eta, String clock) {
    return 'Το λεωφορείο του σχεδίου σε $eta ($clock)';
  }

  @override
  String routePlannedNotLive(String clock) {
    return 'Το λεωφορείο του σχεδίου ($clock) δεν φαίνεται ακόμα live';
  }

  @override
  String get routeLeaveNow => 'φύγε τώρα';

  @override
  String routeLeaveIn(int n) {
    return 'φύγε σε $n′';
  }

  @override
  String get mapSelBack => 'Πίσω';

  @override
  String mapSelLine(String line) {
    return 'Γραμμή $line';
  }

  @override
  String get mapSelStop => 'Στάση';

  @override
  String get plannerPlaceNotFound => 'Δεν βρέθηκε μέρος με αυτό το όνομα.';

  @override
  String searchNoResults(String q) {
    return 'Τίποτα για «$q».';
  }

  @override
  String get searchClear => 'Καθαρισμός';

  @override
  String get searchComplete => 'Συμπλήρωση';

  @override
  String get searchHint => 'Στάση, γραμμή ή μέρος';

  @override
  String get searchRecent => 'Πρόσφατα';

  @override
  String get searchSectionLines => 'Γραμμές';

  @override
  String get searchSectionStations => 'Σταθμοί';

  @override
  String get searchSectionStops => 'Στάσεις';

  @override
  String get searchSectionPlaces => 'Μέρη';

  @override
  String get searchRecentRemove => 'Αφαίρεση από τα πρόσφατα';

  @override
  String get searchBackLabel => 'Αναζήτηση';

  @override
  String searchHiddenResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count αποτελέσματα σε κρυμμένα μέσα',
      one: '1 αποτέλεσμα σε κρυμμένα μέσα',
    );
    return '$_temp0';
  }

  @override
  String get searchShow => 'Εμφάνιση';

  @override
  String searchMunicipal(String municipality) {
    return 'Δημοτική · $municipality';
  }

  @override
  String get stationRail => 'Σταθμός Προαστιακού';

  @override
  String get stationMetroTram => 'Σταθμός μετρό / τραμ';

  @override
  String get stationDeparturesFailed =>
      'Δεν φόρτωσαν οι αναχωρήσεις. Νέα προσπάθεια σε λίγο.';

  @override
  String get stationBusStopsNear => 'Στάσεις λεωφορείων κοντά';

  @override
  String get stationNoTrain => 'Κανένα τρένο στις επόμενες ώρες.';

  @override
  String get railExactTitle => 'Να έρθει η ειδοποίηση στην ώρα της;';

  @override
  String get railExactBody =>
      'Ενεργοποίησε την άδεια «Ξυπνητήρια και υπενθυμίσεις» στις ρυθμίσεις του Android για να έρθει η ειδοποίηση στην ώρα της.';

  @override
  String get railInexact =>
      'Χωρίς άδεια για ακριβείς ειδοποιήσεις, η ειδοποίηση μπορεί να καθυστερήσει.';

  @override
  String get railSnapshot =>
      'Η ειδοποίηση βασίζεται στην ώρα που βλέπεις εδώ. Δεν αλλάζει αν το δρομολόγιο καθυστερήσει.';

  @override
  String get railBefore => 'Ειδοποίηση πριν από την εκτιμώμενη άφιξη';

  @override
  String get railCancel => 'Ακύρωση ειδοποίησης άφιξης';

  @override
  String get railFailure =>
      'Δεν έγινε η αλλαγή στην ειδοποίηση άφιξης. Δοκίμασε ξανά.';

  @override
  String stationTrain(String train) {
    return 'Τρένο $train';
  }

  @override
  String stationDelay(int n) {
    return '+$n′ καθυστέρηση';
  }

  @override
  String get stationLine => 'γραμμή';

  @override
  String get stationRailNote =>
      'Live από railway.gov.gr. Ο πίνακας δίνει μόνο την επόμενη στάση· το «προς» είναι το τέρμα της γραμμής.';

  @override
  String stationToward(String name) {
    return 'προς $name';
  }

  @override
  String stationNextStop(String name) {
    return 'επόμενη στάση $name';
  }

  @override
  String get stationNoMetroTimes =>
      'Τα δρομολόγια μετρό και τραμ δεν είναι ακόμη διαθέσιμα.';

  @override
  String get stationNoDeparture => 'Καμία αναχώρηση στην επόμενη ώρα.';

  @override
  String get stationIndicative =>
      'Ενδεικτικά, από το πρόγραμμα της ΣΤΑΣΥ (όχι live).';

  @override
  String get stationSchedule => 'Από το πρόγραμμα της ΣΤΑΣΥ (όχι live).';

  @override
  String get muniBadge => 'Δ';

  @override
  String muniFromStop(String stop) {
    return ' από $stop';
  }

  @override
  String get muniScheduled => 'Προγραμματισμένα · όχι live';

  @override
  String muniLine(String municipality) {
    return 'Δημοτική γραμμή · $municipality';
  }

  @override
  String get muniNoTimetable =>
      'Δεν έχουμε ελεγμένο ωράριο για αυτή τη γραμμή.';

  @override
  String get muniTimetableLink => 'Ωράριο του δήμου';

  @override
  String get muniNextDepartures => 'Επόμενες αναχωρήσεις';

  @override
  String get muniNoMoreToday =>
      'Κανένα άλλο δρομολόγιο σήμερα, κατά το ωράριο.';

  @override
  String get muniApproxNote => '≈: ο δήμος δίνει συχνότητα, όχι ακριβείς ώρες.';

  @override
  String muniTimetableChecked(String municipality, String date) {
    return 'Ωράριο: $municipality, ελέγχθηκε $date.';
  }

  @override
  String get muniPageLink => 'Σελίδα του δήμου';

  @override
  String muniRouteSource(String source) {
    return 'Διαδρομή και στάσεις: $source';
  }

  @override
  String get muniStopKicker => 'Στάση δημοτικής γραμμής';

  @override
  String get muniLinesFailed =>
      'Δεν φόρτωσαν οι δημοτικές γραμμές. Δοκίμασε ξανά σε λίγο.';

  @override
  String get muniNoCheckedTimetable => 'Χωρίς ελεγμένο ωράριο';

  @override
  String get muniNoMoreTodayShort => 'Κανένα άλλο δρομολόγιο σήμερα';

  @override
  String get muniTimesFromStart =>
      'Οι ώρες είναι από την αφετηρία που γράφει ο δήμος, όχι από αυτή τη στάση.';

  @override
  String get helpDelayUpTo2 => 'έως 2′ ή νωρίτερα';

  @override
  String get helpDelayOver10 => 'πάνω από 10′';

  @override
  String get helpDelayNoTrip => 'χωρίς δρομολόγιο';

  @override
  String get helpDelayTitle => 'Καθυστέρηση από το πρόγραμμα';

  @override
  String get helpBus =>
      'Λεωφορείο. Πάτημα: ολόκληρη η γραμμή του, με το περίγραμμα σε κάθε όχημα.';

  @override
  String get helpMyBus =>
      'Λεωφορείο μιας από τις γραμμές σου: έχει το χρώμα της γραμμής, και το δαχτυλίδι γύρω του δείχνει την καθυστέρηση.';

  @override
  String get helpDirection =>
      'Η κατεύθυνση που πηγαίνει. Λείπει όταν δεν είναι γνωστή.';

  @override
  String get helpFaded =>
      'Αχνό: η θέση του είναι παλιά, πάνω από 1½ λεπτό. Δίπλα γράφει πόσο παλιά (π.χ. 2′).';

  @override
  String get helpBlueRing =>
      'Μπλε δαχτυλίδι: το λεωφορείο ή η γραμμή που άνοιξες.';

  @override
  String get helpRoute =>
      'Η διαδρομή, με βέλη προς τα πού πηγαίνει. Κάθε κατεύθυνση έχει τη δική της λωρίδα.';

  @override
  String get helpStop => 'Στάση. Πάτα τη για να δεις τι έρχεται.';

  @override
  String get helpTapEmpty =>
      'Πάτα σε κενό σημείο του χάρτη για να κλείσεις ό,τι είναι ανοιχτό.';

  @override
  String get helpDataTitle => 'Από πού έρχονται τα δεδομένα';

  @override
  String get helpPosition => 'Θέση';

  @override
  String helpPositionText(String agency) {
    return 'Κάθε λεωφορείο στέλνει το GPS του ($agency). Ο server μας το διαβάζει κάθε 30″ περίπου. Ανάμεσα σε δύο θέσεις η εφαρμογή κινεί το λεωφορείο πάνω στη διαδρομή του, με την ταχύτητά του.';
  }

  @override
  String get helpEta => 'Χρόνος άφιξης';

  @override
  String helpEtaText(String agency) {
    return 'Τον υπολογίζει η εφαρμογή: από το πού είναι το λεωφορείο και την τυπική ταχύτητα κάθε κομματιού του δρόμου (από τις θέσεις των τελευταίων 14 ημερών). Δεν είναι η πρόβλεψη του $agency.';
  }

  @override
  String get helpDelay => 'Καθυστέρηση';

  @override
  String helpDelayText(String agency) {
    return 'Σύγκριση με το πρόγραμμα του $agency για το δρομολόγιο που κάνει το λεωφορείο.';
  }

  @override
  String get helpTilde => '«~» πριν από έναν χρόνο';

  @override
  String get helpTildeText =>
      'Περίπου: το λεωφορείο είναι ακόμη μακριά ή στην αφετηρία. Χωρίς σύνδεση: εκτίμηση από τα τελευταία δεδομένα. Διορθώνεται μόλις βρεθεί σήμα.';

  @override
  String get lineSpeedTitle => 'Ταχύτητα γραμμής';

  @override
  String get lineSpeedDaysFailed => 'Δεν φόρτωσαν τα στατιστικά των ημερών.';

  @override
  String get lineSpeedNext2km => 'Τα επόμενα 2 χλμ';

  @override
  String lineSpeedAheadHint(int kmh) {
    return 'Η συνήθης ταχύτητα ανά 200 μ. τέτοια μέρα και ώρα· η γραμμή είναι το λεωφορείο τώρα ($kmh χλμ/ώ).';
  }

  @override
  String get lineSpeedNoData =>
      'Δεν υπάρχουν μετρήσεις για τη γραμμή τις τελευταίες μέρες.';

  @override
  String get lineSpeedNoAhead =>
      'Δεν έχουμε ακόμα τις συνήθεις ταχύτητες του δρόμου μπροστά για αυτό το λεωφορείο.';

  @override
  String get lineSpeedNoStats =>
      'Δεν μετράμε ταχύτητες σε αυτή την πόλη: τα λεωφορεία της δεν στέλνουν θέση.';

  @override
  String lineSpeedLastDays(int n) {
    return 'Τις τελευταίες $n μέρες';
  }

  @override
  String get lineSpeedKmhWeekdays => 'χλμ/ώ καθημερινές';

  @override
  String get lineSpeedKmhWeekends => 'χλμ/ώ Σαββατοκύριακα';

  @override
  String lineSpeedRank(int place, int total) {
    return 'Χθες: $placeη πιο αργή από $total γραμμές.';
  }

  @override
  String lineSpeedDayKmh(String date, String kmh) {
    return '$date: $kmh χλμ/ώ';
  }

  @override
  String get lineSpeedWeekday => 'καθημερινή';

  @override
  String get lineSpeedWeekend => 'Σαββατοκύριακο';

  @override
  String lineSpeedFooter(String agency) {
    return 'Μέση ταχύτητα όλης της μέρας, με τις στάσεις. Πηγή: καταγραφές θέσεων του $agency από τον server μας.';
  }

  @override
  String get lineSpeedMon => 'Δε';

  @override
  String get lineSpeedTue => 'Τρ';

  @override
  String get lineSpeedWed => 'Τε';

  @override
  String get lineSpeedThu => 'Πε';

  @override
  String get lineSpeedFri => 'Πα';

  @override
  String get lineSpeedSat => 'Σα';

  @override
  String get lineSpeedSun => 'Κυ';

  @override
  String alertNoSchedule(String line) {
    return 'Δεν βρέθηκε πρόγραμμα για το $line.';
  }

  @override
  String alertLastGone(String line, String time) {
    return 'Το τελευταίο $line πέρασε ήδη (~$time).';
  }

  @override
  String alertLastNoteTitle(String line) {
    return 'Σε λίγο περνά το τελευταίο $line';
  }

  @override
  String alertLastNoteBody(String stop, String time, String departs) {
    return 'Από $stop ~$time (φεύγει $departs από την αφετηρία).';
  }

  @override
  String alertLastSet(int before, String line, String time) {
    return 'Θα σε ειδοποιήσουμε $before′ πριν: το τελευταίο $line περνά ~$time.';
  }

  @override
  String alertLastSetDay(int before, String line, String day, String time) {
    return 'Θα σε ειδοποιήσουμε $before′ πριν: το τελευταίο $line περνά $day ~$time.';
  }

  @override
  String get alertOnMonday => 'τη Δευτέρα';

  @override
  String get alertOnTuesday => 'την Τρίτη';

  @override
  String get alertOnWednesday => 'την Τετάρτη';

  @override
  String get alertOnThursday => 'την Πέμπτη';

  @override
  String get alertOnFriday => 'την Παρασκευή';

  @override
  String get alertOnSaturday => 'το Σάββατο';

  @override
  String get alertOnSunday => 'την Κυριακή';

  @override
  String get alertScheduleOffline =>
      'Δεν φόρτωσε το πρόγραμμα. Δοκίμασε ξανά με σύνδεση.';

  @override
  String get alertNoLocation =>
      'Δεν βρέθηκε η θέση σου (άδεια ή GPS). Βάλε τον χρόνο περπατήματος με το χέρι.';

  @override
  String alertWeeklySet(String days) {
    return 'Κανόνας: $days τέτοια ώρα.';
  }

  @override
  String get alertWeeklyInexact =>
      'Χωρίς άδεια για ακριβή ξυπνητήρια μπορεί να ξεκινά λίγα λεπτά αργότερα.';

  @override
  String alertLeaveSet(String line) {
    return 'Θα σου πούμε πότε να φύγεις για το $line.';
  }

  @override
  String alertSet(String line) {
    return 'Θα σε ειδοποιήσουμε για το $line.';
  }

  @override
  String get alertPushPending =>
      'Η ειδοποίηση αποθηκεύτηκε, αλλά ο server δεν την επιβεβαίωσε ακόμη. Θα ξαναδοκιμάσω.';

  @override
  String get alertPushRefused =>
      'Ο server δεν δέχτηκε την ειδοποίηση. Δοκίμασε ξανά αργότερα.';

  @override
  String get alertWalkQuestion => 'Πόσο απέχεις από τη στάση;';

  @override
  String get alertWalkExplain =>
      'Με τη θέση σου υπολογίζεται πόσο περπατάς ως τη στάση και πότε να ξεκινήσεις, για να είσαι εκεί έγκαιρα. Η θέση μένει στο κινητό.';

  @override
  String get alertUseMyLocation => 'Χρήση της θέσης μου';

  @override
  String get alertLeaveNow => 'Φύγε τώρα';

  @override
  String alertLeaveIn(int n) {
    return 'Φύγε σε $n′';
  }

  @override
  String alertAtClock(String time) {
    return 'στις $time';
  }

  @override
  String alertWalkTo(int n, String stop) {
    return 'περπάτημα $n′ ως $stop';
  }

  @override
  String get alertTooLate => 'μάλλον δεν προλαβαίνεις αυτό';

  @override
  String alertBarNow(int n) {
    return 'τώρα · $n′';
  }

  @override
  String alertBarWalk(int n) {
    return 'περπάτημα $n′';
  }

  @override
  String alertBarWait(int n) {
    return 'περιμένεις $n′';
  }

  @override
  String get alertBeAtStop => 'Θέλω να είμαι στη στάση';

  @override
  String alertMarginBefore(int n) {
    return '$n′ πριν';
  }

  @override
  String get alertWalk => 'Περπάτημα';

  @override
  String get alertLeaveLateHint =>
      'Αν το λεωφορείο αργήσει, σου λέμε να φύγεις αργότερα: ο χρόνος διορθώνεται με κάθε νέα θέση του λεωφορείου.';

  @override
  String get alertBeforeArrives => 'πριν φτάσει';

  @override
  String alertStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'στάσεις πριν',
      one: 'στάση πριν',
    );
    return '$_temp0';
  }

  @override
  String alertTitle(String stop) {
    return 'Ειδοποίηση για τη στάση $stop';
  }

  @override
  String alertToward(String headsign) {
    return 'προς $headsign';
  }

  @override
  String get alertNearStart =>
      'Η στάση σου είναι κοντά στην αφετηρία: θα σε ειδοποιήσουμε μόλις ξεκινήσει.';

  @override
  String get alertMeansNow => 'Τώρα αυτό σημαίνει';

  @override
  String get alertWhenAt => 'όταν είναι στο ';

  @override
  String alertWhenAtTail(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n στάσεις πριν',
      one: '$n στάση πριν',
    );
    return ', $_temp0';
  }

  @override
  String get alertTimeUpdates =>
      'Ο χρόνος διορθώνεται με κάθε νέα θέση του λεωφορείου.';

  @override
  String get alertLeaveButton => 'Πες μου πότε να φύγω';

  @override
  String alertNotifyMinutes(int n) {
    return 'Ειδοποίησέ με $n′ πριν';
  }

  @override
  String alertNotifyStops(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n στάσεις',
      one: '$n στάση',
    );
    return 'Ειδοποίησέ με $_temp0 πριν';
  }

  @override
  String get alertMoreOptions => 'Περισσότερες επιλογές';

  @override
  String get alertOneOffExpiryNote => 'Η εφάπαξ ειδοποίηση ισχύει για 2 ώρες.';

  @override
  String get alertModeMinutes => 'Λεπτά πριν';

  @override
  String get alertModeStops => 'Στάσεις πριν';

  @override
  String get alertModeLeave => 'Φύγε εγκαίρως';

  @override
  String get alertLiveLockScreen => 'Live στην οθόνη κλειδώματος';

  @override
  String get alertNotificationOnly => 'Μόνο ειδοποίηση';

  @override
  String get alertViewMap => 'Δες στον χάρτη';

  @override
  String get rulePickLine => 'Διάλεξε γραμμή';

  @override
  String get alertLiveLockScreenSub => 'Βλέπεις την πορεία ως τη στάση σου';

  @override
  String get alertEveryBus => 'Για κάθε λεωφορείο';

  @override
  String get alertEveryBusSub =>
      'Αλλιώς μία ειδοποίηση, για το πρώτο που έρχεται';

  @override
  String get alertLateToo => 'Πες μου και αν αργεί';

  @override
  String alertLateTooSub(int n) {
    return 'Μία ειδοποίηση όταν ένα λεωφορείο για τη στάση σου έχει καθυστέρηση $n′ ή παραπάνω';
  }

  @override
  String get alertRepeat => 'Επανάληψη';

  @override
  String get alertRepeatWeekdays => 'Καθημερινές';

  @override
  String get alertRepeatEveryDay => 'Κάθε μέρα';

  @override
  String get alertRepeatWeekend => 'Σαββατοκύριακο';

  @override
  String get alertRepeatWeekdaysAction => 'Ειδοποίησέ με τις καθημερινές';

  @override
  String get alertRepeatEveryDayAction => 'Ειδοποίησέ με κάθε μέρα';

  @override
  String get alertRepeatWeekendAction => 'Ειδοποίησέ με κάθε Σαββατοκύριακο';

  @override
  String get alertLastOfDay => 'Για το τελευταίο της ημέρας';

  @override
  String get alertLastOfDaySub =>
      'Ειδοποίηση 15′ πριν περάσει από εδώ, από το πρόγραμμα';

  @override
  String ruleEditMinutesBefore(int n) {
    return '$n′ πριν φτάσει';
  }

  @override
  String ruleEditStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n στάσεις πριν φτάσει',
      one: '$n στάση πριν φτάσει',
    );
    return '$_temp0';
  }

  @override
  String get ruleEditWhenLeave => 'πότε να φύγω';

  @override
  String get ruleEditTitle => 'Κανόνας';

  @override
  String get ruleEditNoStop => 'Πρώτα αποθήκευσε μια στάση (καρτέλα Στάσεις).';

  @override
  String get ruleEditEvery => 'Κάθε';

  @override
  String get ruleEditFrom => 'από';

  @override
  String get ruleEditUntil => 'ως';

  @override
  String get ruleEditTellMe => 'πες μου';

  @override
  String get ruleEditForThe => 'για το';

  @override
  String get ruleEditAt => 'στο';

  @override
  String ruleEditNotServed(String line) {
    return 'Το $line δεν σταματά σε αυτή τη στάση (ή είναι το τέρμα του).';
  }

  @override
  String ruleEditLeaveMath(int walk, int n) {
    return 'Περπάτημα $walk′ + να είσαι εκεί 5′ νωρίτερα = ειδοποίηση $n′ πριν φτάσει.';
  }

  @override
  String get ruleEditEndAfterStart => 'Το τέλος πρέπει να είναι μετά την αρχή.';

  @override
  String ruleEditLateSub(int n) {
    return 'Όταν η καθυστέρηση φτάσει $n′';
  }

  @override
  String get ruleEditEarlier => '15′ νωρίτερα';

  @override
  String get ruleEditLater => '15′ αργότερα';

  @override
  String get ruleEditPickStopFirst => 'Διάλεξε πρώτα στάση.';

  @override
  String get rulesDayMon => 'Δε';

  @override
  String get rulesDayTue => 'Τρ';

  @override
  String get rulesDayWed => 'Τε';

  @override
  String get rulesDayThu => 'Πε';

  @override
  String get rulesDayFri => 'Πα';

  @override
  String get rulesDaySat => 'Σα';

  @override
  String get rulesDaySun => 'Κυ';

  @override
  String get rulesMonFri => 'Δε–Πα';

  @override
  String get rulesEveryDay => 'Κάθε μέρα';

  @override
  String get rulesWeekend => 'Σα–Κυ';

  @override
  String rulesMinutesBefore(int n) {
    return '$n′ πριν';
  }

  @override
  String rulesStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n στάσεις πριν',
      one: '$n στάση πριν',
    );
    return '$_temp0';
  }

  @override
  String get rulesAndIfLate => 'και αν αργεί';

  @override
  String get rulesNewRule => 'Νέος κανόνας';

  @override
  String get rulesNow => 'Τώρα';

  @override
  String get rulesNowEmpty =>
      'Πάτα το καμπανάκι δίπλα σε μια γραμμή στη στάση σου.';

  @override
  String rulesTrip(String line, String stop) {
    return 'Ταξίδι με το $line · κατεβαίνεις $stop';
  }

  @override
  String get rulesStoppedFromCard => 'Η παρακολούθηση σταμάτησε';

  @override
  String rulesUntil(String time) {
    return 'ως $time';
  }

  @override
  String get rulesWeekly => 'Κάθε εβδομάδα';

  @override
  String get rulesWeeklyEmpty =>
      'Π.χ. «Δε–Πα 08:00–08:40, 5′ πριν το 602 στη στάση σου».';

  @override
  String get rulesPaused => 'Σε παύση';

  @override
  String get rulesStoppedToday => 'Σταμάτησε για σήμερα';

  @override
  String get rulesRunningNow => 'Τρέχει τώρα';

  @override
  String rulesNext(String when, String time) {
    return 'Επόμενη: $when $time';
  }

  @override
  String get rulesToday => 'σήμερα';

  @override
  String get rulesTomorrow => 'αύριο';

  @override
  String rulesInDays(int n) {
    return 'σε $n μέρες';
  }

  @override
  String get rulesResume => 'Συνέχισε';

  @override
  String get rulesExactHint =>
      'Οι κανόνες μπορεί να ξεκινούν λίγα λεπτά αργότερα: το Android δεν μας έχει δώσει άδεια για ακριβή ξυπνητήρια.';

  @override
  String get rulesGrant => 'Δώσε άδεια';

  @override
  String get followNoLocation =>
      'Χρειάζεται άδεια τοποθεσίας για να καταλάβει η εφαρμογή πότε ανεβαίνεις.';

  @override
  String get followStopNotOnLine => 'Η στάση δεν βρέθηκε στη γραμμή.';

  @override
  String get followNotStarted =>
      'Δεν ξεκίνησε η ειδοποίηση. Πάτα ξανά με την εφαρμογή ανοιχτή.';

  @override
  String get followLineNotLoaded =>
      'Δεν φόρτωσε η γραμμή. Δοκίμασε ξανά με σύνδεση.';

  @override
  String followReady(String line, String stop) {
    return 'Έτοιμο. Ανέβα στο $line και θα σε ειδοποιήσουμε μία στάση πριν από $stop, ακόμη κι αν η εφαρμογή είναι κλειστή.';
  }

  @override
  String get followStop => 'Σταμάτα';

  @override
  String get followButton => 'Πες μου πότε να κατέβω';

  @override
  String get rideNoBus =>
      'Δεν βρέθηκε λεωφορείο κοντά σου. Διάλεξέ το στον χάρτη και πάτα «Πού κατεβαίνω;».';

  @override
  String get rideAtTerminus =>
      'Το λεωφορείο είναι στο τέρμα: καμία στάση μετά.';

  @override
  String get rideWhere => 'Πού κατεβαίνεις;';

  @override
  String get rideVibrate =>
      'Θα δονηθεί το κινητό μία στάση πριν: «Κατέβα στην επόμενη».';

  @override
  String get rideVibrateAlerts =>
      'Θα δονηθεί το κινητό μία στάση πριν: «Κατέβα στην επόμενη». Το βλέπεις και στις Ειδοποιήσεις.';

  @override
  String get rideOnBoard => 'Είσαι μέσα · θα σε ειδοποιήσουμε';

  @override
  String get rideNoPermission => 'Χωρίς άδεια ειδοποιήσεων';

  @override
  String get rideGetOffAt => 'Κατεβαίνεις στο';

  @override
  String rideAbout(String mins) {
    return 'περίπου $mins';
  }

  @override
  String get favsAddStop => 'Στάση';

  @override
  String get favsWhereHome => 'Πού είναι το σπίτι σου;';

  @override
  String get favsPlacesSub =>
      'Μέρη: σπίτι, δουλειά και άλλα · μένουν μόνο στο κινητό';

  @override
  String get favsPlaces => 'Μέρη';

  @override
  String get favsMorning => 'Πρωί: πρώτα η στάση του σπιτιού';

  @override
  String get favsAfternoon => 'Απόγευμα: πρώτα η στάση της δουλειάς';

  @override
  String get favsEmpty => 'Καμία αποθηκευμένη στάση ακόμη. Πάτα «+ Στάση».';

  @override
  String get favsStops => 'Στάσεις';

  @override
  String get favsLines => 'Γραμμές';

  @override
  String get favsLinesEmpty =>
      'Καμία γραμμή ακόμη. Πάτα το αστέρι σε μια γραμμή για να τη βλέπεις εδώ.';

  @override
  String favsLastHome(String line) {
    return 'Το τελευταίο $line για το σπίτι';
  }

  @override
  String favsLastHomeBody(
    String departs,
    String from,
    String time,
    String stop,
  ) {
    return 'Φεύγει $departs από $from και περνά ~$time από $stop. Πρόγραμμα, όχι live.';
  }

  @override
  String get favsWillNotify => 'Θα σε ειδοποιήσουμε';

  @override
  String get favsNoGpsBus => 'κανένα λεωφορείο με GPS τώρα';

  @override
  String favsOnRoad(int n) {
    return '$n στον δρόμο';
  }

  @override
  String get favsAllOnTime => 'όλα στην ώρα τους';

  @override
  String favsLate(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n αργούν',
      one: '$n αργεί',
    );
    return '$_temp0';
  }

  @override
  String get favsOptions => 'Επιλογές';

  @override
  String get favsIsHome => 'Είναι το σπίτι';

  @override
  String get favsIsWork => 'Είναι η δουλειά';

  @override
  String get favsNeither => 'Ούτε σπίτι ούτε δουλειά';

  @override
  String get favsRemove => 'Αφαίρεση';

  @override
  String favsQuiet(String lines) {
    return 'Χωρίς λεωφορείο με GPS τώρα: $lines';
  }

  @override
  String favsAllLines(int n) {
    return 'Όλες οι γραμμές εδώ ($n) ›';
  }

  @override
  String get addStopTitle => 'Ποια στάση θέλεις να κρατήσεις;';

  @override
  String get addStopSub =>
      'Θα τη βρίσκεις στα αγαπημένα, με τις γραμμές που διαλέγεις.';

  @override
  String get addStopSearchHint => 'Γράψε το όνομα της στάσης';

  @override
  String get addStopSearchHintOr => 'Ή γράψε το όνομα της στάσης';

  @override
  String get addStopNone => 'Δεν βρέθηκε στάση. Γράψε το όνομά της.';

  @override
  String addStopMeters(int m) {
    return '$m μ.';
  }

  @override
  String get addStopWhichLines => 'Ποιες γραμμές σε νοιάζουν εδώ;';

  @override
  String addStopMaxLines(int n) {
    return 'Ως $n γραμμές συνολικά.';
  }

  @override
  String get addStopPickStop => 'Διάλεξε στάση';

  @override
  String get addStopPickLine => 'Διάλεξε τουλάχιστον μία γραμμή';

  @override
  String linesPickerMax(int n) {
    return 'Ως $n γραμμές σε όλη την εφαρμογή.';
  }

  @override
  String stopReturn(String place) {
    return '$place (επιστροφή)';
  }

  @override
  String stopBellOn(String line) {
    return 'Ειδοποίηση για το $line: ενεργή';
  }

  @override
  String stopBellOff(String line) {
    return 'Ειδοποίησέ με για το $line';
  }

  @override
  String stopAcross(int m) {
    return 'Αντίθετη κατεύθυνση · $m μ.';
  }

  @override
  String get stopSave => 'Αποθήκευση στάσης';

  @override
  String get stopSaved => 'Αποθηκευμένη στάση';

  @override
  String get stopNoBus => 'Κανένα λεωφορείο με GPS δεν έρχεται τώρα.';

  @override
  String get stopYourLines => 'Οι γραμμές σου';

  @override
  String get stopAlsoHere => 'Περνούν επίσης';

  @override
  String stopAllLines(int n) {
    return 'Όλες οι γραμμές · +$n ›';
  }

  @override
  String get stopMissed =>
      'Δεν ξεκίνησαν · δεν φάνηκε λεωφορείο να φεύγει από την αφετηρία';

  @override
  String stopMissedRun(String headsign, String time) {
    return '→ $headsign · των $time';
  }

  @override
  String get stopOtherOption => 'Άλλη επιλογή';

  @override
  String get stopPlanned => 'Δεν ξεκίνησαν ακόμη · από το πρόγραμμα';

  @override
  String get stopPlannedTimetable => 'Από το πρόγραμμα';

  @override
  String get stopPlannedNote =>
      'Ώρα αναχώρησης από την αφετηρία + η διαδρομή ως εδώ με μέση ταχύτητα. Όχι live.';

  @override
  String stopEstimatedFrom(String time) {
    return 'Εκτίμηση από $time · οι χρόνοι ενδέχεται να έχουν αλλάξει';
  }

  @override
  String get stopBoardLive => 'Ζωντανά';

  @override
  String get stopBoardEstimate => 'Εκτίμηση';

  @override
  String get stopBoardTimetable => 'Πρόγραμμα';

  @override
  String get stopBoardOffline => 'Χωρίς σύνδεση';

  @override
  String get stopBoardFailed => 'Δεν ανανεώθηκε';

  @override
  String get stopBoardLoading => 'Φορτώνουν ακόμη';

  @override
  String get stopBoardEmpty => 'Ενημερώθηκε';

  @override
  String stopBoardFrom(String time) {
    return 'στοιχεία από $time';
  }

  @override
  String stopFixAge(String ago) {
    return 'Θέση πριν $ago';
  }

  @override
  String stopPlannedMore(int n) {
    return 'Περισσότερα (+$n)';
  }

  @override
  String stopPlannedBell(String line) {
    return 'Ειδοποίησέ με για το $line (από το πρόγραμμα)';
  }

  @override
  String stopPlannedNoteTitle(String line, String to) {
    return '$line → $to · από το πρόγραμμα';
  }

  @override
  String stopPlannedNoteBody(String stop, int min, String time) {
    return '$stop: προγραμματισμένο πέρασμα σε ~$min′ ($time) · χωρίς GPS';
  }

  @override
  String stopPlannedNoteSet(String at, String line, String time) {
    return 'Θα σε ειδοποιήσουμε στις $at: το $line περνά ~$time (από το πρόγραμμα).';
  }

  @override
  String stopPlannedNoteNow(String line) {
    return 'Το $line περνά τώρα, σύμφωνα με το πρόγραμμα.';
  }

  @override
  String stopQuiet(String lines) {
    return 'Χωρίς λεωφορείο κοντά τώρα: $lines';
  }

  @override
  String get stopFixSent =>
      'Έστειλες διόρθωση θέσης για αυτή τη στάση. Ευχαριστούμε!';

  @override
  String get stopWrongPlace => 'Λάθος θέση;';

  @override
  String get vehicleOffline =>
      'Δεν φορτώνει το λεωφορείο: χωρίς σύνδεση. Νέα προσπάθεια σε λίγο.';

  @override
  String vehicleGone(String id) {
    return 'Το λεωφορείο #$id δεν στέλνει θέση τώρα: μάλλον τελείωσε το δρομολόγιό του.';
  }

  @override
  String vehicleSeeLine(String line) {
    return 'Δες τα λεωφορεία του $line';
  }

  @override
  String vehicleAtYourStop(String stop) {
    return 'στη στάση σου · $stop';
  }

  @override
  String vehicleAtNextStop(String stop) {
    return 'στην επόμενη στάση · $stop';
  }

  @override
  String get vehicleLeaveWhen => 'Πες μου πότε να φύγω';

  @override
  String get vehiclePickAlight => 'Πού κατεβαίνεις;';

  @override
  String get vehicleChangeAlight => 'Άλλαξε στάση';

  @override
  String get vehicleImIn => 'Είμαι μέσα';

  @override
  String get vehicleLeaveShort => 'Πότε να φύγω';

  @override
  String vehicleHereNow(String stop) {
    return 'εδώ τώρα · πέρασε $stop';
  }

  @override
  String get vehicleHereStart => 'εδώ τώρα · στην αφετηρία';

  @override
  String get vehicleOnBoard => 'Είσαι μέσα';

  @override
  String get vehicleGetOff => 'Κατεβαίνεις';

  @override
  String vehicleStopsAt(int n, String clock) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n στάσεις',
      one: '1 στάση',
    );
    return '$_temp0 · $clock';
  }

  @override
  String vehicleSpeed(int speed) {
    return '$speed χλμ/ώ';
  }

  @override
  String get vehicleLineSpeeds => 'ταχύτητες γραμμής';

  @override
  String vehicleUsually(int usual) {
    return 'συνήθως $usual';
  }

  @override
  String vehicleFixAge(String ago) {
    return 'θέση πριν $ago';
  }

  @override
  String vehicleEstimate(String clock) {
    return '~ εκτίμηση · τελευταία θέση $clock';
  }

  @override
  String vehicleId(String id) {
    return 'όχημα $id';
  }

  @override
  String vehicleTrip(String trip) {
    return 'Δρομολόγιο $trip';
  }

  @override
  String vehicleTripGuess(String trip) {
    return 'Πιθανό δρομολόγιο $trip';
  }

  @override
  String get vehicleNextStops => 'Επόμενες στάσεις';

  @override
  String vehicleAllNext(int n) {
    return 'Όλες οι επόμενες ($n)';
  }

  @override
  String get vehicleUnknownTrip =>
      'Δεν ξέρουμε ακόμη ποιο δρομολόγιο κάνει το λεωφορείο.';

  @override
  String vehicleYourStop(String stop) {
    return '$stop · η στάση σου';
  }

  @override
  String get vehicleWhichStop => 'Σε ποια στάση;';

  @override
  String get vehicleWhichStopSub =>
      'Θα σε ειδοποιήσουμε πριν φτάσει εκεί το λεωφορείο.';

  @override
  String get goHomeKickerHome => 'ΓΥΡΝΑΣ ΣΠΙΤΙ';

  @override
  String get goHomeKickerWork => 'ΠΑΜΕ ΔΟΥΛΕΙΑ';

  @override
  String goHomeKickerFrom(String stop) {
    return 'ΑΠΟ $stop';
  }

  @override
  String get goHomeAskHomeSub =>
      'Αρκεί μια περιοχή. Μένει μόνο στο κινητό σου.';

  @override
  String goHomeNoneComing(String lines) {
    return 'Κανένα από $lines δεν έρχεται τώρα';
  }

  @override
  String goHomeNext(String line, String toward) {
    return 'Το $line → $toward';
  }

  @override
  String goHomeWith(String line, String stop) {
    return 'Με το $line από $stop';
  }

  @override
  String get goHomeNoDirect => 'Χωρίς απευθείας λεωφορείο';

  @override
  String get goHomeMyLocation => 'Η θέση μου';

  @override
  String goHomePassesIn(String mins) {
    return 'περνά σε $mins';
  }

  @override
  String get goHomeTapForRoute => 'Πάτα για διαδρομή με αλλαγή ή μετρό.';

  @override
  String get goHomeLeaveIn => 'φύγε σε';

  @override
  String goHomeLast(int n, String runs) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'τελευταία',
      one: 'τελευταίο',
    );
    return '$_temp0: $runs';
  }

  @override
  String goHomeRunAt(String line, String time) {
    return '$line στις $time';
  }

  @override
  String get stopfixThanks => 'Ευχαριστούμε, το λάβαμε!';

  @override
  String get stopfixNotImmediate =>
      'Η στάση δεν αλλάζει αμέσως: κάθε πρόταση ελέγχεται με το GPS των λεωφορείων.';

  @override
  String get stopfixTapMap => 'Πάτα στον χάρτη εκεί που είναι το κολωνάκι';

  @override
  String stopfixTooFar(int m) {
    return 'Πάνω από $m μ. από τη στάση. Φέρε την πιο κοντά.';
  }

  @override
  String get stopfixFailed =>
      'Δεν στάλθηκε. Έλεγξε τη σύνδεση και ξαναδοκίμασε.';

  @override
  String get stopfixKnown => 'Η μικρή τελεία είναι η θέση που ξέρουμε.';

  @override
  String stopfixMoved(int m) {
    return 'Μετακίνηση $m μ.';
  }

  @override
  String get stopfixSending => 'Αποστολή…';

  @override
  String get stopfixSend => 'Αποστολή';

  @override
  String get stopfixStreetView => 'Δες το σημείο στο Street View ›';

  @override
  String get stopfixPrivacy =>
      'Στέλνεται η θέση της πινέζας, η στάση και ένας τυχαίος κωδικός συσκευής.';

  @override
  String get menuCity => 'Πόλη';

  @override
  String get menuPlanner => 'Διαδρομή';

  @override
  String get menuLines => 'Γραμμές';

  @override
  String get menuUpdates => 'Ενημερώσεις';

  @override
  String get menuAlerts => 'Ειδοποιήσεις';

  @override
  String get menuPlaces => 'Μέρη';

  @override
  String get menuWidgets => 'Widgets';

  @override
  String get menuStats => 'Στατιστικά';

  @override
  String get menuSettings => 'Ρυθμίσεις';

  @override
  String get menuAbout => 'Σχετικά';

  @override
  String get menuHowItWorks => 'Πώς δουλεύει';

  @override
  String get menuCityBuses => 'λεωφορεία';

  @override
  String get menuLinesError => 'Δεν φόρτωσαν. Δοκίμασε ξανά';

  @override
  String get menuLinesHint => 'Αριθμός ή όνομα γραμμής';

  @override
  String menuNotYet(String inName) {
    return 'όχι ακόμη $inName';
  }

  @override
  String menuMissingTitle(String inName) {
    return 'Δεν υπάρχει ακόμη $inName';
  }

  @override
  String get menuMissingPlanner =>
      'Η διαδρομή θέλει τα δρομολόγια της πόλης στον server μας. Για αυτή την πόλη δεν τα έχουμε ακόμη.';

  @override
  String get menuMissingUpdates =>
      'Εδώ θα βλέπεις τις ανακοινώσεις του φορέα: απεργίες, αλλαγές γραμμών. Δεν τις παίρνουμε ακόμη για καμία πόλη.';

  @override
  String get menuMissingLive =>
      'Τα λεωφορεία εδώ δεν στέλνουν θέση, άρα δεν ξέρουμε πότε φτάνουν. Αυτό χρειάζεται για τις ειδοποιήσεις, τα widgets και τα στατιστικά.';

  @override
  String get menuMissingMeanwhile =>
      'Στο μεταξύ, οι στάσεις και οι γραμμές δείχνουν το πρόγραμμα.';

  @override
  String get menuChangeCity => 'Αλλαγή πόλης';

  @override
  String get menuPlaceAdd => 'Πρόσθεσε διεύθυνση ή περιοχή';

  @override
  String get menuPlaceApprox => 'περίπου';

  @override
  String get menuOtherPlace => 'Άλλο μέρος';

  @override
  String get menuPlacesNote =>
      'Αρκεί μια περιοχή. Δεν κρατάμε κανένα δεδομένο: τα μέρη μένουν μόνο στο κινητό σου. Με το «Σπίτι» βλέπεις πώς γυρνάς· με τη «Δουλειά», πώς πας το πρωί.';

  @override
  String get menuNewPlace => 'Νέο μέρος';

  @override
  String get menuNewPlaceHint => 'Όνομα, π.χ. Σχολείο';

  @override
  String get menuWidgetStop => '«Η στάση μου»';

  @override
  String get menuWidgetStopBody =>
      'Οι επόμενες αφίξεις στην αγαπημένη σου στάση.';

  @override
  String get menuWidgetHome => '«Γυρνάς σπίτι»';

  @override
  String get menuWidgetHomeBody =>
      'Τα τελευταία λεωφορεία για το σπίτι σήμερα. Γεμίζει όταν ανοίξεις την εφαρμογή μακριά από το σπίτι.';

  @override
  String get menuLinkWrongStop => 'Λάθος θέση στάσης; Πες μας';

  @override
  String get menuLinkAbout => 'Σχετικά · δεδομένα · ανοιχτό API';

  @override
  String get menuLinkWeb => 'Ο χάρτης στο web';

  @override
  String get menuUnofficialNote =>
      'Ανεπίσημη εφαρμογή. Δεν έχει σχέση με τον ΟΑΣΑ, τον ΟΑΣΘ, τη ΣΤΑΣΥ ή την Hellenic Train, και δεν εκπροσωπεί κανέναν από αυτούς.';

  @override
  String menuVersion(String version) {
    return 'Έκδοση $version';
  }

  @override
  String get menuTerms => 'Όροι χρήσης';

  @override
  String get menuPrivacy => 'Πολιτική απορρήτου';

  @override
  String get menuLicenses => 'Άδειες ανοιχτού κώδικα';

  @override
  String get menuDataSources =>
      'Πηγές δεδομένων: ΟΑΣΑ (GTFS, άδεια CC BY-NC, και δημόσια δεδομένα telematics) · ΟΑΣΘ (δημόσια δεδομένα, data.gov.gr) · ΣΤΑΣΥ (GTFS) · Hellenic Train (railway.gov.gr). Χάρτης: OpenFreeMap, © OpenStreetMap contributors. Αναζήτηση διευθύνσεων: Tachyon, © OpenStreetMap contributors. Δηλώσεις διευθύνσεων: Ελληνικό Κτηματολόγιο, CC BY 4.0, μέσω OpenAddresses.';

  @override
  String get aboutFeedbackTitle => 'Γνώμη ή πρόβλημα;';

  @override
  String get aboutFeedbackBody =>
      'Τι δεν δούλεψε, τι σου άρεσε, τι θα ήθελες να έχει;';

  @override
  String get aboutFeedbackHint =>
      'π.χ. στη στάση Πειραιάς το 040 έδειχνε 3′ αλλά ήρθε σε 10′';

  @override
  String get aboutFeedbackLabel => 'Η γνώμη σου';

  @override
  String get aboutFeedbackAttach => 'Πρόσθεσε screenshot';

  @override
  String get aboutFeedbackImage => 'Εικόνα μαζί';

  @override
  String get aboutFeedbackImageRemove => 'Αφαίρεση εικόνας';

  @override
  String get aboutFeedbackImageError =>
      'Η εικόνα δεν διαβάστηκε. Δοκίμασε άλλη.';

  @override
  String get aboutFeedbackImageTooBig =>
      'Η εικόνα είναι πολύ μεγάλη. Δοκίμασε άλλη.';

  @override
  String get aboutFeedbackSend => 'Αποστολή';

  @override
  String get aboutFeedbackSending => 'Αποστολή…';

  @override
  String get aboutFeedbackFailed =>
      'Δεν στάλθηκε. Έλεγξε τη σύνδεση και ξαναδοκίμασε σε λίγο.';

  @override
  String get aboutFeedbackBusy =>
      'Πολλά μηνύματα αυτή τη στιγμή. Ξαναδοκίμασε σε ένα λεπτό.';

  @override
  String get aboutFeedbackBadImage =>
      'Η εικόνα δεν έγινε δεκτή. Αφαίρεσέ την ή δοκίμασε άλλη.';

  @override
  String get aboutFeedbackPrivacy =>
      'Δεν στέλνεται όνομα ή email. Μαζί πάνε αυτόματα η πόλη και η οθόνη, η έκδοση, η συσκευή και τα τελευταία αιτήματα και σφάλματα της εφαρμογής, για να βρούμε το πρόβλημα. Και η εικόνα, αν βάλεις.';

  @override
  String get aboutFeedbackWhatIsSent => 'Τι στέλνεται';

  @override
  String get aboutFeedbackThanks => 'Ευχαριστούμε, το πήραμε!';

  @override
  String get aboutFeedbackFollowAsk => 'Θες να μαθαίνεις τα νέα της εφαρμογής;';

  @override
  String get aboutFeedbackFollow => 'Ακολούθησε το @twiceuponatimes';

  @override
  String get aboutFeedbackAgain => 'Στείλε κι άλλο';

  @override
  String aboutExpiredTitle(String agency, String date) {
    return 'Το πρόγραμμα του $agency έληξε στις $date.';
  }

  @override
  String aboutExpiredBody(String agencyThe) {
    return '$agencyThe δεν έχει δημοσιεύσει ακόμα νέο πρόγραμμα δρομολογίων (GTFS), οπότε η εφαρμογή χρησιμοποιεί το τελευταίο. Οι θέσεις των οχημάτων είναι ζωντανές· οι καθυστερήσεις και τα δρομολόγια βγαίνουν από το παλιό πρόγραμμα, άρα είναι κατά προσέγγιση. Μόλις βγει νέο, η εφαρμογή το παίρνει αυτόματα.';
  }

  @override
  String aboutExpiredLink(String host) {
    return 'Το αρχείο στο $host';
  }

  @override
  String get aboutWhatsNew => 'Τι νέο';

  @override
  String get aboutWhatsNewLoading => 'Φόρτωση…';

  @override
  String get aboutWhatsNewFailed => 'Δεν φορτώθηκαν.';

  @override
  String get aboutWhatsNewOnGitHub => 'Δες τες στο GitHub ›';

  @override
  String get aboutWhatsNewEmpty => 'Καμία έκδοση ακόμα.';

  @override
  String get aboutWhatsNewAll => 'Όλες οι εκδόσεις ›';

  @override
  String get updateTitle => 'Νέα έκδοση διαθέσιμη';

  @override
  String updateVersions(String installed, String available) {
    return 'Έκδοση $installed → $available';
  }

  @override
  String get updateFallback =>
      'Διορθώσεις και βελτιώσεις. Δες όλα όσα άλλαξαν στο κατάστημα.';

  @override
  String get updateNow => 'Ενημέρωση';

  @override
  String get updateLater => 'Αργότερα';

  @override
  String get updateFailed =>
      'Η ενημέρωση δεν ξεκίνησε. Άνοιξε το κατάστημα για να δοκιμάσεις ξανά.';

  @override
  String get updateFlexibleReady =>
      'Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…';

  @override
  String get updateCompleteFailed =>
      'Η εγκατάσταση δεν ολοκληρώθηκε. Δοκίμασε ξανά.';

  @override
  String aboutDate(int day, String month) {
    return '$day $month';
  }

  @override
  String get settingsTheme => 'Θέμα';

  @override
  String get settingsThemeSystem => 'Σύστημα';

  @override
  String get settingsThemeLight => 'Ανοιχτό';

  @override
  String get settingsThemeDark => 'Σκούρο';

  @override
  String get settingsWalk => 'Περπάτημα ως τη στάση του σπιτιού';

  @override
  String get settingsWalkNote => 'Για τον κανόνα «πότε να φύγω».';

  @override
  String get settingsPlanView => 'Προβολή διαδρομών';

  @override
  String get settingsPlanViewNote =>
      'Η χρονογραμμή βάζει όλες τις διαδρομές σε έναν άξονα ώρας. Αλλάζει και με το κουμπί πάνω από τις διαδρομές.';

  @override
  String get settingsLiveCard => 'Live στην οθόνη κλειδώματος';

  @override
  String get settingsLiveCardBody =>
      'Για νέες ειδοποιήσεις και διαδρομές. Η επιλογή αλλάζει και κάθε φορά χωριστά.';

  @override
  String get settingsLineDisruptions => 'Αλλαγές στις αγαπημένες γραμμές';

  @override
  String get noticeOpenOasa => 'Διάβασε την ανακοίνωση του ΟΑΣΑ';

  @override
  String get noticeOpenFailed => 'Η ανακοίνωση δεν άνοιξε. Δοκίμασε ξανά.';

  @override
  String get settingsLineDisruptionsBody =>
      'Για ανακοινώσεις του ΟΑΣΑ, στέλνουμε στο push.staseis.gr τους κωδικούς των αγαπημένων γραμμών λεωφορείων και τρόλεϊ στην Αθήνα και το αναγνωριστικό ειδοποιήσεων του iPhone.';

  @override
  String get settingsLineDisruptionsNoLines =>
      'Πρόσθεσε μια γραμμή λεωφορείου ή τρόλεϊ στα αγαπημένα σου.';

  @override
  String settingsLineDisruptionsLimited(int limit) {
    return 'Οι ανακοινώσεις καλύπτουν μόνο τις $limit πρώτες αγαπημένες γραμμές λεωφορείων και τρόλεϊ, με σειρά κωδικού.';
  }

  @override
  String get settingsLineDisruptionsPending =>
      'Η ενεργοποίηση εκκρεμεί. Θα δοκιμάσουμε ξανά όταν συνδεθείς ή ανοίξεις την εφαρμογή.';

  @override
  String get settingsLineDisruptionsRejected =>
      'Η ενημέρωση απέτυχε. Τυχόν προηγούμενες ειδοποιήσεις μπορεί να συνεχιστούν. Άλλαξε τις αγαπημένες γραμμές για νέα δοκιμή.';

  @override
  String get settingsLineDisruptionsPermission =>
      'Επίτρεψε τις ειδοποιήσεις στις Ρυθμίσεις του iPhone για ενεργοποίηση.';

  @override
  String get settingsLineDisruptionsRemoving =>
      'Η απενεργοποίηση εκκρεμεί. Θα δοκιμάσουμε ξανά όταν συνδεθείς ή ανοίξεις την εφαρμογή.';

  @override
  String get settingsLastBus => 'Τελευταίο λεωφορείο για το σπίτι';

  @override
  String get settingsLastBusBody =>
      'Κάθε βράδυ στις 21:00 θα λαμβάνεις υπενθύμιση για το τελευταίο λεωφορείο της στάσης «Σπίτι».';

  @override
  String get settingsMapHelp => 'Πώς διαβάζεται ο χάρτης';

  @override
  String get settingsMapHelpBody =>
      'Χρώματα, σύμβολα, από πού έρχονται οι χρόνοι';

  @override
  String get settingsDeleteAll => 'Διαγραφή όλων των δεδομένων';

  @override
  String get settingsDeleteAllBody =>
      'Αγαπημένα, μέρη, ειδοποιήσεις, ρυθμίσεις. Η εφαρμογή ξεκινά από την αρχή.';

  @override
  String get settingsDeleteAllTitle => 'Διαγραφή όλων των δεδομένων;';

  @override
  String get settingsDeleteAllWarning =>
      'Θα διαγραφούν από αυτό το κινητό τα αγαπημένα, τα μέρη, οι ειδοποιήσεις και οι ρυθμίσεις. Δεν αναιρείται.';

  @override
  String get welcomeHomeTitle => 'Καλώς ήρθες στις Στάσεις';

  @override
  String get welcomeHomeBody =>
      'Κάθε λεωφορείο, μετρό και τραμ στον χάρτη, ζωντανά. Πάτα μια στάση για αφίξεις και κράτα τις αγαπημένες σου.';

  @override
  String get welcomeStopTitle => 'Στάσεις και αγαπημένα';

  @override
  String get welcomeStopBody =>
      'Πάτα μια στάση για να δεις τι έρχεται και σε πόσα λεπτά. Με το αστέρι την κρατάς στα αγαπημένα.';

  @override
  String get welcomeAlertTitle => 'Πες μου πότε να φύγω';

  @override
  String get welcomeAlertBody =>
      'Πάτα το καμπανάκι δίπλα σε ένα λεωφορείο και θα σε ειδοποιήσουμε λίγο πριν φτάσει. Ή φτιάξε κανόνα για κάθε πρωί.';

  @override
  String get welcomePlanTitle => 'Διαδρομές & ειδοποιήσεις';

  @override
  String get welcomePlanBody =>
      'Βρες διαδρομές με ζωντανούς χρόνους και πάτα το καμπανάκι σε μια στάση για να ξέρεις πότε να φύγεις.';

  @override
  String get welcomeSkip => 'Παράλειψη';

  @override
  String get welcomeNotNow => 'Όχι τώρα';

  @override
  String get welcomeStart => 'Ξεκίνα';

  @override
  String get welcomePermissionsTitle => 'Δύο άδειες';

  @override
  String get welcomePermissionsBody =>
      'Και οι δύο είναι προαιρετικές. Τις αλλάζεις όποτε θέλεις από τις ρυθμίσεις του κινητού.';

  @override
  String get welcomePrivacyTitle => 'Χωρίς λογαριασμό, διαφημίσεις ή tracking';

  @override
  String get welcomePrivacyBody =>
      'Η θέση σου, το σπίτι και η δουλειά μένουν στο κινητό σου.';

  @override
  String get welcomeLocationTitle => 'Τοποθεσία';

  @override
  String get welcomeLocationBody =>
      'Για τις στάσεις κοντά σου και τον χρόνο περπατήματος. Η θέση μένει στο κινητό.';

  @override
  String get welcomeNotificationsTitle => 'Ειδοποιήσεις';

  @override
  String get welcomeNotificationsBody =>
      'Για να σου λέμε πότε να φύγεις και πότε φτάνει το λεωφορείο σου. Αν ενεργοποιήσεις τις ανακοινώσεις ΟΑΣΑ στο iPhone, στέλνουμε τους κωδικούς των αγαπημένων γραμμών σου στον διακομιστή ειδοποιήσεων.';

  @override
  String get welcomeGranted => 'Δόθηκε';

  @override
  String get welcomeDenied => 'Δεν δόθηκε · δοκίμασε ξανά';

  @override
  String get welcomeAllow => 'Επίτρεψε';

  @override
  String statsDayName(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'mon': 'Δευτέρα',
      'tue': 'Τρίτη',
      'wed': 'Τετάρτη',
      'thu': 'Πέμπτη',
      'fri': 'Παρασκευή',
      'sat': 'Σάββατο',
      'other': 'Κυριακή',
    });
    return '$_temp0';
  }

  @override
  String statsMonthName(String month) {
    String _temp0 = intl.Intl.selectLogic(month, {
      'jan': 'Ιανουαρίου',
      'feb': 'Φεβρουαρίου',
      'mar': 'Μαρτίου',
      'apr': 'Απριλίου',
      'may': 'Μαΐου',
      'jun': 'Ιουνίου',
      'jul': 'Ιουλίου',
      'aug': 'Αυγούστου',
      'sep': 'Σεπτεμβρίου',
      'oct': 'Οκτωβρίου',
      'nov': 'Νοεμβρίου',
      'other': 'Δεκεμβρίου',
    });
    return '$_temp0';
  }

  @override
  String statsDate(String weekday, int day, String month) {
    return '$weekday $day $month';
  }

  @override
  String get statsTitle => 'Στατιστικά δικτύου';

  @override
  String get statsTabYesterday => 'Χθες';

  @override
  String get statsTabTrends => 'Τάσεις';

  @override
  String get statsLongError => 'Δεν φόρτωσαν οι προηγούμενες μέρες.';

  @override
  String get statsNeedDays => 'Χρειάζονται τουλάχιστον 2 πλήρεις μέρες.';

  @override
  String statsLastDays(int count) {
    return 'Οι τελευταίες $count πλήρεις μέρες';
  }

  @override
  String get statsSpeedByHour => 'Μέση ταχύτητα ανά ώρα';

  @override
  String get statsSpeedNote =>
      'Η μπάρα: από την πιο αργή ως την πιο γρήγορη μέρα. Η τελεία: όλες μαζί.';

  @override
  String get statsWeekdaysWeekends => 'Καθημερινές και Σαββατοκύριακα';

  @override
  String statsKmhWeekdays(int count) {
    return 'χλμ/ώ καθημερινές ($count)';
  }

  @override
  String statsKmhWeekends(int count) {
    return 'χλμ/ώ Σ/Κ ($count)';
  }

  @override
  String get statsBusesByHour => 'Λεωφορεία ανά ώρα';

  @override
  String get statsLegendWeekday => 'καθημερινή';

  @override
  String get statsLegendWeekend => 'Σαββατοκύριακο';

  @override
  String statsChanged(String date) {
    return 'Γραμμές που άλλαξαν ($date)';
  }

  @override
  String statsComparedWeekdays(int count) {
    return 'Σε σχέση με $count προηγούμενες καθημερινές.';
  }

  @override
  String statsComparedWeekends(int count) {
    return 'Σε σχέση με $count προηγούμενες μέρες Σαββατοκύριακου.';
  }

  @override
  String get statsLongSource =>
      'Μόνο πλήρεις μέρες (χωρίς κενά στις καταγραφές). Πηγή: καταγραφές θέσεων των λεωφορείων από τον server μας.';

  @override
  String get statsAccuracyTitle => 'Ακρίβεια των αφίξεων';

  @override
  String statsAccuracyRead(String from, String to, int measured, int stops) {
    final intl.NumberFormat measuredNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String measuredString = measuredNumberFormat.format(measured);

    return '$from–$to: $measuredString προβλέψεις σε $stops στάσεις, με λεωφορείο έως 20′ μακριά.';
  }

  @override
  String get statsAccuracyColIn => 'Έρχεται σε';

  @override
  String get statsAccuracyColUsually => 'Συνήθως';

  @override
  String get statsAccuracyColWithin => 'Μέσα σε 2′';

  @override
  String get statsAccuracyUpTo5 => 'έως 5′';

  @override
  String statsAccuracySaid(String range, String error, int pct) {
    return 'Λεωφορείο που έρχεται σε $range: συνήθως πέφτουμε έξω $error, $pct% μέσα σε 2 λεπτά';
  }

  @override
  String statsAccuracyNote(int pct) {
    return 'Η ώρα άφιξης που δείχνει ο χάρτης, μπροστά στην ώρα που πέρασε το λεωφορείο από τη στάση (GPS). «Συνήθως»: οι μισές προβλέψεις πέφτουν έξω λιγότερο. Πάνω από 20′ η πρόβλεψη είναι πιο χοντρική, γιατί το λεωφορείο συχνά δεν έχει ξεκινήσει ακόμα. Σε $pct% των προβλέψεων δεν είδαμε το λεωφορείο να περνά (συνήθως κενό στο GPS) και δεν μετράνε. Ανανεώνεται κάθε εβδομάδα.';
  }

  @override
  String get statsWorst => 'Χειρότερες γραμμές';

  @override
  String statsDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count μέρες',
      one: '1 μέρα',
    );
    return '$_temp0';
  }

  @override
  String get statsMissedTitle => 'Δρομολόγια που δεν έγιναν';

  @override
  String get statsNoLines => 'Καμία γραμμή με αρκετά δρομολόγια.';

  @override
  String statsMissedOf(int missed, int measured) {
    return '$missed από $measured δεν έγιναν';
  }

  @override
  String statsExpiredDays(int expired, int count) {
    return '$expired από τις $count μέρες μετρήθηκαν με παλιό πρόγραμμα: κάποια «χαμένα» δρομολόγια μπορεί να μην υπάρχουν πια.';
  }

  @override
  String get statsSlowest => 'Πιο αργές';

  @override
  String statsKmh(String speed) {
    return '$speed χλμ/ώ';
  }

  @override
  String statsHours(int count) {
    return '$count ώρες';
  }

  @override
  String get statsNoDelayNote =>
      'Καθυστέρηση ανά δρομολόγιο δεν καταγράφεται ακόμη· εδώ μετράνε τα χαμένα δρομολόγια και η ταχύτητα.';

  @override
  String get statsStartDelayTitle => 'Καθυστέρηση στην αφετηρία';

  @override
  String statsStartDelayRow(String mean, int p90) {
    return 'μέση $mean′ · 9 στις 10 κάτω από $p90′';
  }

  @override
  String statsStartDelayRuns(int count) {
    return '$count αναχ.';
  }

  @override
  String get statsStartDelayNone =>
      'Καμία γραμμή με αρκετές μετρημένες αναχωρήσεις ακόμη.';

  @override
  String statsStartDelayNote(int min) {
    return 'Λεπτά που έφυγε το λεωφορείο από την αφετηρία μετά την ώρα του ημερήσιου προγράμματος (μείον: νωρίτερα). Μετράνε μόνο αναχωρήσεις που είδαμε να ξεκινούν και γραμμές με τουλάχιστον $min αναχωρήσεις.';
  }

  @override
  String statsTrend(String speed, String usual) {
    return '$speed χλμ/ώ (συνήθως $usual)';
  }

  @override
  String get statsDayError => 'Δεν φόρτωσαν τα στατιστικά.';

  @override
  String get statsBuses => 'λεωφορεία';

  @override
  String get statsLines => 'γραμμές';

  @override
  String get statsAvgKmh => 'μέση χλμ/ώ';

  @override
  String get statsSlowLines => 'Πιο αργές γραμμές';

  @override
  String get statsFastLines => 'Πιο γρήγορες γραμμές';

  @override
  String get statsDaySource =>
      'Πηγή: καταγραφές θέσεων των λεωφορείων από τον server μας. Ανανεώνεται μία φορά τη μέρα.';

  @override
  String get statsTrips => 'Δρομολόγια';

  @override
  String statsTripsShare(int percent) {
    return 'Έγινε το $percent% των δρομολογίων';
  }

  @override
  String statsRunOf(int run, int measured) {
    return '$run από $measured';
  }

  @override
  String statsExpired(String date) {
    return 'Η σύγκριση γίνεται με το πρόγραμμα της $date, γιατί νεότερο δεν έχει δημοσιευτεί. Μερικά δρομολόγια που λείπουν μπορεί να μην υπάρχουν πια.';
  }

  @override
  String statsPlanDaily(String agencyOf) {
    return 'Η σύγκριση γίνεται με το ημερήσιο πρόγραμμα $agencyOf.';
  }

  @override
  String get statsCitybusPlan =>
      'Τα δρομολόγια μετρούν με το ωράριο του citybus.gr. Λεωφορείο χωρίς κωδικό δρομολογίου ταιριάζει σε δρομολόγιο περίπου 3 φορές στις 4, άρα κάποια δρομολόγια που έγιναν μετρούν σαν να μη φάνηκαν.';

  @override
  String statsExpiredMixed(int count, String gtfs) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count γραμμές',
      one: '1 γραμμή',
    );
    return 'Για $_temp0 χωρίς ημερήσιο πρόγραμμα, η σύγκριση γίνεται με το ληγμένο επίσημο πρόγραμμα (GTFS), από την έκδοση $gtfs.';
  }

  @override
  String statsUnseen(int count) {
    return '$count γραμμές χωρίς κανένα δρομολόγιο';
  }

  @override
  String statsKmHours(int km, int hours) {
    return '$km χλμ · $hours ώρες';
  }

  @override
  String widgetsLive(String time) {
    return 'ζωντανά: $time';
  }

  @override
  String widgetsLate(int minutes) {
    return 'αργεί $minutes′';
  }

  @override
  String widgetsEarly(int minutes) {
    return 'νωρίτερα $minutes′';
  }

  @override
  String get widgetsFromTimetable => 'από το πρόγραμμα';

  @override
  String get widgetsEstimate => 'εκτίμηση';

  @override
  String widgetsStopsAway(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count στάσεις μακριά',
      one: '1 στάση μακριά',
    );
    return '$_temp0';
  }

  @override
  String widgetsThen(String times) {
    return 'μετά $times';
  }

  @override
  String widgetsReturn(String headsign) {
    return '$headsign (επιστροφή)';
  }

  @override
  String get widgetsOffline => 'Χωρίς σύνδεση';

  @override
  String widgetsLastData(String when) {
    return 'δεδομένα $when';
  }

  @override
  String get widgetsLiveNote => 'Live';

  @override
  String widgetsUpdatedAt(String time) {
    return 'Τελευταία ενημέρωση $time';
  }

  @override
  String widgetsLineTooltip(String line) {
    return 'Η γραμμή $line';
  }

  @override
  String get lineRemoveMine => 'Βγάλε από τις γραμμές μου';

  @override
  String get lineAddMine => 'Στις γραμμές μου';

  @override
  String get lineMaxMine =>
      'Ως 5 γραμμές. Βγάλε μία από τις γραμμές σου πρώτα.';

  @override
  String get lineNow => 'Τώρα';

  @override
  String get lineTimetable => 'Δρομολόγια';

  @override
  String get lineAll => 'Όλες';

  @override
  String get lineStopsLink => 'στάσεις';

  @override
  String get lineStopsTitle => 'Στάσεις';

  @override
  String get lineScheduleError => 'Δεν φόρτωσαν τα δρομολόγια.';

  @override
  String get lineScheduleMissing => 'Τα δρομολόγια δεν είναι ακόμη διαθέσιμα.';

  @override
  String get lineNoRunsToday => 'Κανένα δρομολόγιο σήμερα.';

  @override
  String lineExpired(String agency) {
    return 'Το πρόγραμμα του $agency έχει λήξει: δείχνουμε τις ώρες του παλιού για την ίδια μέρα της εβδομάδας.';
  }

  @override
  String lineRunsToday(int count) {
    return '$count δρομολόγια σήμερα';
  }

  @override
  String lineRanSoFar(int seen, int known) {
    return 'έγιναν $seen από $known ως τώρα';
  }

  @override
  String lineSourceDaily(String agency) {
    return 'Πρόγραμμα ημέρας $agency, ώρα αναχώρησης από την αφετηρία.';
  }

  @override
  String lineSource(String agency) {
    return 'Πρόγραμμα $agency, ώρα αναχώρησης από την αφετηρία. Διαγραμμένη: δεν φάνηκε λεωφορείο.';
  }

  @override
  String get lineNoGps => 'Κανένα λεωφορείο με GPS τώρα.';

  @override
  String get lineEnRoute => 'στη διαδρομή';

  @override
  String lineNextStop(String stop) {
    return 'επόμενη: $stop';
  }

  @override
  String get lineStopsAndBuses => 'Στάσεις και λεωφορεία τώρα';

  @override
  String lineFirstStop(String stop) {
    return '$stop · αφετηρία';
  }

  @override
  String lineLastStop(String stop) {
    return '$stop · τέρμα';
  }

  @override
  String lineYourStop(String stop) {
    return '$stop · η στάση σου';
  }

  @override
  String lineNearYou(String stop) {
    return '$stop · κοντά σου';
  }

  @override
  String lineBehind(int n) {
    return '$n′ πίσω από το επόμενο';
  }

  @override
  String lineGapBig(int n) {
    return '$n′ κενό από το επόμενο';
  }

  @override
  String get lineBunchedNext => 'σχεδόν μαζί με το επόμενο';

  @override
  String get lineFoldOpen => 'άνοιξε';

  @override
  String lineStarts(int n) {
    return '$n αφετηρίες · πάτα μία για τη διαδρομή της';
  }

  @override
  String lineFromRoute(String name) {
    return 'Από $name';
  }

  @override
  String lineRouteStops(int n) {
    return '$n στάσεις';
  }

  @override
  String linePickRoute(int n) {
    return 'Διάλεξε διαδρομή ($n)';
  }

  @override
  String get lineAllRoutes => 'Όλες οι διαδρομές';

  @override
  String lineVia(String name, String via) {
    return '$name · μέσω $via';
  }

  @override
  String get lineOtherStart => 'Σε άλλο σκέλος της γραμμής';

  @override
  String get lineLoading => 'Φόρτωση…';

  @override
  String get lineNoneOnWay => 'Κανένα καθ’ οδόν τώρα';

  @override
  String lineAlertTooltip(String line, String stop) {
    return 'Ειδοποίηση για το $line στη στάση $stop';
  }

  @override
  String get lineWalkDirections => 'Οδηγίες με τα πόδια ως τη στάση';

  @override
  String get serviceHitChannelName => 'Το λεωφορείο έρχεται';

  @override
  String get serviceHitChannelDescription =>
      'Ειδοποίηση όταν το λεωφορείο πλησιάζει στη στάση σου';

  @override
  String get serviceLiveChannelName => 'Live πορεία λεωφορείου';

  @override
  String get serviceLiveChannelDescription =>
      'Η πορεία του λεωφορείου σου ως τη στάση';

  @override
  String get serviceExactAlarmTitle => 'Να ξεκινά ακριβώς στην ώρα του;';

  @override
  String get serviceExactAlarmBody =>
      'Το Android θέλει την άδεια «Ξυπνητήρια και υπενθυμίσεις» για αυτό. Θα ανοίξουν οι ρυθμίσεις: άνοιξε τον διακόπτη και γύρνα πίσω. Χωρίς αυτήν, ο κανόνας ξεκινά, αλλά ίσως λίγα λεπτά αργότερα.';

  @override
  String get serviceExactAlarmLater => 'Όχι τώρα';

  @override
  String get serviceExactAlarmOpenSettings => 'Άνοιξε τις ρυθμίσεις';

  @override
  String get serviceRunningTitle => 'Στάσεις · live';

  @override
  String get serviceRunningText => 'Οι ειδοποιήσεις σου είναι ενεργές';

  @override
  String get serviceRuleStartsTitle => 'Ξεκινά ο κανόνας σου';

  @override
  String get serviceRuleStartsBody =>
      'Άνοιξε την εφαρμογή για live ειδοποιήσεις.';

  @override
  String get serviceNudgeTitleFriday =>
      'Βράδυ Παρασκευής · το τελευταίο για το σπίτι';

  @override
  String get serviceNudgeTitleSaturday =>
      'Βράδυ Σαββάτου · το τελευταίο για το σπίτι';

  @override
  String serviceNudgeBody(String line, String stop) {
    return 'Δες πότε φεύγει το τελευταίο $line για $stop και βάλε ειδοποίηση.';
  }

  @override
  String serviceNudgeLastRun(String line, String time, String from) {
    return 'Το τελευταίο $line φεύγει $time από $from. Θες ειδοποίηση;';
  }

  @override
  String serviceBoardedTitle(String line) {
    return 'Είσαι στο $line';
  }

  @override
  String serviceOneStopBefore(String stop) {
    return 'Θα σε ειδοποιήσουμε μία στάση πριν από $stop.';
  }

  @override
  String serviceTripTitle(String line) {
    return 'Ταξίδι με το $line';
  }

  @override
  String serviceTripText(String stop) {
    return 'Μόλις ανέβεις, θα σε ειδοποιήσουμε μία στάση πριν από $stop.';
  }

  @override
  String get serviceIdleText =>
      'Θα σε ειδοποιήσουμε όταν πλησιάσει το λεωφορείο.';

  @override
  String get serviceNoBusYet => 'Δεν φαίνεται ακόμη λεωφορείο με GPS.';

  @override
  String serviceArrivingNow(String line, String stop) {
    return '$line τώρα · $stop';
  }

  @override
  String serviceArrivingIn(String line, String stop, String eta) {
    return '$line σε $eta · $stop';
  }

  @override
  String serviceArrivesAt(String time) {
    return 'φτάνει $time';
  }

  @override
  String get serviceNextStop => 'επόμενη στάση';

  @override
  String get serviceOfflineEstimate => 'χωρίς σήμα, εκτίμηση';

  @override
  String get serviceOffline => 'χωρίς σήμα';

  @override
  String get serviceLiveStale => 'Δεν ενημερώνεται · άνοιξε τις Στάσεις';

  @override
  String get serviceStop => 'Σταμάτα';

  @override
  String get homeWidgetMyStop => 'Η στάση μου';

  @override
  String homeWidgetNoBus(String place) {
    return '$place · κανένα λεωφορείο με GPS';
  }

  @override
  String ruleHitDelay(int min) {
    return 'καθυστέρηση $min′';
  }

  @override
  String ruleHitIn(int min) {
    return 'σε ~$min′';
  }

  @override
  String ruleHitNextStop(String line, String stop, String late) {
    return 'Το $line έρχεται: επόμενη στάση $stop$late.';
  }

  @override
  String ruleHitArrives(String line, String stop, String late, String eta) {
    return 'Το $line φτάνει στη στάση $stop$late$eta.';
  }

  @override
  String ruleHitStopsAway(
    String line,
    String stops,
    String stop,
    String late,
    String eta,
  ) {
    return 'Το $line είναι $stops πριν από $stop$late$eta.';
  }

  @override
  String ruleHitLateTitle(String line, int min) {
    return '$line αργεί $min′';
  }

  @override
  String ruleHitLateBody(String stop, String eta, String stops) {
    return 'Για τη στάση $stop$eta$stops.';
  }

  @override
  String ruleHitLateEta(int min) {
    return 'φτάνει σε ~$min′';
  }

  @override
  String ruleHitLeaveTitle(String line) {
    return 'Φύγε τώρα για το $line';
  }

  @override
  String ruleHitLeaveBody(String stop, String eta) {
    return 'Για να είσαι στη στάση $stop πριν έρθει$eta.';
  }

  @override
  String get ruleHitRideTitle => 'Κατέβα στην επόμενη';

  @override
  String ruleHitRideBody(String stop) {
    return 'Επόμενη στάση: $stop.';
  }

  @override
  String get cityAthensName => 'Αθήνα';

  @override
  String get cityAthensAgency => 'ΟΑΣΑ';

  @override
  String get cityAthensAgencyOf => 'του ΟΑΣΑ';

  @override
  String get cityAthensAgencyThe => 'Ο ΟΑΣΑ';

  @override
  String get cityAthensIn => 'στην Αθήνα';

  @override
  String get cityThessalonikiName => 'Θεσσαλονίκη';

  @override
  String get cityThessalonikiAgency => 'ΟΣΕΘ';

  @override
  String get cityThessalonikiAgencyOf => 'του ΟΣΕΘ';

  @override
  String get cityThessalonikiAgencyThe => 'Ο ΟΣΕΘ';

  @override
  String get cityThessalonikiIn => 'στη Θεσσαλονίκη';

  @override
  String get cityCitybusAgency => 'ΚΤΕΛ';

  @override
  String get cityCitybusAgencyOf => 'του Αστικού ΚΤΕΛ';

  @override
  String get cityCitybusAgencyThe => 'Το ΚΤΕΛ';

  @override
  String cityCitybusIn(String name) {
    return '$name';
  }

  @override
  String get serviceTagPartial => 'λίγα live';

  @override
  String get serviceTagTimetable => 'μόνο πρόγραμμα';

  @override
  String get serviceTagGaps => 'ελλιπές πρόγραμμα';

  @override
  String serviceNoteTimetable(String inName) {
    return '$inName τα λεωφορεία δεν στέλνουν θέση. Βλέπεις μόνο τις ώρες του προγράμματος.';
  }

  @override
  String serviceNotePartial(String inName) {
    return '$inName μόνο μερικά λεωφορεία στέλνουν θέση. Οι υπόλοιπες ώρες είναι από το πρόγραμμα.';
  }

  @override
  String serviceNoteGaps(String inName) {
    return '$inName το πρόγραμμα του citybus.gr είναι ελλιπές. Μπορεί να λείπουν δρομολόγια.';
  }

  @override
  String get menuCityFind => 'Βρες πόλη…';

  @override
  String get menuCityNone => 'Καμία πόλη.';

  @override
  String get menuCityOthers => 'Άλλες πόλεις (αστικά ΚΤΕΛ)';

  @override
  String mapInCityGo(String name) {
    return 'Η θέση σου είναι $name.';
  }

  @override
  String get mapInCityOpen => 'Άνοιξε';

  @override
  String get coreKindBusStop => 'στάση λεωφορείων';

  @override
  String get coreKindMetro => 'σταθμός μετρό';

  @override
  String get coreKindTram => 'στάση τραμ';

  @override
  String get coreKindRail => 'σταθμός προαστιακού';

  @override
  String get coreLastRunOnMonday => 'τη Δευτέρα';

  @override
  String get coreLastRunOnTuesday => 'την Τρίτη';

  @override
  String get coreLastRunOnWednesday => 'την Τετάρτη';

  @override
  String get coreLastRunOnThursday => 'την Πέμπτη';

  @override
  String get coreLastRunOnFriday => 'την Παρασκευή';

  @override
  String get coreLastRunOnSaturday => 'το Σάββατο';

  @override
  String get coreLastRunOnSunday => 'την Κυριακή';

  @override
  String get coreNearestMetro => 'Κοντινότερος σταθμός μετρό';

  @override
  String coreToward(String names) {
    return 'προς $names';
  }

  @override
  String coreDistanceM(int m) {
    return '$m μ.';
  }

  @override
  String coreDistanceKm(String km) {
    return '$km χλμ.';
  }

  @override
  String get compassN => 'Β';

  @override
  String get compassNE => 'ΒΑ';

  @override
  String get compassE => 'Α';

  @override
  String get compassSE => 'ΝΑ';

  @override
  String get compassS => 'Ν';

  @override
  String get compassSW => 'ΝΔ';

  @override
  String get compassW => 'Δ';

  @override
  String get compassNW => 'ΒΔ';

  @override
  String mapStopTowards(String dest) {
    return 'προς $dest';
  }

  @override
  String get mapNorthUp => 'Βόρειος πάνω';

  @override
  String get mapCompassOn => 'Γύρνα τον χάρτη με την πυξίδα';

  @override
  String get mapCompassOff => 'Σταμάτα την πυξίδα';

  @override
  String get mapAutoFrameOn =>
      'Αυτόματο ζουμ: ενεργό — πάτα για να το κλείσεις';

  @override
  String get mapAutoFrameOff =>
      'Αυτόματο ζουμ: κλειστό — πάτα για να το ανοίξεις';

  @override
  String lineStopsCount(int n) {
    return 'Στάσεις · $n';
  }

  @override
  String get lineStopsAll => 'Όλες';

  @override
  String get lineStopsFewer => 'Λιγότερες';

  @override
  String lineStopsFolded(int n) {
    return '$n στάσεις';
  }

  @override
  String lineBusesOn(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n λεωφορεία',
      one: '1 λεωφορείο',
    );
    return '$_temp0';
  }

  @override
  String get lineStats => 'Στατιστικά';

  @override
  String get qualitySectionTitle => 'Ποιότητα γραμμής';

  @override
  String get qualityYesterday => 'Χθες';

  @override
  String get qualityDayBefore => 'Προχθές';

  @override
  String get qualityWait => 'αναμονή';

  @override
  String qualityUsual(String min) {
    return '(κανονικά $min)';
  }

  @override
  String qualityOnTime(String n) {
    return '$n στα 10 δρομολόγια στην ώρα';
  }

  @override
  String get plannerTimed => 'Επόμενες διαδρομές';

  @override
  String get plannerNoTimes => 'Γραμμές κοντά, χωρίς ώρες';

  @override
  String get plannerTimedLoading => 'Ψάχνω διαδρομές με ώρες…';

  @override
  String get plannerTimedBusy => 'Ο planner είναι απασχολημένος, ξαναδοκιμάζω…';

  @override
  String get plannerLeaveNow => 'Φύγε τώρα';

  @override
  String plannerLeaveIn(int min) {
    return 'Φύγε σε $min′';
  }

  @override
  String plannerFromStop(String stop) {
    return 'από $stop';
  }

  @override
  String get plannerChangeEasy => 'αλλαγή άνετα';

  @override
  String get plannerChangeTight => 'αλλαγή οριακά';

  @override
  String get plannerTight => 'Οριακά';

  @override
  String get plannerTightMissed => 'Οριακά: η ανταπόκριση μάλλον χάνεται';

  @override
  String get plannerOnTime => 'Προλαβαίνεις';

  @override
  String plannerOnTimeChange(int min) {
    return 'Προλαβαίνεις · φτάνεις $min′ πριν την αλλαγή';
  }

  @override
  String plannerAlternative(String depart, String arrive, int mins) {
    return 'Πιο άνετη επιλογή: $depart → $arrive · $mins′';
  }

  @override
  String get plannerAlternativeSame => 'ίδια διάρκεια';

  @override
  String get plannerSeeAlternative => 'Δες την';

  @override
  String get plannerTightLeaveNow => 'Οριακά: ξεκίνα τώρα';

  @override
  String plannerTightLeaveIn(int min) {
    return 'Οριακά: $min′ για να ξεκινήσεις';
  }

  @override
  String get plannerTightChangeNow => 'Οριακά: αλλαγή χωρίς αναμονή';

  @override
  String plannerTightChangeIn(int min) {
    return 'Οριακά: αλλαγή με $min′ αναμονή';
  }

  @override
  String plannerChangeEasyAt(String stop) {
    return 'αλλαγή $stop άνετα';
  }

  @override
  String plannerChangeTightAt(String stop) {
    return 'αλλαγή $stop οριακά';
  }

  @override
  String get plannerScheduled => 'πρόγραμμα';

  @override
  String get plannerLiveDeparture => 'ζωντανά';

  @override
  String get plannerLikelyMissed => 'Μάλλον χάνεται';

  @override
  String get plannerMissedDeparture => 'μάλλον χάνεται · ώρα κατ’ εκτίμηση';

  @override
  String get plannerAsTimeline => 'Χρονογραμμή';

  @override
  String get plannerAsList => 'Λίστα';

  @override
  String get plannerTapBar => 'Πάτα μια μπάρα για να διαλέξεις.';

  @override
  String plannerGoAt(String clock) {
    return 'Φύγε $clock';
  }

  @override
  String get plannerSteps => 'Βήματα';

  @override
  String plannerChanges(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n αλλαγές',
      one: '1 αλλαγή',
    );
    return '$_temp0';
  }

  @override
  String plannerWalkM(int m) {
    return '$m μ. με τα πόδια';
  }

  @override
  String get routeTimedNote => 'Ώρες από το πρόγραμμα, όχι ζωντανά.';

  @override
  String get routeShowOnMap => 'Δες τη διαδρομή στον χάρτη';

  @override
  String get routeStepOnMap => 'Άνοιξε στον χάρτη';

  @override
  String get routeShareTelegram => 'Στείλε το στο Telegram';

  @override
  String get routeTelegramNote => 'Η διαδρομή και η ώρα έναρξης.';

  @override
  String routeTelegramOpened(String time) {
    return 'Άνοιξε το Telegram · Ξεκίνα στις $time';
  }

  @override
  String get routeStartReminder => 'Πες μου πότε να ξεκινήσω';

  @override
  String get routeStartReminderNote => 'Υπενθύμιση όταν έρθει η ώρα.';

  @override
  String routeStartReminderArmed(String time) {
    return 'Θα σου πω στις $time.';
  }

  @override
  String routeStartReminderSoon(String time, int mins) {
    return 'Θα σου πω στις $time (σε $mins′).';
  }

  @override
  String get routeStartReminderFailed => 'Δεν ορίστηκε υπενθύμιση εκκίνησης.';

  @override
  String get routeTelegramFailed => 'Δεν άνοιξε το Telegram.';

  @override
  String get routeStartReminderNow => 'Ώρα να ξεκινήσεις!';

  @override
  String routeStartReminderBody(String from, String to, String time) {
    return '$from → $to · Ξεκίνα στις $time';
  }

  @override
  String get stopNextArrivals => 'Επόμενες αφίξεις';

  @override
  String get stopCardLink => 'Κάρτα στάσης ›';

  @override
  String get stopPollNote => 'Ενημέρωση κάθε 30″';

  @override
  String routeShareHeader(String from, String to) {
    return 'Διαδρομή: $from → $to';
  }

  @override
  String routeShareRide(String line, String toward, String from, String to) {
    return '$line προς $toward: $from → $to';
  }

  @override
  String routeStopWait(int wait) {
    return 'Αναμονή στη στάση ~$wait′';
  }

  @override
  String get netDown => 'Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει';

  @override
  String netDownData(String when) {
    return 'Χωρίς σύνδεση · δεδομένα $when';
  }

  @override
  String netDownAgo(String ago) {
    return 'πριν $ago';
  }

  @override
  String netYesterday(String clock) {
    return 'χθες $clock';
  }

  @override
  String get netBack => 'Συνδέθηκε · ενημέρωση…';

  @override
  String get settingsOfflineMap => 'Χάρτης χωρίς δίκτυο';

  @override
  String settingsOfflineMapSize(int mb) {
    return '$mb MB στο κινητό · ενημερώνεται μόνο σε Wi-Fi';
  }

  @override
  String get settingsOfflineMapWait =>
      'Κατεβαίνει την επόμενη φορά που θα έχεις Wi-Fi (περίπου 40 MB)';

  @override
  String widgetsLastUpdate(String time) {
    return 'τελ. ενημέρωση: $time';
  }

  @override
  String get qualityDetailLabel => 'Λεπτομέρειες ποιότητας';

  @override
  String get qualityLevelNormal => 'κανονικά';

  @override
  String get qualityLevelWorse => 'λίγο χειρότερα από το συνηθισμένο';

  @override
  String get qualityLevelMuchWorse => 'πολύ χειρότερα από το συνηθισμένο';

  @override
  String get qualityLoading => 'Φόρτωση…';

  @override
  String get qualityNoData => 'χωρίς στοιχεία';

  @override
  String get qualityWeekdays => 'Κυ|Δε|Τρ|Τε|Πε|Πα|Σα';

  @override
  String get qualityWaitTitle => 'Μέση αναμονή στη στάση, τελευταίες 7 μέρες';

  @override
  String get qualityWaitNote =>
      'Διακεκομμένη: η αναμονή αν τα λεωφορεία έρχονταν ομοιόμορφα (το μισό του μεσοδιαστήματος).';

  @override
  String qualityWaitPasses(
    String word,
    String n,
    String window,
    String mean,
    String off,
  ) {
    return '$word: $n διελεύσεις$window, κάθε ~$mean′ κατά μέσο όρο$off.';
  }

  @override
  String qualityOffHeadway(String k) {
    return '· $k στις 10 ήρθαν μαζί με άλλο ή μετά από μεγάλο κενό';
  }

  @override
  String qualityOtpHead(String word, String measured) {
    return '$word, αναχώρηση από την αφετηρία ($measured δρομολόγια)';
  }

  @override
  String qualityKeyEarly(String n) {
    return 'νωρίτερα $n';
  }

  @override
  String qualityKeyOnTime(String n) {
    return 'στην ώρα $n';
  }

  @override
  String qualityKeyLate(String n) {
    return 'πιο αργά $n';
  }

  @override
  String get qualityOtpTitle => 'Στην ώρα, τελευταίες 7 μέρες';

  @override
  String qualityOtpNote(String window) {
    return '«Στην ώρα»: $window από το πρόγραμμα. Όποιο φεύγει νωρίτερα από αυτό μετράει εκτός, γιατί όποιος έρχεται στην ώρα το χάνει. Διακεκομμένη: 80%.';
  }

  @override
  String qualityWindowEarly(String early, String late) {
    return 'από $early′ νωρίτερα έως $late′ αργότερα';
  }

  @override
  String qualityWindowOnTime(String late) {
    return 'από την ώρα του έως $late′ αργότερα';
  }

  @override
  String get helpLevelBus =>
      'Όχημα της γραμμής που άνοιξες ή μιας από τις γραμμές σου: έχει το χρώμα της γραμμής. Το περίγραμμα το συγκρίνει με το συνηθισμένο αυτής της ώρας: πράσινο κανονικά, κίτρινο λίγο χειρότερα, κόκκινο πολύ χειρότερα, γκρι άγνωστο. Συχνή γραμμή: η απόσταση από το προηγούμενο όχημα· αραιή: η καθυστέρηση.';

  @override
  String get levelLegendTitle => 'Σε σύγκριση με το συνηθισμένο';

  @override
  String get levelLegendNormal => 'κανονικά';

  @override
  String get levelLegendWorse => 'λίγο χειρότερα';

  @override
  String get levelLegendMuchWorse => 'πολύ χειρότερα';

  @override
  String get levelLegendUnknown => 'άγνωστο';

  @override
  String get helpSlowRoute =>
      'Κίτρινο περίγραμμα στη διαδρομή: κίνηση πιο αργή από συνήθως· κόκκινο: πολύ πιο αργή. Πάτημα: η ταχύτητα.';

  @override
  String levelGap(int min) {
    return '$min′ μετά';
  }

  @override
  String get levelBunched => 'κολλητά';

  @override
  String get levelOnTime => 'στην ώρα';

  @override
  String levelLate(int min) {
    return '+$min′';
  }

  @override
  String levelEarly(int min) {
    return 'νωρίτερα $min′';
  }

  @override
  String get levelSlower => 'πιο αργό';

  @override
  String get levelMuchSlower => 'πολύ πιο αργό';

  @override
  String levelSegmentSpeed(String how, int speed, int usual) {
    return '$how: $speed km/h, συνήθως $usual';
  }

  @override
  String levelSegmentSpeedNoUsual(String how, int speed) {
    return '$how: $speed km/h';
  }

  @override
  String levelHeldNote(String age) {
    return 'Ενημέρωση σε εξέλιξη · επίπεδα πριν από $age';
  }

  @override
  String get routeFollowTrip => 'Ακολούθησε τη διαδρομή';

  @override
  String get routeFollowTripNote => 'Βήμα-βήμα στον χάρτη · και χωρίς σύνδεση';

  @override
  String get routeWalkMaps => 'Google Maps';

  @override
  String get routeWalkMapsTip => 'Οδηγίες με τα πόδια στο Google Maps';

  @override
  String routeWalkDist(int m) {
    return '~$m μ.';
  }

  @override
  String tripStepOf(int n, int total) {
    return 'Βήμα $n από $total';
  }

  @override
  String tripSuburbanLine(String name) {
    return 'Προαστιακό $name';
  }

  @override
  String tripWaitFor(String line) {
    return 'Περιμένεις το $line';
  }

  @override
  String tripRideOn(String line) {
    return 'Στο $line';
  }

  @override
  String get tripReplan => 'Βρες νέα διαδρομή';

  @override
  String get tripReroute => 'Νέα διαδρομή από εδώ';

  @override
  String get tripRerouteSearching =>
      'Εκτός διαδρομής · αναζήτηση νέας διαδρομής…';

  @override
  String get tripRerouteReady => 'Νέα διαδρομή από τη θέση σου';

  @override
  String get tripRerouteUndo => 'Αναίρεση';

  @override
  String get tripRerouteFailed => 'Δεν βρέθηκε νέα διαδρομή';

  @override
  String get tripRerouteOffline =>
      'Η αναπροσαρμογή χρειάζεται σύνδεση και θέση';

  @override
  String get tripRerouteFromHere => 'Η θέση μου';

  @override
  String tripMissed(String line) {
    return 'Το έχασες · περίμενε το επόμενο $line';
  }

  @override
  String get tripArrived => 'Έφτασες!';

  @override
  String tripFrom(String stop, String clock) {
    return 'από $stop · $clock';
  }

  @override
  String tripThenLine(String line, String clock) {
    return 'μετά το $line στις $clock';
  }

  @override
  String tripOffAt(String clock) {
    return 'κατεβαίνεις $clock';
  }

  @override
  String tripNext(String what) {
    return 'Μετά: $what';
  }

  @override
  String get tripNow => 'τώρα';

  @override
  String get tripAllSteps => 'Όλα τα βήματα';

  @override
  String get tripMore => 'Περισσότερα';

  @override
  String get tripStopBtn => 'Σταμάτα';

  @override
  String get tripStopped => 'Η διαδρομή σταμάτησε';

  @override
  String get tripWalkMaps => 'Οδηγίες στο Google Maps';

  @override
  String get tripFitTrip => 'Όλη η διαδρομή στον χάρτη';

  @override
  String get stationExits => 'Έξοδοι σταθμού';

  @override
  String stationExitsAll(int n) {
    return 'Όλες ($n)';
  }

  @override
  String get stationExitsFewer => 'Λιγότερες';

  @override
  String get stationExitElevator => 'Ανελκυστήρας';

  @override
  String routeExitVia(String name) {
    return 'Έξοδος: $name';
  }

  @override
  String routeEntryVia(String name) {
    return 'Είσοδος: $name';
  }

  @override
  String get tripCardWalkStop => 'Περπάτα ως τη στάση';

  @override
  String get tripCardEntry => 'Κατέβα στην αποβάθρα';

  @override
  String get tripCardExit => 'Βγες από τον σταθμό';

  @override
  String tripCardChange(String line) {
    return 'Αλλαγή σε $line';
  }

  @override
  String tripCardBusIn(String line, String min) {
    return 'το $line σε $min';
  }

  @override
  String tripCardRide(String line, String to) {
    return 'Στο $line → $to';
  }

  @override
  String tripCardGetOff(String stop) {
    return 'Κατεβαίνεις $stop';
  }

  @override
  String tripCardToward(String to) {
    return 'προς $to';
  }

  @override
  String tripCardMissedNext(String line, String min) {
    return 'Το έχασες · επόμενο $line σε $min';
  }

  @override
  String tripCardMissed(String line) {
    return 'Το έχασες το $line';
  }

  @override
  String get tripMomentLeave => 'Φύγε τώρα';

  @override
  String tripMomentBus(String line) {
    return 'Έρχεται το $line';
  }

  @override
  String get tripMomentOff => 'Κατέβα στην επόμενη';

  @override
  String get tripMomentTransfer => 'Αλλαγή';

  @override
  String get tripMomentMissed => 'Το έχασες';

  @override
  String get tripServiceTitle => 'Ακολουθείς τη διαδρομή';

  @override
  String get plannerEstShort => 'εκτ.';

  @override
  String plannerRailWalk(int walk) {
    return 'Περπάτημα $walk′ συνολικά · τρένο κάθε 15–60′ (πρόγραμμα, όχι live)';
  }

  @override
  String plannerRailWait(int wait) {
    return 'Προαστιακός κατά προσέγγιση, αναμονή ~$wait′· live τρένα στον σταθμό.';
  }

  @override
  String get routeSearchingTrain => 'Αναζήτηση τρένου…';

  @override
  String routeTrainLive(String eta, String clock) {
    return 'Το τρένο σε $eta ($clock)';
  }

  @override
  String get routeTrainTooEarly => 'Το τρένο φεύγει πριν φτάσεις στην αποβάθρα';

  @override
  String routeTrainCancelled(String clock) {
    return 'Το τρένο των $clock ακυρώθηκε';
  }

  @override
  String routeTrainNotOnBoard(String clock) {
    return 'Το τρένο του σχεδίου ($clock) δεν φαίνεται στον πίνακα';
  }

  @override
  String routeStasyNext(String eta, String clock) {
    return 'Επόμενο σε ~$eta ($clock)';
  }

  @override
  String vehicleSeeStop(String stop) {
    return 'Δες τη στάση $stop';
  }

  @override
  String get settingsLanguage => 'Γλώσσα';

  @override
  String get settingsLanguageSystem => 'Συστήματος';

  @override
  String get settingsGroupLook => 'Εμφάνιση και γλώσσα';

  @override
  String get settingsGroupTrips => 'Μετακινήσεις';

  @override
  String get settingsGroupMap => 'Χάρτης';

  @override
  String get settingsGroupAlerts => 'Ειδοποιήσεις';

  @override
  String get settingsGroupData => 'Δεδομένα';

  @override
  String get languageGreek => 'Ελληνικά';

  @override
  String get languageEnglish => 'English';

  @override
  String get alertIosPushNote =>
      'Στο iPhone έρχεται ως ειδοποίηση και φαίνεται στην οθόνη κλειδώματος, και με την εφαρμογή κλειστή.';

  @override
  String get stationTripTitle => 'Για τη διαδρομή σου';

  @override
  String stationTripLine(String line) {
    return 'Για τη διαδρομή σου: $line';
  }

  @override
  String stationTripLineToward(String line, String toward) {
    return 'Για τη διαδρομή σου: $line προς $toward';
  }

  @override
  String stationTripGate(String name) {
    return 'Είσοδος/έξοδος: $name';
  }

  @override
  String get stationTripShowAll =>
      'Εμφάνιση όλου του σταθμού (έξοδοι & στάσεις)';

  @override
  String get stationTripShowLess => 'Μόνο ό,τι χρειάζεται η διαδρομή';

  @override
  String get tripPrevStep => 'Δες το προηγούμενο';

  @override
  String get tripNextStep => 'Δες το επόμενο';

  @override
  String get tripPreviewBack => 'Προεπισκόπηση · Επιστροφή στο τρέχον';

  @override
  String get plannerLaterPassed => 'Η ώρα πέρασε. Διάλεξε νέα ώρα.';

  @override
  String get plannerOtherRoutes => 'Άλλες διαδρομές';

  @override
  String tripLinkMissed(String line) {
    return 'Δεν προλαβαίνεις το $line';
  }

  @override
  String tripLinkWhy(int min) {
    return 'το τρένο αργεί $min′';
  }

  @override
  String tripTrainCancelled(String line) {
    return 'Το τρένο $line ακυρώθηκε';
  }

  @override
  String get departureToday => 'Σήμερα';

  @override
  String get departureTomorrow => 'Αύριο';

  @override
  String get placeSaveAction => 'Αποθήκευση μέρους';

  @override
  String get placeSaveOther => 'Άλλο όνομα';

  @override
  String placeSavedAs(String name) {
    return 'Αποθηκεύτηκε ως $name';
  }

  @override
  String placeReplaceQuestion(String name) {
    return 'Αντικατάσταση του μέρους «$name»;';
  }

  @override
  String get placeReplaceAction => 'Αντικατάσταση';

  @override
  String get placeSaveFailed => 'Η αποθήκευση απέτυχε';

  @override
  String get placeEmojiTitle => 'Εικονίδιο μέρους';

  @override
  String nearestMetroSuggestion(int metres) {
    return 'Πλησιέστερο μετρό · $metres μ.';
  }

  @override
  String get mapTracks => 'Γραμμές και συρμοί';

  @override
  String get mapTracksHint =>
      'Μετρό και τραμ από πρόγραμμα (~) · Προαστιακός από GPS';

  @override
  String get stopArrivalsSchedule => 'Πρόγραμμα';

  @override
  String get stopArrivalsLoading => 'Φόρτωση αφίξεων…';

  @override
  String get stopArrivalsUnknown => 'Δεν υπάρχουν στοιχεία αφίξεων';

  @override
  String get stopArrivalsEmpty => 'Δεν υπάρχουν επόμενες αφίξεις';

  @override
  String get stopArrivalsStale => 'Παλιά δεδομένα';

  @override
  String stopArrivalsCode(String code) {
    return 'Κωδ. $code';
  }

  @override
  String widgetStopPick(String name) {
    return 'Στάση widget · $name';
  }

  @override
  String get widgetStopAdd => 'Προσθήκη στην αρχική οθόνη';

  @override
  String get widgetStopEmpty => 'Πρόσθεσε μια στάση στα Αγαπημένα';

  @override
  String get tripBoarded => 'Επιβιβάστηκα';

  @override
  String get tripUndoBoarding => 'Αναίρεση επιβίβασης';

  @override
  String get tripAlighted => 'Κατέβηκα';

  @override
  String get tripReached => 'Έφτασα';

  @override
  String get tripReachedPlatform => 'Είμαι στην αποβάθρα';

  @override
  String get tripExitedStation => 'Βγήκα από τον σταθμό';

  @override
  String get tripAlightAlerts => 'Ειδοποιήσεις αποβίβασης';

  @override
  String tripAlightNext(String stop) {
    return 'Επόμενη στάση: $stop';
  }

  @override
  String tripAlightNow(String stop) {
    return 'Κατέβα τώρα: $stop';
  }

  @override
  String get tripAlightPrepare => 'Ετοιμάσου να κατέβεις';

  @override
  String get tripAlightScheduled => 'Πλησιάζει η αποβίβαση';

  @override
  String tripAlightTimetable(String time) {
    return 'Πρόγραμμα $time';
  }

  @override
  String get searchLocalOffline => 'Χωρίς σύνδεση · Τοπικά αποτελέσματα';

  @override
  String get eveningHomeTitle => 'Τελευταία για σπίτι';

  @override
  String get eveningOptions => 'Επιλογές για το σπίτι';

  @override
  String get eveningUnavailable => 'Οι ώρες αναχώρησης δεν είναι διαθέσιμες.';

  @override
  String get eveningNoTrips => 'Δεν βρέθηκε άλλη διαδρομή για απόψε.';

  @override
  String get eveningTimetable => 'βάσει προγράμματος';

  @override
  String eveningWalk(int min) {
    return 'Περπάτημα $min′ · Google Maps';
  }

  @override
  String eveningPlanB(String lines, String time) {
    return 'Αν το χάσεις, πάρε $lines · φύγε στις $time';
  }

  @override
  String get eveningAlert => 'Ειδοποίηση αναχώρησης για το τελευταίο';

  @override
  String get eveningCancelAlert => 'Ακύρωση ειδοποίησης';

  @override
  String eveningAlertElsewhere(String time) {
    return 'Υπενθύμιση από άλλη τοποθεσία · $time';
  }

  @override
  String get eveningAlertFailed => 'Δεν ορίστηκε ειδοποίηση αναχώρησης.';

  @override
  String searchCityBar(String city) {
    return 'Πόλη: $city · Αλλαγή πόλης';
  }

  @override
  String get searchCityHint => 'Πόλη · πάτα για αλλαγή πόλης';

  @override
  String routeShareStart(String time) {
    return 'Ξεκίνα στις $time';
  }

  @override
  String routeStartAtFollow(String time) {
    return 'Ξεκίνα στις $time · Ακολούθησε';
  }

  @override
  String routeToward(String toward) {
    return 'προς $toward';
  }

  @override
  String get routeLiveShort => 'Live';

  @override
  String get routeScheduledShort => 'Πρόγρ.';

  @override
  String get plannerBestChoice => 'Καλύτερη επιλογή';

  @override
  String get plannerFirstToArrive => 'όποιο έρθει πρώτο';

  @override
  String get saveAsHome => 'Αποθήκευση ως σπίτι';

  @override
  String get savedHomeCurrent => 'Αποθηκευμένο ως σπίτι';

  @override
  String savedAsHome(String place) {
    return 'Αποθηκεύτηκε ως σπίτι: $place';
  }

  @override
  String get routeTelegramBotOpened => 'Άνοιξε το @oasa_bus_bot';

  @override
  String ruleLeaveInRange(int low, int high) {
    return 'Φύγε σε $low–$high′';
  }

  @override
  String ruleLeaveDelayedTitle(String line, int min) {
    return '$line: καθυστέρηση +$min′';
  }

  @override
  String ruleLeaveDelayedBody(String stop, String eta) {
    return 'Πλησιάζει στη στάση $stop σε $eta.';
  }

  @override
  String get vehicleDetails => 'Λεπτομέρειες οχήματος';

  @override
  String etaEstimateSemantics(String time) {
    return 'εκτίμηση: $time';
  }

  @override
  String etaScheduledSemantics(String time) {
    return 'προγραμματισμένο: $time';
  }

  @override
  String get menuUpdatesToday => 'Ενημερώσεις σήμερα';

  @override
  String get alertsYourLines => 'Για τις γραμμές και στάσεις σου';

  @override
  String get alertsAll => 'Όλες οι ενημερώσεις';

  @override
  String get alertsEmpty => 'Δεν υπάρχουν ενεργές ενημερώσεις σήμερα.';

  @override
  String get alertsError => 'Δεν φορτώθηκαν οι ενημερώσεις.';

  @override
  String get alertsOpenNotice => 'Άνοιγμα ανακοίνωσης';

  @override
  String get alertsImpactStrike => 'Απεργία';

  @override
  String get alertsImpactStopSkipped => 'Δεν σταματά εδώ';

  @override
  String get alertsImpactDiversion => 'Εκτροπή';

  @override
  String get alertsImpactGeneral => 'Ανακοίνωση';

  @override
  String get alertsDiversionNote =>
      'Ο χάρτης δείχνει την κανονική διαδρομή: ο ΟΑΣΑ δεν δίνει γεωμετρία εκτροπής.';

  @override
  String alertsPeriod(String from, String until) {
    return '$from – $until';
  }

  @override
  String get cityCapLiveGps => 'Live GPS';

  @override
  String get cityCapRoutes => 'Διαδρομές';

  @override
  String get cityCapTimetableOnly => 'Μόνο Πρόγραμμα';

  @override
  String get favsRoutines => 'Ρουτίνες';

  @override
  String get favsSetPlace => 'Όρισε διεύθυνση';

  @override
  String get favsLiveBadge => 'Live';

  @override
  String get favsTimetableBadge => 'Πρόγραμμα';

  @override
  String get favsTimetableOnlyBadge => 'Μόνο πρόγραμμα';

  @override
  String get favsPlanTo => 'Διαδρομή';

  @override
  String get lineLoadError => 'Δεν φορτώθηκε η γραμμή.';

  @override
  String lineOftenMissed(String times) {
    return 'Συχνά δεν περνάει: $times';
  }

  @override
  String lineOftenMissedMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'και άλλες $count',
      one: 'και άλλη 1',
    );
    return '$_temp0';
  }

  @override
  String get lineOftenMissedDetail =>
      'Δεν είδαμε λεωφορείο σε τουλάχιστον 4 από τις 5 τελευταίες μετρημένες καθημερινές. Ίσως έλειπε μόνο το GPS.';

  @override
  String get stopLoadError => 'Δεν φορτώθηκαν οι αφίξεις.';

  @override
  String get welcomeLanguageLabel => 'Ελληνικά';

  @override
  String get welcomePermissionsHeader => 'Άδειες';

  @override
  String get welcomePermissionsSubtitle =>
      'Και οι δύο είναι προαιρετικές. Τις αλλάζεις όποτε θέλεις από τις ρυθμίσεις.';

  @override
  String get lineReliabilityLabel => 'Δεν φάνηκαν';

  @override
  String get lineReliabilityWeekdays => 'καθημερινές';

  @override
  String get lineReliabilityWeekend => 'Σαββατοκύριακα';

  @override
  String lineReliabilityNote(String from, String to, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count πλήρεις μέρες',
      one: '1 πλήρης μέρα',
    );
    return '$from–$to · $_temp0. Μπορεί να έλειπε μόνο το GPS.';
  }

  @override
  String get lineReliabilityUnavailable =>
      'Η αξιοπιστία δεν είναι διαθέσιμη τώρα.';

  @override
  String get widgetsAtStart => 'στην αφετηρία';

  @override
  String etaRangeSpoken(int low, int high) {
    return 'σε $low έως $high λεπτά';
  }

  @override
  String etaAboutSpoken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'περίπου $count λεπτά',
      one: 'περίπου 1 λεπτό',
    );
    return '$_temp0';
  }

  @override
  String get helpEtaRangeText =>
      'Το 3–7′ σημαίνει ότι το λεωφορείο έρχεται συνήθως μέσα σε αυτά τα λεπτά: περίπου 8 στις 10 φορές, από μετρήσεις Δεκεμβρίου στην Αθήνα.';

  @override
  String get muniReportLink => 'Κάτι δεν ισχύει;';

  @override
  String get muniReportThanks =>
      'Ευχαριστούμε. Θα ελέγξουμε το ωράριο με την πηγή του δήμου.';

  @override
  String get muniReportMunicipality => 'Δήμος';

  @override
  String get muniReportLine => 'Γραμμή';

  @override
  String get muniReportStop => 'Στάση';

  @override
  String get muniReportShown => 'Έδειξε';

  @override
  String get muniReportNoneShown => 'κανένα άλλο σήμερα';

  @override
  String get muniReportWhat => 'Τι δεν ισχύει;';

  @override
  String get muniReportNoShow => 'Δεν πέρασε';

  @override
  String get muniReportOtherTime => 'Πέρασε άλλη ώρα';

  @override
  String get muniReportWrongRoute => 'Άλλη διαδρομή ή στάση';

  @override
  String get muniReportDiscontinued => 'Δεν κυκλοφορεί πια';

  @override
  String get muniReportOther => 'Άλλο';

  @override
  String get muniReportDetails => 'Λεπτομέρειες';

  @override
  String get muniReportDetailsOptional => 'Λεπτομέρειες (προαιρετικά)';

  @override
  String get muniReportHint =>
      'π.χ. Περίμενα από τις 14:00, πέρασε 14:25. Ή: Στη στάση γράφει άλλο ωράριο.';

  @override
  String muniReportNote(String time) {
    return 'Στέλνονται τα παραπάνω και η ώρα τώρα ($time). Όχι η θέση σου.';
  }

  @override
  String get muniReportFailed => 'Δεν στάλθηκε. Δοκίμασε ξανά.';

  @override
  String get chartShowTable => 'Πίνακας δεδομένων';

  @override
  String get chartHideTable => 'Απόκρυψη πίνακα';

  @override
  String get chartColHour => 'Ώρα';

  @override
  String get chartColSpeed => 'Ταχύτητα';

  @override
  String get chartColRange => 'Εύρος';

  @override
  String get chartColSegment => 'Τμήμα';

  @override
  String get chartColDate => 'Ημερομηνία';

  @override
  String get chartColDayType => 'Τύπος';

  @override
  String get chartColDay => 'Ημέρα';

  @override
  String get chartColValue => 'Τιμή';

  @override
  String get chartColLevel => 'Επίπεδο';

  @override
  String chartSummarySpeedByHour(String min, String max, int hours) {
    return 'Ωριαία ταχύτητα: από $min έως $max km/h στις $hours ώρες με δεδομένα.';
  }

  @override
  String chartSummaryBusesByHour(int weekdayPeak, int weekendPeak) {
    return 'Λεωφορεία ανά ώρα: μέγιστο $weekdayPeak τις καθημερινές και $weekendPeak τα Σαββατοκύριακα.';
  }

  @override
  String chartSummaryNext2km(int now, int min, int max) {
    return 'Επόμενα 2 χλμ: τρέχουσα ταχύτητα $now km/h, τυπική ταχύτητα $min–$max km/h.';
  }

  @override
  String chartSummaryDailyHistory(int days, String min, String max) {
    return 'Ιστορικό $days ημερών: από $min έως $max km/h.';
  }

  @override
  String chartSummaryQuality7d(
    String title,
    int count,
    String latest,
    String ref,
  ) {
    return '$title: τελευταίες $count ημέρες, πιο πρόσφατη τιμή $latest, όριο αναφοράς $ref.';
  }

  @override
  String get plannerServiceUnconfirmed => 'μη επιβεβαιωμένη';

  @override
  String get plannerServiceNotice => 'Άνοιξε την επίσημη ανακοίνωση';
}
