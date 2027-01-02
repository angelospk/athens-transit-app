import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_el.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('el'),
    Locale('en'),
  ];

  /// The app's name on the store and the home screen. Keep «Στάσεις» / «Staseis».
  ///
  /// In el, this message translates to:
  /// **'Στάσεις'**
  String get appName;

  /// No description provided for @commonCancel.
  ///
  /// In el, this message translates to:
  /// **'Άκυρο'**
  String get commonCancel;

  /// No description provided for @commonDelete.
  ///
  /// In el, this message translates to:
  /// **'Διαγραφή'**
  String get commonDelete;

  /// No description provided for @commonSave.
  ///
  /// In el, this message translates to:
  /// **'Αποθήκευση'**
  String get commonSave;

  /// No description provided for @commonRetry.
  ///
  /// In el, this message translates to:
  /// **'Δοκίμασε ξανά'**
  String get commonRetry;

  /// No description provided for @commonLess.
  ///
  /// In el, this message translates to:
  /// **'Λιγότερο'**
  String get commonLess;

  /// No description provided for @commonMore.
  ///
  /// In el, this message translates to:
  /// **'Περισσότερο'**
  String get commonMore;

  /// No description provided for @commonClose.
  ///
  /// In el, this message translates to:
  /// **'Κλείσιμο'**
  String get commonClose;

  /// No description provided for @commonNext.
  ///
  /// In el, this message translates to:
  /// **'Επόμενο'**
  String get commonNext;

  /// No description provided for @commonOk.
  ///
  /// In el, this message translates to:
  /// **'Εντάξει'**
  String get commonOk;

  /// No description provided for @commonNow.
  ///
  /// In el, this message translates to:
  /// **'τώρα'**
  String get commonNow;

  /// No description provided for @commonAtStop.
  ///
  /// In el, this message translates to:
  /// **'στη στάση'**
  String get commonAtStop;

  /// No description provided for @commonOnTime.
  ///
  /// In el, this message translates to:
  /// **'στην ώρα του'**
  String get commonOnTime;

  /// No description provided for @commonSearching.
  ///
  /// In el, this message translates to:
  /// **'Αναζήτηση…'**
  String get commonSearching;

  /// No description provided for @commonLocating.
  ///
  /// In el, this message translates to:
  /// **'Αναζήτηση θέσης…'**
  String get commonLocating;

  /// No description provided for @commonHome.
  ///
  /// In el, this message translates to:
  /// **'Σπίτι'**
  String get commonHome;

  /// No description provided for @commonWork.
  ///
  /// In el, this message translates to:
  /// **'Δουλειά'**
  String get commonWork;

  /// No description provided for @commonMetro.
  ///
  /// In el, this message translates to:
  /// **'Μετρό'**
  String get commonMetro;

  /// No description provided for @commonTram.
  ///
  /// In el, this message translates to:
  /// **'Τραμ'**
  String get commonTram;

  /// No description provided for @commonSuburban.
  ///
  /// In el, this message translates to:
  /// **'Προαστιακός'**
  String get commonSuburban;

  /// No description provided for @commonBuses.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορεία'**
  String get commonBuses;

  /// No description provided for @commonNoNotificationPermission.
  ///
  /// In el, this message translates to:
  /// **'Για να σε ειδοποιήσουμε, χρειάζεται άδεια ειδοποιήσεων.'**
  String get commonNoNotificationPermission;

  /// No description provided for @stopsCount.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 στάση} other{{count} στάσεις}}'**
  String stopsCount(int count);

  /// A short minutes value as on the boards: 5′
  ///
  /// In el, this message translates to:
  /// **'{n}′'**
  String minutesShort(int n);

  /// No description provided for @mapOnBusSnack.
  ///
  /// In el, this message translates to:
  /// **'Είσαι στο {line}; Διάλεξε πού κατεβαίνεις.'**
  String mapOnBusSnack(String line);

  /// Snack bar button: opens the bus on the map
  ///
  /// In el, this message translates to:
  /// **'Άνοιξέ το'**
  String get mapOnBusSnackAction;

  /// Snack bar: the user's position is outside every city the app covers
  ///
  /// In el, this message translates to:
  /// **'Είσαι εκτός των πόλεών μας: δεν έχουμε δρομολόγια εδώ.'**
  String get mapOutsideCities;

  /// No description provided for @mapLayersMine.
  ///
  /// In el, this message translates to:
  /// **'Χάρτης: οι γραμμές μου'**
  String get mapLayersMine;

  /// Map button that opens the layers sheet
  ///
  /// In el, this message translates to:
  /// **'Τι δείχνει ο χάρτης'**
  String get mapLayers;

  /// Map button: centre on my location
  ///
  /// In el, this message translates to:
  /// **'Πού είμαι'**
  String get mapWhereAmI;

  /// No description provided for @mapMenu.
  ///
  /// In el, this message translates to:
  /// **'Μενού'**
  String get mapMenu;

  /// No description provided for @mapTitle.
  ///
  /// In el, this message translates to:
  /// **'Χάρτης'**
  String get mapTitle;

  /// No description provided for @mapLegend.
  ///
  /// In el, this message translates to:
  /// **'Τι σημαίνει κάθε σύμβολο'**
  String get mapLegend;

  /// No description provided for @mapBusesAllHint.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορεία: όλα. Βάλε αστέρι σε μια γραμμή για να βλέπεις μόνο τις δικές σου.'**
  String get mapBusesAllHint;

  /// No description provided for @mapAllBuses.
  ///
  /// In el, this message translates to:
  /// **'Όλα τα λεωφορεία'**
  String get mapAllBuses;

  /// No description provided for @mapMyLines.
  ///
  /// In el, this message translates to:
  /// **'Οι γραμμές μου'**
  String get mapMyLines;

  /// No description provided for @mapAdvanced.
  ///
  /// In el, this message translates to:
  /// **'Για προχωρημένους'**
  String get mapAdvanced;

  /// No description provided for @mapOthersWhenSelected.
  ///
  /// In el, this message translates to:
  /// **'Όταν πατάς ένα λεωφορείο ή μια γραμμή, τα άλλα:'**
  String get mapOthersWhenSelected;

  /// The other buses: are shown
  ///
  /// In el, this message translates to:
  /// **'Φαίνονται'**
  String get mapOthersNormal;

  /// The other buses: faded
  ///
  /// In el, this message translates to:
  /// **'Αχνά'**
  String get mapOthersDim;

  /// The other buses: hidden
  ///
  /// In el, this message translates to:
  /// **'Κρύβονται'**
  String get mapOthersHide;

  /// No description provided for @mapRecentOnly.
  ///
  /// In el, this message translates to:
  /// **'Μόνο με πρόσφατη θέση'**
  String get mapRecentOnly;

  /// No description provided for @mapRecentOnlyHint.
  ///
  /// In el, this message translates to:
  /// **'Έστειλαν θέση τα τελευταία 1½ λεπτά.'**
  String get mapRecentOnlyHint;

  /// No description provided for @mapOnTimeOnly.
  ///
  /// In el, this message translates to:
  /// **'Μόνο στην ώρα τους'**
  String get mapOnTimeOnly;

  /// No description provided for @mapOnTimeOnlyHint.
  ///
  /// In el, this message translates to:
  /// **'Έως 5 λεπτά καθυστέρηση.'**
  String get mapOnTimeOnlyHint;

  /// No description provided for @mapShowAge.
  ///
  /// In el, this message translates to:
  /// **'Πόσο παλιά είναι η θέση'**
  String get mapShowAge;

  /// No description provided for @mapShowAgeHint.
  ///
  /// In el, this message translates to:
  /// **'Δίπλα σε κάθε λεωφορείο. Οι παλιές φαίνονται πάντα.'**
  String get mapShowAgeHint;

  /// No description provided for @mapAttribution.
  ///
  /// In el, this message translates to:
  /// **'Χάρτης: © OpenStreetMap contributors · OpenFreeMap'**
  String get mapAttribution;

  /// No description provided for @mapSeeNearby.
  ///
  /// In el, this message translates to:
  /// **'Δες τι περνάει κοντά σου'**
  String get mapSeeNearby;

  /// No description provided for @mapLocationPitch.
  ///
  /// In el, this message translates to:
  /// **'Με την τοποθεσία σου βλέπεις τις πιο κοντινές στάσεις και πότε έρχεται το λεωφορείο. Η θέση μένει στο κινητό.'**
  String get mapLocationPitch;

  /// No description provided for @mapUseMyLocation.
  ///
  /// In el, this message translates to:
  /// **'Χρήση της θέσης μου'**
  String get mapUseMyLocation;

  /// No description provided for @mapOrSearch.
  ///
  /// In el, this message translates to:
  /// **'Ή γράψε μια στάση ή γραμμή στην αναζήτηση.'**
  String get mapOrSearch;

  /// No description provided for @mapLoadingStops.
  ///
  /// In el, this message translates to:
  /// **'Φόρτωση στάσεων…'**
  String get mapLoadingStops;

  /// No description provided for @mapLoadingVehicles.
  ///
  /// In el, this message translates to:
  /// **'Φορτώνουμε τα οχήματα…'**
  String get mapLoadingVehicles;

  /// No description provided for @mapLoadFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώθηκαν τα οχήματα ·'**
  String get mapLoadFailed;

  /// No description provided for @mapLoadRetry.
  ///
  /// In el, this message translates to:
  /// **'Ξανά'**
  String get mapLoadRetry;

  /// No description provided for @mapNoStopWithin.
  ///
  /// In el, this message translates to:
  /// **'Καμία στάση σε 2,5 χλμ.'**
  String get mapNoStopWithin;

  /// No description provided for @mapDragForMore.
  ///
  /// In el, this message translates to:
  /// **'σύρε για περισσότερες στάσεις'**
  String get mapDragForMore;

  /// No description provided for @mapNoSavedStops.
  ///
  /// In el, this message translates to:
  /// **'Καμία αποθηκευμένη στάση ακόμη. Άνοιξε μια στάση και πάτα το αστέρι.'**
  String get mapNoSavedStops;

  /// Tab and page title: saved stops, lines and places
  ///
  /// In el, this message translates to:
  /// **'Αγαπημένα'**
  String get mapFavorites;

  /// No description provided for @mapAllFavorites.
  ///
  /// In el, this message translates to:
  /// **'Όλα τα αγαπημένα · προσθήκη, σπίτι, δουλειά'**
  String get mapAllFavorites;

  /// No description provided for @mapNearPin.
  ///
  /// In el, this message translates to:
  /// **'Κοντά στην πινέζα'**
  String get mapNearPin;

  /// No description provided for @mapAreaSearch.
  ///
  /// In el, this message translates to:
  /// **'Σε ποια περιοχή ψάχνεις;'**
  String get mapAreaSearch;

  /// No description provided for @mapTapPoint.
  ///
  /// In el, this message translates to:
  /// **'Ή πάτησε ένα σημείο στον χάρτη.'**
  String get mapTapPoint;

  /// No description provided for @mapAreaEmpty.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε περιοχή.'**
  String get mapAreaEmpty;

  /// Tab of the home sheet; also the back label to it
  ///
  /// In el, this message translates to:
  /// **'Κοντά σου'**
  String get mapNearYou;

  /// No description provided for @mapQuietLines.
  ///
  /// In el, this message translates to:
  /// **'{lines}: κανένα λεωφορείο με GPS τώρα'**
  String mapQuietLines(String lines);

  /// No description provided for @mapWalkDirections.
  ///
  /// In el, this message translates to:
  /// **'Οδηγίες με τα πόδια'**
  String get mapWalkDirections;

  /// No description provided for @mapWalkDirectionsMin.
  ///
  /// In el, this message translates to:
  /// **'{m, plural, =1{Οδηγίες με τα πόδια, 1 λεπτό} other{Οδηγίες με τα πόδια, {m} λεπτά}}'**
  String mapWalkDirectionsMin(int m);

  /// A departure that was cancelled
  ///
  /// In el, this message translates to:
  /// **'ακυρώθηκε'**
  String get mapCancelled;

  /// No description provided for @mapRailLive.
  ///
  /// In el, this message translates to:
  /// **'live από railway.gov.gr'**
  String get mapRailLive;

  /// No description provided for @mapMetroSchedule.
  ///
  /// In el, this message translates to:
  /// **'πρόγραμμα ΣΤΑΣΥ, όχι live'**
  String get mapMetroSchedule;

  /// «Στάσεις κοντά»: the filter chip that shows every mode (bus, metro, tram, suburban).
  ///
  /// In el, this message translates to:
  /// **'Όλα'**
  String get mapModeAll;

  /// No description provided for @mapSheetCollapse.
  ///
  /// In el, this message translates to:
  /// **'Μάζεμα'**
  String get mapSheetCollapse;

  /// Tooltip of the chevron that opens the folded home sheet again.
  ///
  /// In el, this message translates to:
  /// **'Άνοιγμα'**
  String get mapSheetExpand;

  /// No description provided for @mapStopsNear.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις κοντά'**
  String get mapStopsNear;

  /// No description provided for @mapPlanToPlace.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή προς εδώ'**
  String get mapPlanToPlace;

  /// No description provided for @mapPlanFromPlace.
  ///
  /// In el, this message translates to:
  /// **'Από εδώ'**
  String get mapPlanFromPlace;

  /// No description provided for @addressCheck.
  ///
  /// In el, this message translates to:
  /// **'Έλεγξε το σημείο: η διεύθυνση δεν είναι βέβαιη.'**
  String get addressCheck;

  /// Warning on a numbered address result when more than one point matches
  ///
  /// In el, this message translates to:
  /// **'Έλεγξε το σημείο'**
  String get addressAmbiguous;

  /// Warning on a numbered address result when the requested house number was not confirmed
  ///
  /// In el, this message translates to:
  /// **'Δεν επιβεβαιώθηκε ο αριθμός {number}'**
  String addressNumberUnconfirmed(String number);

  /// Warning on a numbered address result when no house number can be named
  ///
  /// In el, this message translates to:
  /// **'Δεν επιβεβαιώθηκε ο αριθμός'**
  String get addressNumberUnknown;

  /// Button on an unconfirmed address place card: start choosing the exact point on the map
  ///
  /// In el, this message translates to:
  /// **'Επιλογή σημείου στον χάρτη'**
  String get addressPickPin;

  /// Hint under an unconfirmed address place card while the map pin can be moved
  ///
  /// In el, this message translates to:
  /// **'Επίλεξε το ακριβές σημείο στον χάρτη.'**
  String get addressPinHint;

  /// Button: confirm the chosen map point for an unconfirmed address
  ///
  /// In el, this message translates to:
  /// **'Επιβεβαίωση σημείου'**
  String get addressConfirmPin;

  /// Detail text on a confirmed address place card
  ///
  /// In el, this message translates to:
  /// **'Επιλεγμένο σημείο'**
  String get addressSelectedPoint;

  /// Planner field refusal for an unconfirmed or ambiguous address: reason, then what to do
  ///
  /// In el, this message translates to:
  /// **'{reason}. Άνοιξε την αναζήτηση και επίλεξε σημείο στον χάρτη.'**
  String addressPlannerChoose(String reason);

  /// Snack bar: a place shared from Google Maps or another map app could not be found (no coordinates, no network)
  ///
  /// In el, this message translates to:
  /// **'Δεν βρήκαμε το μέρος που κοινοποίησες.'**
  String get shareNoPlace;

  /// No description provided for @mapNoStopWithin600.
  ///
  /// In el, this message translates to:
  /// **'Καμία στάση σε 600 μ.'**
  String get mapNoStopWithin600;

  /// Distance to a stop in metres and its lines
  ///
  /// In el, this message translates to:
  /// **'{dist} μ. · {lines}'**
  String mapStopDistLines(int dist, String lines);

  /// No description provided for @mapBusesOnRoad.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 λεωφορείο στον δρόμο} other{{count} λεωφορεία στον δρόμο}}'**
  String mapBusesOnRoad(int count);

  /// No description provided for @mapAllOnTime.
  ///
  /// In el, this message translates to:
  /// **'όλα στην ώρα τους'**
  String get mapAllOnTime;

  /// No description provided for @mapLateCount.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 αργεί πάνω από 5′} other{{count} αργούν πάνω από 5′}}'**
  String mapLateCount(int count);

  /// No description provided for @mapMyLinesNow.
  ///
  /// In el, this message translates to:
  /// **'Οι γραμμές μου τώρα'**
  String get mapMyLinesNow;

  /// No description provided for @mapMyLinesHint.
  ///
  /// In el, this message translates to:
  /// **'τα άλλα λεωφορεία κρυμμένα · πάτα μια γραμμή για τη διαδρομή της'**
  String get mapMyLinesHint;

  /// No description provided for @mapNoLineSelected.
  ///
  /// In el, this message translates to:
  /// **'Καμία γραμμή επιλεγμένη. Διάλεξε από το κουμπί του χάρτη (σύρε το πλαίσιο προς τα κάτω).'**
  String get mapNoLineSelected;

  /// The trip planner page title, also the back label to it
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή'**
  String get plannerTitle;

  /// No description provided for @plannerMyLocation.
  ///
  /// In el, this message translates to:
  /// **'Η θέση μου'**
  String get plannerMyLocation;

  /// No description provided for @plannerClear.
  ///
  /// In el, this message translates to:
  /// **'Καθαρισμός'**
  String get plannerClear;

  /// No description provided for @stopPlanTo.
  ///
  /// In el, this message translates to:
  /// **'Πώς πάω εκεί'**
  String get stopPlanTo;

  /// No description provided for @stopPlanFrom.
  ///
  /// In el, this message translates to:
  /// **'Ταξίδι από εδώ'**
  String get stopPlanFrom;

  /// No description provided for @plannerPickOnMap.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε στον χάρτη'**
  String get plannerPickOnMap;

  /// No description provided for @plannerTapOrigin.
  ///
  /// In el, this message translates to:
  /// **'Πάτα στον χάρτη την αφετηρία'**
  String get plannerTapOrigin;

  /// No description provided for @plannerTapDestination.
  ///
  /// In el, this message translates to:
  /// **'Πάτα στον χάρτη τον προορισμό'**
  String get plannerTapDestination;

  /// No description provided for @plannerMapOrigin.
  ///
  /// In el, this message translates to:
  /// **'Αφετηρία στον χάρτη'**
  String get plannerMapOrigin;

  /// No description provided for @plannerMapDestination.
  ///
  /// In el, this message translates to:
  /// **'Προορισμός στον χάρτη'**
  String get plannerMapDestination;

  /// No description provided for @plannerFrom.
  ///
  /// In el, this message translates to:
  /// **'Από'**
  String get plannerFrom;

  /// No description provided for @plannerTo.
  ///
  /// In el, this message translates to:
  /// **'Προς'**
  String get plannerTo;

  /// No description provided for @plannerWhereAreYou.
  ///
  /// In el, this message translates to:
  /// **'Πού είσαι;'**
  String get plannerWhereAreYou;

  /// No description provided for @plannerWhereTo.
  ///
  /// In el, this message translates to:
  /// **'Πού πας; στάση, περιοχή, κατάστημα, διεύθυνση'**
  String get plannerWhereTo;

  /// Button: swap start and destination
  ///
  /// In el, this message translates to:
  /// **'Αντιστροφή'**
  String get plannerSwap;

  /// Chip: leave now
  ///
  /// In el, this message translates to:
  /// **'Τώρα'**
  String get plannerNow;

  /// Chip: leave later
  ///
  /// In el, this message translates to:
  /// **'Αργότερα'**
  String get plannerLater;

  /// No description provided for @plannerLeaveAt.
  ///
  /// In el, this message translates to:
  /// **'Φεύγω {time}'**
  String plannerLeaveAt(String time);

  /// No description provided for @plannerWithMetro.
  ///
  /// In el, this message translates to:
  /// **'Μετρό, τραμ, προαστιακός'**
  String get plannerWithMetro;

  /// No description provided for @plannerSamePoint.
  ///
  /// In el, this message translates to:
  /// **'Αφετηρία και προορισμός είναι το ίδιο σημείο.'**
  String get plannerSamePoint;

  /// No description provided for @plannerChangeTo.
  ///
  /// In el, this message translates to:
  /// **'Άλλαξε προορισμό'**
  String get plannerChangeTo;

  /// No description provided for @plannerWalkTitle.
  ///
  /// In el, this message translates to:
  /// **'Με τα πόδια'**
  String get plannerWalkTitle;

  /// Estimated walk distance and minutes.
  ///
  /// In el, this message translates to:
  /// **'{m} μ. · περίπου {min}′'**
  String plannerWalkEstimate(int m, int min);

  /// No description provided for @plannerShowTransit.
  ///
  /// In el, this message translates to:
  /// **'Δείξε και συγκοινωνία'**
  String get plannerShowTransit;

  /// No description provided for @plannerLinesFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν οι γραμμές. Χρειάζεται σύνδεση την πρώτη φορά.'**
  String get plannerLinesFailed;

  /// No description provided for @plannerPickFrom.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε από πού φεύγεις ή δώσε άδεια τοποθεσίας: έτσι υπολογίζεται πόσο περπατάς ως τη στάση.'**
  String get plannerPickFrom;

  /// No description provided for @plannerPickTo.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε πού πας. Θα δεις λεωφορεία χωρίς αλλαγή ή με μία, και μετρό, τραμ ή προαστιακό όταν σε βολεύει.'**
  String get plannerPickTo;

  /// No description provided for @plannerNoBus.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε λεωφορείο σε 500 μ. από την αφετηρία και τον προορισμό σου, ούτε με μία αλλαγή. Δοκίμασε μια κοντινή στάση, το μετρό, το τραμ ή τον προαστιακό.'**
  String get plannerNoBus;

  /// No description provided for @plannerPickToBus.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε πού πας. Θα δεις λεωφορεία χωρίς αλλαγή ή με μία.'**
  String get plannerPickToBus;

  /// No description provided for @plannerNoBusOnly.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε λεωφορείο σε 500 μ. από την αφετηρία και τον προορισμό σου, ούτε με μία αλλαγή. Δοκίμασε μια κοντινή στάση.'**
  String get plannerNoBusOnly;

  /// No description provided for @plannerModeBus.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορείο'**
  String get plannerModeBus;

  /// No description provided for @plannerNoSelectedModes.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε διαδρομή με αυτά τα μέσα.'**
  String get plannerNoSelectedModes;

  /// No description provided for @plannerDirect.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς αλλαγή'**
  String get plannerDirect;

  /// No description provided for @plannerOneChange.
  ///
  /// In el, this message translates to:
  /// **'Με μία αλλαγή'**
  String get plannerOneChange;

  /// No description provided for @plannerTimeBreakdown.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα {walk}′ · Αναμονή {wait}′ · Διαδρομή {ride}′'**
  String plannerTimeBreakdown(int walk, int wait, int ride);

  /// No description provided for @plannerTimesLive.
  ///
  /// In el, this message translates to:
  /// **'Χρόνοι: περπάτημα 4,5 χλμ/ώ, λεωφορείο 15 χλμ/ώ με τις στάσεις· η αναμονή είναι live από το GPS των λεωφορείων.'**
  String get plannerTimesLive;

  /// No description provided for @plannerTimesLater.
  ///
  /// In el, this message translates to:
  /// **'Για αργότερα δεν ξέρουμε ποιο λεωφορείο θα έρθει: οι χρόνοι είναι χωρίς αναμονή.'**
  String get plannerTimesLater;

  /// No description provided for @plannerMetroWalk.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα {walk}′ συνολικά · τρένο κάθε λίγα λεπτά (πρόγραμμα, όχι live)'**
  String plannerMetroWalk(int walk);

  /// No description provided for @plannerMetroWait.
  ///
  /// In el, this message translates to:
  /// **'Μετρό με το πρόγραμμα (όχι live), αναμονή ~5′.'**
  String get plannerMetroWait;

  /// No description provided for @plannerBoardChange.
  ///
  /// In el, this message translates to:
  /// **'Ανεβαίνεις: {board} · αλλαγή: {change}'**
  String plannerBoardChange(String board, String change);

  /// Appended after a transfer stop; keep the leading space
  ///
  /// In el, this message translates to:
  /// **' ({m} μ. με τα πόδια)'**
  String plannerTransferWalk(int m);

  /// No description provided for @plannerStopsWalk.
  ///
  /// In el, this message translates to:
  /// **'{stops} στάσεις · περπάτημα {walk}′'**
  String plannerStopsWalk(int stops, int walk);

  /// No description provided for @plannerBoard.
  ///
  /// In el, this message translates to:
  /// **'Ανεβαίνεις: {stop}'**
  String plannerBoard(String stop);

  /// No description provided for @plannerGetOff.
  ///
  /// In el, this message translates to:
  /// **'Κατεβαίνεις: {stop}'**
  String plannerGetOff(String stop);

  /// Saved as the label of an approximate place
  ///
  /// In el, this message translates to:
  /// **'κοντά στη θέση σου'**
  String get plannerNearMyLocation;

  /// Saved as the label of an approximate place
  ///
  /// In el, this message translates to:
  /// **'κοντά σε {stop}'**
  String plannerNearStop(String stop);

  /// No description provided for @plannerNearMeApprox.
  ///
  /// In el, this message translates to:
  /// **'Κοντά στη θέση μου (περίπου)'**
  String get plannerNearMeApprox;

  /// No description provided for @plannerPlaceHint.
  ///
  /// In el, this message translates to:
  /// **'{name}: διεύθυνση ή περιοχή'**
  String plannerPlaceHint(String name);

  /// No description provided for @plannerFromHint.
  ///
  /// In el, this message translates to:
  /// **'Από: στάση, περιοχή, διεύθυνση'**
  String get plannerFromHint;

  /// No description provided for @plannerToHint.
  ///
  /// In el, this message translates to:
  /// **'Προς: στάση, περιοχή, κατάστημα, διεύθυνση'**
  String get plannerToHint;

  /// No description provided for @plannerPlacePrivacy.
  ///
  /// In el, this message translates to:
  /// **'Αρκεί μια περιοχή κοντά. Δεν κρατάμε τίποτα: το μέρος μένει μόνο στο κινητό σου.'**
  String get plannerPlacePrivacy;

  /// No description provided for @plannerNoLocation.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε η θέση σου. Ενεργοποίησε την τοποθεσία ή διάλεξε ένα μέρος.'**
  String get plannerNoLocation;

  /// No description provided for @routeArrive.
  ///
  /// In el, this message translates to:
  /// **'φτάνεις ~{time}'**
  String routeArrive(String time);

  /// No description provided for @routeEstimateMetro.
  ///
  /// In el, this message translates to:
  /// **'Εκτίμηση με αναμονή ~{wait}′ για το τρένο.'**
  String routeEstimateMetro(int wait);

  /// No description provided for @routeEstimateLive.
  ///
  /// In el, this message translates to:
  /// **'Εκτίμηση χωρίς την αναμονή του πρώτου λεωφορείου· η αναμονή φαίνεται live στο βήμα του.'**
  String get routeEstimateLive;

  /// No description provided for @routeEstimateLater.
  ///
  /// In el, this message translates to:
  /// **'Για αργότερα: εκτίμηση χωρίς αναμονή.'**
  String get routeEstimateLater;

  /// No description provided for @routeWalkToDest.
  ///
  /// In el, this message translates to:
  /// **'Περπάτα ως τον προορισμό'**
  String get routeWalkToDest;

  /// No description provided for @routeStationExit.
  ///
  /// In el, this message translates to:
  /// **'Έξοδος από τον σταθμό {name}'**
  String routeStationExit(String name);

  /// Route step (UX v2 7A): the way into the station, down to the platform
  ///
  /// In el, this message translates to:
  /// **'Στην αποβάθρα · σταθμός {name}'**
  String routeStationEntry(String name);

  /// Route step (UX v2 7A): a change inside a station to another metro line
  ///
  /// In el, this message translates to:
  /// **'Αλλαγή στη {line} · {name}'**
  String routeStationChange(String line, String name);

  /// No description provided for @routeWalkToStation.
  ///
  /// In el, this message translates to:
  /// **'Περπάτα ως τον σταθμό {name}'**
  String routeWalkToStation(String name);

  /// No description provided for @routeWalkToStop.
  ///
  /// In el, this message translates to:
  /// **'Περπάτα ως τη στάση {name}'**
  String routeWalkToStop(String name);

  /// No description provided for @routeWalkTo.
  ///
  /// In el, this message translates to:
  /// **'Περπάτα ως {name}'**
  String routeWalkTo(String name);

  /// No description provided for @routeBoard.
  ///
  /// In el, this message translates to:
  /// **'Ανέβα στο {line}'**
  String routeBoard(String line);

  /// No description provided for @routeBoardToward.
  ///
  /// In el, this message translates to:
  /// **'Ανέβα στο {line} προς {toward}'**
  String routeBoardToward(String line, String toward);

  /// No description provided for @routeStop.
  ///
  /// In el, this message translates to:
  /// **'Στάση: {name}'**
  String routeStop(String name);

  /// No description provided for @routeGetOff.
  ///
  /// In el, this message translates to:
  /// **'Κατέβα: {name}'**
  String routeGetOff(String name);

  /// No description provided for @routeChangeWait.
  ///
  /// In el, this message translates to:
  /// **'Αλλαγή: αναμονή ~{wait}′'**
  String routeChangeWait(int wait);

  /// No description provided for @routeTrainEvery.
  ///
  /// In el, this message translates to:
  /// **'Τρένο κάθε λίγα λεπτά (πρόγραμμα, όχι live), αναμονή ~{wait}′'**
  String routeTrainEvery(int wait);

  /// Button: alert before the stop to get off
  ///
  /// In el, this message translates to:
  /// **'Πού κατεβαίνω;'**
  String get routeWhereGetOff;

  /// Button: notify when it is time to leave for the bus
  ///
  /// In el, this message translates to:
  /// **'Φύγε εγκαίρως'**
  String get routeLeaveInTime;

  /// No description provided for @routeNoBusNear.
  ///
  /// In el, this message translates to:
  /// **'Κανένα λεωφορείο με GPS κοντά τώρα'**
  String get routeNoBusNear;

  /// No description provided for @routeCantCatch.
  ///
  /// In el, this message translates to:
  /// **'Δεν προλαβαίνεις αυτά που έρχονται τώρα'**
  String get routeCantCatch;

  /// No description provided for @routeJustMissed.
  ///
  /// In el, this message translates to:
  /// **'σε {eta} · θέλει {walk}′ περπάτημα'**
  String routeJustMissed(Object eta, Object walk);

  /// No description provided for @routeSearchingNext.
  ///
  /// In el, this message translates to:
  /// **'Αναζήτηση επόμενου λεωφορείου…'**
  String get routeSearchingNext;

  /// eta is short, like 5′ or now
  ///
  /// In el, this message translates to:
  /// **'Το επόμενο που προλαβαίνεις σε {eta} ({clock})'**
  String routeNextCatch(String eta, String clock);

  /// No description provided for @routePlannedBus.
  ///
  /// In el, this message translates to:
  /// **'Το λεωφορείο του σχεδίου σε {eta} ({clock})'**
  String routePlannedBus(String eta, String clock);

  /// No description provided for @routePlannedNotLive.
  ///
  /// In el, this message translates to:
  /// **'Το λεωφορείο του σχεδίου ({clock}) δεν φαίνεται ακόμα live'**
  String routePlannedNotLive(String clock);

  /// No description provided for @routeLeaveNow.
  ///
  /// In el, this message translates to:
  /// **'φύγε τώρα'**
  String get routeLeaveNow;

  /// No description provided for @routeLeaveIn.
  ///
  /// In el, this message translates to:
  /// **'φύγε σε {n}′'**
  String routeLeaveIn(int n);

  /// No description provided for @mapSelBack.
  ///
  /// In el, this message translates to:
  /// **'Πίσω'**
  String get mapSelBack;

  /// No description provided for @mapSelLine.
  ///
  /// In el, this message translates to:
  /// **'Γραμμή {line}'**
  String mapSelLine(String line);

  /// A stop without a name
  ///
  /// In el, this message translates to:
  /// **'Στάση'**
  String get mapSelStop;

  /// The planner's place picker after the search answered: nothing matches the text.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε μέρος με αυτό το όνομα.'**
  String get plannerPlaceNotFound;

  /// The search has no results for the typed query.
  ///
  /// In el, this message translates to:
  /// **'Τίποτα για «{q}».'**
  String searchNoResults(String q);

  /// No description provided for @searchClear.
  ///
  /// In el, this message translates to:
  /// **'Καθαρισμός'**
  String get searchClear;

  /// No description provided for @searchComplete.
  ///
  /// In el, this message translates to:
  /// **'Συμπλήρωση'**
  String get searchComplete;

  /// No description provided for @searchHint.
  ///
  /// In el, this message translates to:
  /// **'Στάση, γραμμή ή μέρος'**
  String get searchHint;

  /// No description provided for @searchRecent.
  ///
  /// In el, this message translates to:
  /// **'Πρόσφατα'**
  String get searchRecent;

  /// Search results section heading.
  ///
  /// In el, this message translates to:
  /// **'Γραμμές'**
  String get searchSectionLines;

  /// Search results section heading.
  ///
  /// In el, this message translates to:
  /// **'Σταθμοί'**
  String get searchSectionStations;

  /// Search results section heading.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις'**
  String get searchSectionStops;

  /// Search results section heading.
  ///
  /// In el, this message translates to:
  /// **'Μέρη'**
  String get searchSectionPlaces;

  /// Tooltip of the × on a recent search.
  ///
  /// In el, this message translates to:
  /// **'Αφαίρεση από τα πρόσφατα'**
  String get searchRecentRemove;

  /// The sheet back button label when the card came from a search result: back to the results.
  ///
  /// In el, this message translates to:
  /// **'Αναζήτηση'**
  String get searchBackLabel;

  /// No description provided for @searchHiddenResults.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 αποτέλεσμα σε κρυμμένα μέσα} other{{count} αποτελέσματα σε κρυμμένα μέσα}}'**
  String searchHiddenResults(int count);

  /// No description provided for @searchShow.
  ///
  /// In el, this message translates to:
  /// **'Εμφάνιση'**
  String get searchShow;

  /// No description provided for @searchMunicipal.
  ///
  /// In el, this message translates to:
  /// **'Δημοτική · {municipality}'**
  String searchMunicipal(String municipality);

  /// No description provided for @stationRail.
  ///
  /// In el, this message translates to:
  /// **'Σταθμός Προαστιακού'**
  String get stationRail;

  /// No description provided for @stationMetroTram.
  ///
  /// In el, this message translates to:
  /// **'Σταθμός μετρό / τραμ'**
  String get stationMetroTram;

  /// No description provided for @stationDeparturesFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν οι αναχωρήσεις. Νέα προσπάθεια σε λίγο.'**
  String get stationDeparturesFailed;

  /// No description provided for @stationBusStopsNear.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις λεωφορείων κοντά'**
  String get stationBusStopsNear;

  /// No description provided for @stationNoTrain.
  ///
  /// In el, this message translates to:
  /// **'Κανένα τρένο στις επόμενες ώρες.'**
  String get stationNoTrain;

  /// No description provided for @railExactTitle.
  ///
  /// In el, this message translates to:
  /// **'Να έρθει η ειδοποίηση στην ώρα της;'**
  String get railExactTitle;

  /// No description provided for @railExactBody.
  ///
  /// In el, this message translates to:
  /// **'Ενεργοποίησε την άδεια «Ξυπνητήρια και υπενθυμίσεις» στις ρυθμίσεις του Android για να έρθει η ειδοποίηση στην ώρα της.'**
  String get railExactBody;

  /// No description provided for @railInexact.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς άδεια για ακριβείς ειδοποιήσεις, η ειδοποίηση μπορεί να καθυστερήσει.'**
  String get railInexact;

  /// No description provided for @railSnapshot.
  ///
  /// In el, this message translates to:
  /// **'Η ειδοποίηση βασίζεται στην ώρα που βλέπεις εδώ. Δεν αλλάζει αν το δρομολόγιο καθυστερήσει.'**
  String get railSnapshot;

  /// No description provided for @railBefore.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση πριν από την εκτιμώμενη άφιξη'**
  String get railBefore;

  /// No description provided for @railCancel.
  ///
  /// In el, this message translates to:
  /// **'Ακύρωση ειδοποίησης άφιξης'**
  String get railCancel;

  /// No description provided for @railFailure.
  ///
  /// In el, this message translates to:
  /// **'Δεν έγινε η αλλαγή στην ειδοποίηση άφιξης. Δοκίμασε ξανά.'**
  String get railFailure;

  /// No description provided for @stationTrain.
  ///
  /// In el, this message translates to:
  /// **'Τρένο {train}'**
  String stationTrain(String train);

  /// No description provided for @stationDelay.
  ///
  /// In el, this message translates to:
  /// **'+{n}′ καθυστέρηση'**
  String stationDelay(int n);

  /// Small label under a rail line badge
  ///
  /// In el, this message translates to:
  /// **'γραμμή'**
  String get stationLine;

  /// No description provided for @stationRailNote.
  ///
  /// In el, this message translates to:
  /// **'Live από railway.gov.gr. Ο πίνακας δίνει μόνο την επόμενη στάση· το «προς» είναι το τέρμα της γραμμής.'**
  String get stationRailNote;

  /// No description provided for @stationToward.
  ///
  /// In el, this message translates to:
  /// **'προς {name}'**
  String stationToward(String name);

  /// No description provided for @stationNextStop.
  ///
  /// In el, this message translates to:
  /// **'επόμενη στάση {name}'**
  String stationNextStop(String name);

  /// No description provided for @stationNoMetroTimes.
  ///
  /// In el, this message translates to:
  /// **'Τα δρομολόγια μετρό και τραμ δεν είναι ακόμη διαθέσιμα.'**
  String get stationNoMetroTimes;

  /// No description provided for @stationNoDeparture.
  ///
  /// In el, this message translates to:
  /// **'Καμία αναχώρηση στην επόμενη ώρα.'**
  String get stationNoDeparture;

  /// No description provided for @stationIndicative.
  ///
  /// In el, this message translates to:
  /// **'Ενδεικτικά, από το πρόγραμμα της ΣΤΑΣΥ (όχι live).'**
  String get stationIndicative;

  /// No description provided for @stationSchedule.
  ///
  /// In el, this message translates to:
  /// **'Από το πρόγραμμα της ΣΤΑΣΥ (όχι live).'**
  String get stationSchedule;

  /// One letter on the badge of a municipal line without a number (Δ for Δημοτική, M for Municipal)
  ///
  /// In el, this message translates to:
  /// **'Δ'**
  String get muniBadge;

  /// After departure times: the stop they leave from; keep the leading space
  ///
  /// In el, this message translates to:
  /// **' από {stop}'**
  String muniFromStop(String stop);

  /// No description provided for @muniScheduled.
  ///
  /// In el, this message translates to:
  /// **'Προγραμματισμένα · όχι live'**
  String get muniScheduled;

  /// No description provided for @muniLine.
  ///
  /// In el, this message translates to:
  /// **'Δημοτική γραμμή · {municipality}'**
  String muniLine(String municipality);

  /// No description provided for @muniNoTimetable.
  ///
  /// In el, this message translates to:
  /// **'Δεν έχουμε ελεγμένο ωράριο για αυτή τη γραμμή.'**
  String get muniNoTimetable;

  /// No description provided for @muniTimetableLink.
  ///
  /// In el, this message translates to:
  /// **'Ωράριο του δήμου'**
  String get muniTimetableLink;

  /// No description provided for @muniNextDepartures.
  ///
  /// In el, this message translates to:
  /// **'Επόμενες αναχωρήσεις'**
  String get muniNextDepartures;

  /// No description provided for @muniNoMoreToday.
  ///
  /// In el, this message translates to:
  /// **'Κανένα άλλο δρομολόγιο σήμερα, κατά το ωράριο.'**
  String get muniNoMoreToday;

  /// No description provided for @muniApproxNote.
  ///
  /// In el, this message translates to:
  /// **'≈: ο δήμος δίνει συχνότητα, όχι ακριβείς ώρες.'**
  String get muniApproxNote;

  /// No description provided for @muniTimetableChecked.
  ///
  /// In el, this message translates to:
  /// **'Ωράριο: {municipality}, ελέγχθηκε {date}.'**
  String muniTimetableChecked(String municipality, String date);

  /// No description provided for @muniPageLink.
  ///
  /// In el, this message translates to:
  /// **'Σελίδα του δήμου'**
  String get muniPageLink;

  /// No description provided for @muniRouteSource.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή και στάσεις: {source}'**
  String muniRouteSource(String source);

  /// No description provided for @muniStopKicker.
  ///
  /// In el, this message translates to:
  /// **'Στάση δημοτικής γραμμής'**
  String get muniStopKicker;

  /// No description provided for @muniLinesFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν οι δημοτικές γραμμές. Δοκίμασε ξανά σε λίγο.'**
  String get muniLinesFailed;

  /// No description provided for @muniNoCheckedTimetable.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς ελεγμένο ωράριο'**
  String get muniNoCheckedTimetable;

  /// No description provided for @muniNoMoreTodayShort.
  ///
  /// In el, this message translates to:
  /// **'Κανένα άλλο δρομολόγιο σήμερα'**
  String get muniNoMoreTodayShort;

  /// No description provided for @muniTimesFromStart.
  ///
  /// In el, this message translates to:
  /// **'Οι ώρες είναι από την αφετηρία που γράφει ο δήμος, όχι από αυτή τη στάση.'**
  String get muniTimesFromStart;

  /// No description provided for @helpDelayUpTo2.
  ///
  /// In el, this message translates to:
  /// **'έως 2′ ή νωρίτερα'**
  String get helpDelayUpTo2;

  /// No description provided for @helpDelayOver10.
  ///
  /// In el, this message translates to:
  /// **'πάνω από 10′'**
  String get helpDelayOver10;

  /// No description provided for @helpDelayNoTrip.
  ///
  /// In el, this message translates to:
  /// **'χωρίς δρομολόγιο'**
  String get helpDelayNoTrip;

  /// No description provided for @helpDelayTitle.
  ///
  /// In el, this message translates to:
  /// **'Καθυστέρηση από το πρόγραμμα'**
  String get helpDelayTitle;

  /// No description provided for @helpBus.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορείο. Πάτημα: ολόκληρη η γραμμή του, με το περίγραμμα σε κάθε όχημα.'**
  String get helpBus;

  /// No description provided for @helpMyBus.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορείο μιας από τις γραμμές σου: έχει το χρώμα της γραμμής, και το δαχτυλίδι γύρω του δείχνει την καθυστέρηση.'**
  String get helpMyBus;

  /// No description provided for @helpDirection.
  ///
  /// In el, this message translates to:
  /// **'Η κατεύθυνση που πηγαίνει. Λείπει όταν δεν είναι γνωστή.'**
  String get helpDirection;

  /// No description provided for @helpFaded.
  ///
  /// In el, this message translates to:
  /// **'Αχνό: η θέση του είναι παλιά, πάνω από 1½ λεπτό. Δίπλα γράφει πόσο παλιά (π.χ. 2′).'**
  String get helpFaded;

  /// No description provided for @helpBlueRing.
  ///
  /// In el, this message translates to:
  /// **'Μπλε δαχτυλίδι: το λεωφορείο ή η γραμμή που άνοιξες.'**
  String get helpBlueRing;

  /// No description provided for @helpRoute.
  ///
  /// In el, this message translates to:
  /// **'Η διαδρομή, με βέλη προς τα πού πηγαίνει. Κάθε κατεύθυνση έχει τη δική της λωρίδα.'**
  String get helpRoute;

  /// No description provided for @helpStop.
  ///
  /// In el, this message translates to:
  /// **'Στάση. Πάτα τη για να δεις τι έρχεται.'**
  String get helpStop;

  /// No description provided for @helpTapEmpty.
  ///
  /// In el, this message translates to:
  /// **'Πάτα σε κενό σημείο του χάρτη για να κλείσεις ό,τι είναι ανοιχτό.'**
  String get helpTapEmpty;

  /// No description provided for @helpDataTitle.
  ///
  /// In el, this message translates to:
  /// **'Από πού έρχονται τα δεδομένα'**
  String get helpDataTitle;

  /// No description provided for @helpPosition.
  ///
  /// In el, this message translates to:
  /// **'Θέση'**
  String get helpPosition;

  /// No description provided for @helpPositionText.
  ///
  /// In el, this message translates to:
  /// **'Κάθε λεωφορείο στέλνει το GPS του ({agency}). Ο server μας το διαβάζει κάθε 30″ περίπου. Ανάμεσα σε δύο θέσεις η εφαρμογή κινεί το λεωφορείο πάνω στη διαδρομή του, με την ταχύτητά του.'**
  String helpPositionText(String agency);

  /// No description provided for @helpEta.
  ///
  /// In el, this message translates to:
  /// **'Χρόνος άφιξης'**
  String get helpEta;

  /// No description provided for @helpEtaText.
  ///
  /// In el, this message translates to:
  /// **'Τον υπολογίζει η εφαρμογή: από το πού είναι το λεωφορείο και την τυπική ταχύτητα κάθε κομματιού του δρόμου (από τις θέσεις των τελευταίων 14 ημερών). Δεν είναι η πρόβλεψη του {agency}.'**
  String helpEtaText(String agency);

  /// No description provided for @helpDelay.
  ///
  /// In el, this message translates to:
  /// **'Καθυστέρηση'**
  String get helpDelay;

  /// No description provided for @helpDelayText.
  ///
  /// In el, this message translates to:
  /// **'Σύγκριση με το πρόγραμμα του {agency} για το δρομολόγιο που κάνει το λεωφορείο.'**
  String helpDelayText(String agency);

  /// No description provided for @helpTilde.
  ///
  /// In el, this message translates to:
  /// **'«~» πριν από έναν χρόνο'**
  String get helpTilde;

  /// No description provided for @helpTildeText.
  ///
  /// In el, this message translates to:
  /// **'Περίπου: το λεωφορείο είναι ακόμη μακριά ή στην αφετηρία. Χωρίς σύνδεση: εκτίμηση από τα τελευταία δεδομένα. Διορθώνεται μόλις βρεθεί σήμα.'**
  String get helpTildeText;

  /// No description provided for @lineSpeedTitle.
  ///
  /// In el, this message translates to:
  /// **'Ταχύτητα γραμμής'**
  String get lineSpeedTitle;

  /// No description provided for @lineSpeedDaysFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν τα στατιστικά των ημερών.'**
  String get lineSpeedDaysFailed;

  /// No description provided for @lineSpeedNext2km.
  ///
  /// In el, this message translates to:
  /// **'Τα επόμενα 2 χλμ'**
  String get lineSpeedNext2km;

  /// No description provided for @lineSpeedAheadHint.
  ///
  /// In el, this message translates to:
  /// **'Η συνήθης ταχύτητα ανά 200 μ. τέτοια μέρα και ώρα· η γραμμή είναι το λεωφορείο τώρα ({kmh} χλμ/ώ).'**
  String lineSpeedAheadHint(int kmh);

  /// No description provided for @lineSpeedNoData.
  ///
  /// In el, this message translates to:
  /// **'Δεν υπάρχουν μετρήσεις για τη γραμμή τις τελευταίες μέρες.'**
  String get lineSpeedNoData;

  /// No description provided for @lineSpeedNoAhead.
  ///
  /// In el, this message translates to:
  /// **'Δεν έχουμε ακόμα τις συνήθεις ταχύτητες του δρόμου μπροστά για αυτό το λεωφορείο.'**
  String get lineSpeedNoAhead;

  /// No description provided for @lineSpeedNoStats.
  ///
  /// In el, this message translates to:
  /// **'Δεν μετράμε ταχύτητες σε αυτή την πόλη: τα λεωφορεία της δεν στέλνουν θέση.'**
  String get lineSpeedNoStats;

  /// No description provided for @lineSpeedLastDays.
  ///
  /// In el, this message translates to:
  /// **'Τις τελευταίες {n} μέρες'**
  String lineSpeedLastDays(int n);

  /// No description provided for @lineSpeedKmhWeekdays.
  ///
  /// In el, this message translates to:
  /// **'χλμ/ώ καθημερινές'**
  String get lineSpeedKmhWeekdays;

  /// No description provided for @lineSpeedKmhWeekends.
  ///
  /// In el, this message translates to:
  /// **'χλμ/ώ Σαββατοκύριακα'**
  String get lineSpeedKmhWeekends;

  /// place 1 is the slowest line
  ///
  /// In el, this message translates to:
  /// **'Χθες: {place}η πιο αργή από {total} γραμμές.'**
  String lineSpeedRank(int place, int total);

  /// No description provided for @lineSpeedDayKmh.
  ///
  /// In el, this message translates to:
  /// **'{date}: {kmh} χλμ/ώ'**
  String lineSpeedDayKmh(String date, String kmh);

  /// No description provided for @lineSpeedWeekday.
  ///
  /// In el, this message translates to:
  /// **'καθημερινή'**
  String get lineSpeedWeekday;

  /// No description provided for @lineSpeedWeekend.
  ///
  /// In el, this message translates to:
  /// **'Σαββατοκύριακο'**
  String get lineSpeedWeekend;

  /// No description provided for @lineSpeedFooter.
  ///
  /// In el, this message translates to:
  /// **'Μέση ταχύτητα όλης της μέρας, με τις στάσεις. Πηγή: καταγραφές θέσεων του {agency} από τον server μας.'**
  String lineSpeedFooter(String agency);

  /// 2-letter weekday: Monday
  ///
  /// In el, this message translates to:
  /// **'Δε'**
  String get lineSpeedMon;

  /// 2-letter weekday: Tuesday
  ///
  /// In el, this message translates to:
  /// **'Τρ'**
  String get lineSpeedTue;

  /// 2-letter weekday: Wednesday
  ///
  /// In el, this message translates to:
  /// **'Τε'**
  String get lineSpeedWed;

  /// 2-letter weekday: Thursday
  ///
  /// In el, this message translates to:
  /// **'Πε'**
  String get lineSpeedThu;

  /// 2-letter weekday: Friday
  ///
  /// In el, this message translates to:
  /// **'Πα'**
  String get lineSpeedFri;

  /// 2-letter weekday: Saturday
  ///
  /// In el, this message translates to:
  /// **'Σα'**
  String get lineSpeedSat;

  /// 2-letter weekday: Sunday
  ///
  /// In el, this message translates to:
  /// **'Κυ'**
  String get lineSpeedSun;

  /// No description provided for @alertNoSchedule.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε πρόγραμμα για το {line}.'**
  String alertNoSchedule(String line);

  /// No description provided for @alertLastGone.
  ///
  /// In el, this message translates to:
  /// **'Το τελευταίο {line} πέρασε ήδη (~{time}).'**
  String alertLastGone(String line, String time);

  /// Notification title: the last run of the day is about to pass the stop.
  ///
  /// In el, this message translates to:
  /// **'Σε λίγο περνά το τελευταίο {line}'**
  String alertLastNoteTitle(String line);

  /// Notification body for the last run of the day.
  ///
  /// In el, this message translates to:
  /// **'Από {stop} ~{time} (φεύγει {departs} από την αφετηρία).'**
  String alertLastNoteBody(String stop, String time, String departs);

  /// No description provided for @alertLastSet.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε {before}′ πριν: το τελευταίο {line} περνά ~{time}.'**
  String alertLastSet(int before, String line, String time);

  /// {day} is one of alertOnMonday…alertOnSunday.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε {before}′ πριν: το τελευταίο {line} περνά {day} ~{time}.'**
  String alertLastSetDay(int before, String line, String day, String time);

  /// No description provided for @alertOnMonday.
  ///
  /// In el, this message translates to:
  /// **'τη Δευτέρα'**
  String get alertOnMonday;

  /// No description provided for @alertOnTuesday.
  ///
  /// In el, this message translates to:
  /// **'την Τρίτη'**
  String get alertOnTuesday;

  /// No description provided for @alertOnWednesday.
  ///
  /// In el, this message translates to:
  /// **'την Τετάρτη'**
  String get alertOnWednesday;

  /// No description provided for @alertOnThursday.
  ///
  /// In el, this message translates to:
  /// **'την Πέμπτη'**
  String get alertOnThursday;

  /// No description provided for @alertOnFriday.
  ///
  /// In el, this message translates to:
  /// **'την Παρασκευή'**
  String get alertOnFriday;

  /// No description provided for @alertOnSaturday.
  ///
  /// In el, this message translates to:
  /// **'το Σάββατο'**
  String get alertOnSaturday;

  /// No description provided for @alertOnSunday.
  ///
  /// In el, this message translates to:
  /// **'την Κυριακή'**
  String get alertOnSunday;

  /// No description provided for @alertScheduleOffline.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσε το πρόγραμμα. Δοκίμασε ξανά με σύνδεση.'**
  String get alertScheduleOffline;

  /// No description provided for @alertNoLocation.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε η θέση σου (άδεια ή GPS). Βάλε τον χρόνο περπατήματος με το χέρι.'**
  String get alertNoLocation;

  /// No description provided for @alertWeeklySet.
  ///
  /// In el, this message translates to:
  /// **'Κανόνας: {days} τέτοια ώρα.'**
  String alertWeeklySet(String days);

  /// No description provided for @alertWeeklyInexact.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς άδεια για ακριβή ξυπνητήρια μπορεί να ξεκινά λίγα λεπτά αργότερα.'**
  String get alertWeeklyInexact;

  /// No description provided for @alertLeaveSet.
  ///
  /// In el, this message translates to:
  /// **'Θα σου πούμε πότε να φύγεις για το {line}.'**
  String alertLeaveSet(String line);

  /// No description provided for @alertSet.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε για το {line}.'**
  String alertSet(String line);

  /// No description provided for @alertPushPending.
  ///
  /// In el, this message translates to:
  /// **'Η ειδοποίηση αποθηκεύτηκε, αλλά ο server δεν την επιβεβαίωσε ακόμη. Θα ξαναδοκιμάσω.'**
  String get alertPushPending;

  /// No description provided for @alertPushRefused.
  ///
  /// In el, this message translates to:
  /// **'Ο server δεν δέχτηκε την ειδοποίηση. Δοκίμασε ξανά αργότερα.'**
  String get alertPushRefused;

  /// No description provided for @alertWalkQuestion.
  ///
  /// In el, this message translates to:
  /// **'Πόσο απέχεις από τη στάση;'**
  String get alertWalkQuestion;

  /// No description provided for @alertWalkExplain.
  ///
  /// In el, this message translates to:
  /// **'Με τη θέση σου υπολογίζεται πόσο περπατάς ως τη στάση και πότε να ξεκινήσεις, για να είσαι εκεί έγκαιρα. Η θέση μένει στο κινητό.'**
  String get alertWalkExplain;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Χρήση της θέσης μου'**
  String get alertUseMyLocation;

  /// No description provided for @alertLeaveNow.
  ///
  /// In el, this message translates to:
  /// **'Φύγε τώρα'**
  String get alertLeaveNow;

  /// Large heading: minutes until the user should set off.
  ///
  /// In el, this message translates to:
  /// **'Φύγε σε {n}′'**
  String alertLeaveIn(int n);

  /// No description provided for @alertAtClock.
  ///
  /// In el, this message translates to:
  /// **'στις {time}'**
  String alertAtClock(String time);

  /// No description provided for @alertWalkTo.
  ///
  /// In el, this message translates to:
  /// **'περπάτημα {n}′ ως {stop}'**
  String alertWalkTo(int n, String stop);

  /// No description provided for @alertTooLate.
  ///
  /// In el, this message translates to:
  /// **'μάλλον δεν προλαβαίνεις αυτό'**
  String get alertTooLate;

  /// A short segment of a timeline bar.
  ///
  /// In el, this message translates to:
  /// **'τώρα · {n}′'**
  String alertBarNow(int n);

  /// A short segment of a timeline bar.
  ///
  /// In el, this message translates to:
  /// **'περπάτημα {n}′'**
  String alertBarWalk(int n);

  /// A short segment of a timeline bar.
  ///
  /// In el, this message translates to:
  /// **'περιμένεις {n}′'**
  String alertBarWait(int n);

  /// Label above chips: how many minutes early to be at the stop.
  ///
  /// In el, this message translates to:
  /// **'Θέλω να είμαι στη στάση'**
  String get alertBeAtStop;

  /// A chip: be at the stop this many minutes before the bus.
  ///
  /// In el, this message translates to:
  /// **'{n}′ πριν'**
  String alertMarginBefore(int n);

  /// No description provided for @alertWalk.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα'**
  String get alertWalk;

  /// No description provided for @alertLeaveLateHint.
  ///
  /// In el, this message translates to:
  /// **'Αν το λεωφορείο αργήσει, σου λέμε να φύγεις αργότερα: ο χρόνος διορθώνεται με κάθε νέα θέση του λεωφορείου.'**
  String get alertLeaveLateHint;

  /// Under a big minutes number.
  ///
  /// In el, this message translates to:
  /// **'πριν φτάσει'**
  String get alertBeforeArrives;

  /// Under a big number of stops.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{στάση πριν} other{στάσεις πριν}}'**
  String alertStopsBefore(int n);

  /// No description provided for @alertTitle.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση για τη στάση {stop}'**
  String alertTitle(String stop);

  /// The direction of a line.
  ///
  /// In el, this message translates to:
  /// **'προς {headsign}'**
  String alertToward(String headsign);

  /// No description provided for @alertNearStart.
  ///
  /// In el, this message translates to:
  /// **'Η στάση σου είναι κοντά στην αφετηρία: θα σε ειδοποιήσουμε μόλις ξεκινήσει.'**
  String get alertNearStart;

  /// No description provided for @alertMeansNow.
  ///
  /// In el, this message translates to:
  /// **'Τώρα αυτό σημαίνει'**
  String get alertMeansNow;

  /// Followed by a stop name in bold; keep the trailing space.
  ///
  /// In el, this message translates to:
  /// **'όταν είναι στο '**
  String get alertWhenAt;

  /// After the bold stop name of alertWhenAt.
  ///
  /// In el, this message translates to:
  /// **', {n, plural, =1{{n} στάση πριν} other{{n} στάσεις πριν}}'**
  String alertWhenAtTail(int n);

  /// No description provided for @alertTimeUpdates.
  ///
  /// In el, this message translates to:
  /// **'Ο χρόνος διορθώνεται με κάθε νέα θέση του λεωφορείου.'**
  String get alertTimeUpdates;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Πες μου πότε να φύγω'**
  String get alertLeaveButton;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με {n}′ πριν'**
  String alertNotifyMinutes(int n);

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με {n, plural, =1{{n} στάση} other{{n} στάσεις}} πριν'**
  String alertNotifyStops(int n);

  /// No description provided for @alertMoreOptions.
  ///
  /// In el, this message translates to:
  /// **'Περισσότερες επιλογές'**
  String get alertMoreOptions;

  /// No description provided for @alertOneOffExpiryNote.
  ///
  /// In el, this message translates to:
  /// **'Η εφάπαξ ειδοποίηση ισχύει για 2 ώρες.'**
  String get alertOneOffExpiryNote;

  /// A segmented button.
  ///
  /// In el, this message translates to:
  /// **'Λεπτά πριν'**
  String get alertModeMinutes;

  /// A segmented button.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις πριν'**
  String get alertModeStops;

  /// A segmented button.
  ///
  /// In el, this message translates to:
  /// **'Φύγε εγκαίρως'**
  String get alertModeLeave;

  /// No description provided for @alertLiveLockScreen.
  ///
  /// In el, this message translates to:
  /// **'Live στην οθόνη κλειδώματος'**
  String get alertLiveLockScreen;

  /// No description provided for @alertNotificationOnly.
  ///
  /// In el, this message translates to:
  /// **'Μόνο ειδοποίηση'**
  String get alertNotificationOnly;

  /// No description provided for @alertViewMap.
  ///
  /// In el, this message translates to:
  /// **'Δες στον χάρτη'**
  String get alertViewMap;

  /// No description provided for @rulePickLine.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε γραμμή'**
  String get rulePickLine;

  /// No description provided for @alertLiveLockScreenSub.
  ///
  /// In el, this message translates to:
  /// **'Βλέπεις την πορεία ως τη στάση σου'**
  String get alertLiveLockScreenSub;

  /// Alert sheet switch: alert for every bus that comes while the alert is on, not only the first
  ///
  /// In el, this message translates to:
  /// **'Για κάθε λεωφορείο'**
  String get alertEveryBus;

  /// Under the every-bus switch: what happens when it is off
  ///
  /// In el, this message translates to:
  /// **'Αλλιώς μία ειδοποίηση, για το πρώτο που έρχεται'**
  String get alertEveryBusSub;

  /// A switch.
  ///
  /// In el, this message translates to:
  /// **'Πες μου και αν αργεί'**
  String get alertLateToo;

  /// No description provided for @alertLateTooSub.
  ///
  /// In el, this message translates to:
  /// **'Μία ειδοποίηση όταν ένα λεωφορείο για τη στάση σου έχει καθυστέρηση {n}′ ή παραπάνω'**
  String alertLateTooSub(int n);

  /// No description provided for @alertRepeat.
  ///
  /// In el, this message translates to:
  /// **'Επανάληψη'**
  String get alertRepeat;

  /// No description provided for @alertRepeatWeekdays.
  ///
  /// In el, this message translates to:
  /// **'Καθημερινές'**
  String get alertRepeatWeekdays;

  /// No description provided for @alertRepeatEveryDay.
  ///
  /// In el, this message translates to:
  /// **'Κάθε μέρα'**
  String get alertRepeatEveryDay;

  /// No description provided for @alertRepeatWeekend.
  ///
  /// In el, this message translates to:
  /// **'Σαββατοκύριακο'**
  String get alertRepeatWeekend;

  /// No description provided for @alertRepeatWeekdaysAction.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με τις καθημερινές'**
  String get alertRepeatWeekdaysAction;

  /// No description provided for @alertRepeatEveryDayAction.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με κάθε μέρα'**
  String get alertRepeatEveryDayAction;

  /// No description provided for @alertRepeatWeekendAction.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με κάθε Σαββατοκύριακο'**
  String get alertRepeatWeekendAction;

  /// No description provided for @alertLastOfDay.
  ///
  /// In el, this message translates to:
  /// **'Για το τελευταίο της ημέρας'**
  String get alertLastOfDay;

  /// No description provided for @alertLastOfDaySub.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση 15′ πριν περάσει από εδώ, από το πρόγραμμα'**
  String get alertLastOfDaySub;

  /// No description provided for @ruleEditMinutesBefore.
  ///
  /// In el, this message translates to:
  /// **'{n}′ πριν φτάσει'**
  String ruleEditMinutesBefore(int n);

  /// No description provided for @ruleEditStopsBefore.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{{n} στάση πριν φτάσει} other{{n} στάσεις πριν φτάσει}}'**
  String ruleEditStopsBefore(int n);

  /// A word in the rule sentence: «…tell me when to leave…».
  ///
  /// In el, this message translates to:
  /// **'πότε να φύγω'**
  String get ruleEditWhenLeave;

  /// Screen title.
  ///
  /// In el, this message translates to:
  /// **'Κανόνας'**
  String get ruleEditTitle;

  /// No description provided for @ruleEditNoStop.
  ///
  /// In el, this message translates to:
  /// **'Πρώτα αποθήκευσε μια στάση (καρτέλα Στάσεις).'**
  String get ruleEditNoStop;

  /// Rule sentence: «Every Mon–Fri from 08:00 to 08:40 tell me 5′ before it arrives for the 602 at <stop>».
  ///
  /// In el, this message translates to:
  /// **'Κάθε'**
  String get ruleEditEvery;

  /// Rule sentence word, see ruleEditEvery.
  ///
  /// In el, this message translates to:
  /// **'από'**
  String get ruleEditFrom;

  /// Rule sentence word, see ruleEditEvery.
  ///
  /// In el, this message translates to:
  /// **'ως'**
  String get ruleEditUntil;

  /// Rule sentence word, see ruleEditEvery.
  ///
  /// In el, this message translates to:
  /// **'πες μου'**
  String get ruleEditTellMe;

  /// Rule sentence word before a line number, see ruleEditEvery.
  ///
  /// In el, this message translates to:
  /// **'για το'**
  String get ruleEditForThe;

  /// Rule sentence word before a stop name, see ruleEditEvery.
  ///
  /// In el, this message translates to:
  /// **'στο'**
  String get ruleEditAt;

  /// No description provided for @ruleEditNotServed.
  ///
  /// In el, this message translates to:
  /// **'Το {line} δεν σταματά σε αυτή τη στάση (ή είναι το τέρμα του).'**
  String ruleEditNotServed(String line);

  /// No description provided for @ruleEditLeaveMath.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα {walk}′ + να είσαι εκεί 5′ νωρίτερα = ειδοποίηση {n}′ πριν φτάσει.'**
  String ruleEditLeaveMath(int walk, int n);

  /// No description provided for @ruleEditEndAfterStart.
  ///
  /// In el, this message translates to:
  /// **'Το τέλος πρέπει να είναι μετά την αρχή.'**
  String get ruleEditEndAfterStart;

  /// No description provided for @ruleEditLateSub.
  ///
  /// In el, this message translates to:
  /// **'Όταν η καθυστέρηση φτάσει {n}′'**
  String ruleEditLateSub(int n);

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'15′ νωρίτερα'**
  String get ruleEditEarlier;

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'15′ αργότερα'**
  String get ruleEditLater;

  /// No description provided for @ruleEditPickStopFirst.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε πρώτα στάση.'**
  String get ruleEditPickStopFirst;

  /// Two-letter weekday: Monday.
  ///
  /// In el, this message translates to:
  /// **'Δε'**
  String get rulesDayMon;

  /// Two-letter weekday: Tuesday.
  ///
  /// In el, this message translates to:
  /// **'Τρ'**
  String get rulesDayTue;

  /// Two-letter weekday: Wednesday.
  ///
  /// In el, this message translates to:
  /// **'Τε'**
  String get rulesDayWed;

  /// Two-letter weekday: Thursday.
  ///
  /// In el, this message translates to:
  /// **'Πε'**
  String get rulesDayThu;

  /// Two-letter weekday: Friday.
  ///
  /// In el, this message translates to:
  /// **'Πα'**
  String get rulesDayFri;

  /// Two-letter weekday: Saturday.
  ///
  /// In el, this message translates to:
  /// **'Σα'**
  String get rulesDaySat;

  /// Two-letter weekday: Sunday.
  ///
  /// In el, this message translates to:
  /// **'Κυ'**
  String get rulesDaySun;

  /// Weekdays, Monday to Friday.
  ///
  /// In el, this message translates to:
  /// **'Δε–Πα'**
  String get rulesMonFri;

  /// No description provided for @rulesEveryDay.
  ///
  /// In el, this message translates to:
  /// **'Κάθε μέρα'**
  String get rulesEveryDay;

  /// The weekend, Saturday and Sunday.
  ///
  /// In el, this message translates to:
  /// **'Σα–Κυ'**
  String get rulesWeekend;

  /// No description provided for @rulesMinutesBefore.
  ///
  /// In el, this message translates to:
  /// **'{n}′ πριν'**
  String rulesMinutesBefore(int n);

  /// No description provided for @rulesStopsBefore.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{{n} στάση πριν} other{{n} στάσεις πριν}}'**
  String rulesStopsBefore(int n);

  /// No description provided for @rulesAndIfLate.
  ///
  /// In el, this message translates to:
  /// **'και αν αργεί'**
  String get rulesAndIfLate;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Νέος κανόνας'**
  String get rulesNewRule;

  /// Section heading: alerts active now.
  ///
  /// In el, this message translates to:
  /// **'Τώρα'**
  String get rulesNow;

  /// No description provided for @rulesNowEmpty.
  ///
  /// In el, this message translates to:
  /// **'Πάτα το καμπανάκι δίπλα σε μια γραμμή στη στάση σου.'**
  String get rulesNowEmpty;

  /// No description provided for @rulesTrip.
  ///
  /// In el, this message translates to:
  /// **'Ταξίδι με το {line} · κατεβαίνεις {stop}'**
  String rulesTrip(String line, String stop);

  /// No description provided for @rulesStoppedFromCard.
  ///
  /// In el, this message translates to:
  /// **'Η παρακολούθηση σταμάτησε'**
  String get rulesStoppedFromCard;

  /// No description provided for @rulesUntil.
  ///
  /// In el, this message translates to:
  /// **'ως {time}'**
  String rulesUntil(String time);

  /// Section heading: weekly rules.
  ///
  /// In el, this message translates to:
  /// **'Κάθε εβδομάδα'**
  String get rulesWeekly;

  /// No description provided for @rulesWeeklyEmpty.
  ///
  /// In el, this message translates to:
  /// **'Π.χ. «Δε–Πα 08:00–08:40, 5′ πριν το 602 στη στάση σου».'**
  String get rulesWeeklyEmpty;

  /// No description provided for @rulesPaused.
  ///
  /// In el, this message translates to:
  /// **'Σε παύση'**
  String get rulesPaused;

  /// No description provided for @rulesStoppedToday.
  ///
  /// In el, this message translates to:
  /// **'Σταμάτησε για σήμερα'**
  String get rulesStoppedToday;

  /// No description provided for @rulesRunningNow.
  ///
  /// In el, this message translates to:
  /// **'Τρέχει τώρα'**
  String get rulesRunningNow;

  /// {when} is rulesToday, rulesTomorrow or rulesInDays.
  ///
  /// In el, this message translates to:
  /// **'Επόμενη: {when} {time}'**
  String rulesNext(String when, String time);

  /// No description provided for @rulesToday.
  ///
  /// In el, this message translates to:
  /// **'σήμερα'**
  String get rulesToday;

  /// No description provided for @rulesTomorrow.
  ///
  /// In el, this message translates to:
  /// **'αύριο'**
  String get rulesTomorrow;

  /// Two or more days.
  ///
  /// In el, this message translates to:
  /// **'σε {n} μέρες'**
  String rulesInDays(int n);

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Συνέχισε'**
  String get rulesResume;

  /// No description provided for @rulesExactHint.
  ///
  /// In el, this message translates to:
  /// **'Οι κανόνες μπορεί να ξεκινούν λίγα λεπτά αργότερα: το Android δεν μας έχει δώσει άδεια για ακριβή ξυπνητήρια.'**
  String get rulesExactHint;

  /// A button: grant the exact-alarm permission.
  ///
  /// In el, this message translates to:
  /// **'Δώσε άδεια'**
  String get rulesGrant;

  /// No description provided for @followNoLocation.
  ///
  /// In el, this message translates to:
  /// **'Χρειάζεται άδεια τοποθεσίας για να καταλάβει η εφαρμογή πότε ανεβαίνεις.'**
  String get followNoLocation;

  /// No description provided for @followStopNotOnLine.
  ///
  /// In el, this message translates to:
  /// **'Η στάση δεν βρέθηκε στη γραμμή.'**
  String get followStopNotOnLine;

  /// No description provided for @followNotStarted.
  ///
  /// In el, this message translates to:
  /// **'Δεν ξεκίνησε η ειδοποίηση. Πάτα ξανά με την εφαρμογή ανοιχτή.'**
  String get followNotStarted;

  /// No description provided for @followLineNotLoaded.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσε η γραμμή. Δοκίμασε ξανά με σύνδεση.'**
  String get followLineNotLoaded;

  /// No description provided for @followReady.
  ///
  /// In el, this message translates to:
  /// **'Έτοιμο. Ανέβα στο {line} και θα σε ειδοποιήσουμε μία στάση πριν από {stop}, ακόμη κι αν η εφαρμογή είναι κλειστή.'**
  String followReady(String line, String stop);

  /// A button: stop following the trip.
  ///
  /// In el, this message translates to:
  /// **'Σταμάτα'**
  String get followStop;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Πες μου πότε να κατέβω'**
  String get followButton;

  /// No description provided for @rideNoBus.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε λεωφορείο κοντά σου. Διάλεξέ το στον χάρτη και πάτα «Πού κατεβαίνω;».'**
  String get rideNoBus;

  /// No description provided for @rideAtTerminus.
  ///
  /// In el, this message translates to:
  /// **'Το λεωφορείο είναι στο τέρμα: καμία στάση μετά.'**
  String get rideAtTerminus;

  /// No description provided for @rideWhere.
  ///
  /// In el, this message translates to:
  /// **'Πού κατεβαίνεις;'**
  String get rideWhere;

  /// No description provided for @rideVibrate.
  ///
  /// In el, this message translates to:
  /// **'Θα δονηθεί το κινητό μία στάση πριν: «Κατέβα στην επόμενη».'**
  String get rideVibrate;

  /// «Ειδοποιήσεις» is the alerts screen of the app.
  ///
  /// In el, this message translates to:
  /// **'Θα δονηθεί το κινητό μία στάση πριν: «Κατέβα στην επόμενη». Το βλέπεις και στις Ειδοποιήσεις.'**
  String get rideVibrateAlerts;

  /// No description provided for @rideOnBoard.
  ///
  /// In el, this message translates to:
  /// **'Είσαι μέσα · θα σε ειδοποιήσουμε'**
  String get rideOnBoard;

  /// No description provided for @rideNoPermission.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς άδεια ειδοποιήσεων'**
  String get rideNoPermission;

  /// Above a big stop name.
  ///
  /// In el, this message translates to:
  /// **'Κατεβαίνεις στο'**
  String get rideGetOffAt;

  /// {mins} is a short time such as 5′.
  ///
  /// In el, this message translates to:
  /// **'περίπου {mins}'**
  String rideAbout(String mins);

  /// A button with a + icon: add a stop.
  ///
  /// In el, this message translates to:
  /// **'Στάση'**
  String get favsAddStop;

  /// No description provided for @favsWhereHome.
  ///
  /// In el, this message translates to:
  /// **'Πού είναι το σπίτι σου;'**
  String get favsWhereHome;

  /// No description provided for @favsPlacesSub.
  ///
  /// In el, this message translates to:
  /// **'Μέρη: σπίτι, δουλειά και άλλα · μένουν μόνο στο κινητό'**
  String get favsPlacesSub;

  /// Page title: the saved places (home, work, others).
  ///
  /// In el, this message translates to:
  /// **'Μέρη'**
  String get favsPlaces;

  /// No description provided for @favsMorning.
  ///
  /// In el, this message translates to:
  /// **'Πρωί: πρώτα η στάση του σπιτιού'**
  String get favsMorning;

  /// No description provided for @favsAfternoon.
  ///
  /// In el, this message translates to:
  /// **'Απόγευμα: πρώτα η στάση της δουλειάς'**
  String get favsAfternoon;

  /// No description provided for @favsEmpty.
  ///
  /// In el, this message translates to:
  /// **'Καμία αποθηκευμένη στάση ακόμη. Πάτα «+ Στάση».'**
  String get favsEmpty;

  /// Section heading.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις'**
  String get favsStops;

  /// Section heading.
  ///
  /// In el, this message translates to:
  /// **'Γραμμές'**
  String get favsLines;

  /// No description provided for @favsLinesEmpty.
  ///
  /// In el, this message translates to:
  /// **'Καμία γραμμή ακόμη. Πάτα το αστέρι σε μια γραμμή για να τη βλέπεις εδώ.'**
  String get favsLinesEmpty;

  /// No description provided for @favsLastHome.
  ///
  /// In el, this message translates to:
  /// **'Το τελευταίο {line} για το σπίτι'**
  String favsLastHome(String line);

  /// No description provided for @favsLastHomeBody.
  ///
  /// In el, this message translates to:
  /// **'Φεύγει {departs} από {from} και περνά ~{time} από {stop}. Πρόγραμμα, όχι live.'**
  String favsLastHomeBody(
    String departs,
    String from,
    String time,
    String stop,
  );

  /// No description provided for @favsWillNotify.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε'**
  String get favsWillNotify;

  /// No description provided for @favsNoGpsBus.
  ///
  /// In el, this message translates to:
  /// **'κανένα λεωφορείο με GPS τώρα'**
  String get favsNoGpsBus;

  /// Buses of a line on the road now.
  ///
  /// In el, this message translates to:
  /// **'{n} στον δρόμο'**
  String favsOnRoad(int n);

  /// No description provided for @favsAllOnTime.
  ///
  /// In el, this message translates to:
  /// **'όλα στην ώρα τους'**
  String get favsAllOnTime;

  /// Buses running late.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{{n} αργεί} other{{n} αργούν}}'**
  String favsLate(int n);

  /// Menu tooltip.
  ///
  /// In el, this message translates to:
  /// **'Επιλογές'**
  String get favsOptions;

  /// No description provided for @favsIsHome.
  ///
  /// In el, this message translates to:
  /// **'Είναι το σπίτι'**
  String get favsIsHome;

  /// No description provided for @favsIsWork.
  ///
  /// In el, this message translates to:
  /// **'Είναι η δουλειά'**
  String get favsIsWork;

  /// No description provided for @favsNeither.
  ///
  /// In el, this message translates to:
  /// **'Ούτε σπίτι ούτε δουλειά'**
  String get favsNeither;

  /// No description provided for @favsRemove.
  ///
  /// In el, this message translates to:
  /// **'Αφαίρεση'**
  String get favsRemove;

  /// No description provided for @favsQuiet.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς λεωφορείο με GPS τώρα: {lines}'**
  String favsQuiet(String lines);

  /// No description provided for @favsAllLines.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι γραμμές εδώ ({n}) ›'**
  String favsAllLines(int n);

  /// No description provided for @addStopTitle.
  ///
  /// In el, this message translates to:
  /// **'Ποια στάση θέλεις να κρατήσεις;'**
  String get addStopTitle;

  /// No description provided for @addStopSub.
  ///
  /// In el, this message translates to:
  /// **'Θα τη βρίσκεις στα αγαπημένα, με τις γραμμές που διαλέγεις.'**
  String get addStopSub;

  /// No description provided for @addStopSearchHint.
  ///
  /// In el, this message translates to:
  /// **'Γράψε το όνομα της στάσης'**
  String get addStopSearchHint;

  /// No description provided for @addStopSearchHintOr.
  ///
  /// In el, this message translates to:
  /// **'Ή γράψε το όνομα της στάσης'**
  String get addStopSearchHintOr;

  /// No description provided for @addStopNone.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε στάση. Γράψε το όνομά της.'**
  String get addStopNone;

  /// A distance in metres.
  ///
  /// In el, this message translates to:
  /// **'{m} μ.'**
  String addStopMeters(int m);

  /// No description provided for @addStopWhichLines.
  ///
  /// In el, this message translates to:
  /// **'Ποιες γραμμές σε νοιάζουν εδώ;'**
  String get addStopWhichLines;

  /// No description provided for @addStopMaxLines.
  ///
  /// In el, this message translates to:
  /// **'Ως {n} γραμμές συνολικά.'**
  String addStopMaxLines(int n);

  /// A disabled button says what is missing.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε στάση'**
  String get addStopPickStop;

  /// A disabled button says what is missing.
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε τουλάχιστον μία γραμμή'**
  String get addStopPickLine;

  /// No description provided for @linesPickerMax.
  ///
  /// In el, this message translates to:
  /// **'Ως {n} γραμμές σε όλη την εφαρμογή.'**
  String linesPickerMax(int n);

  /// A loop line heading back to {place}.
  ///
  /// In el, this message translates to:
  /// **'{place} (επιστροφή)'**
  String stopReturn(String place);

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση για το {line}: ενεργή'**
  String stopBellOn(String line);

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με για το {line}'**
  String stopBellOff(String line);

  /// No description provided for @stopAcross.
  ///
  /// In el, this message translates to:
  /// **'Αντίθετη κατεύθυνση · {m} μ.'**
  String stopAcross(int m);

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'Αποθήκευση στάσης'**
  String get stopSave;

  /// A button tooltip.
  ///
  /// In el, this message translates to:
  /// **'Αποθηκευμένη στάση'**
  String get stopSaved;

  /// No description provided for @stopNoBus.
  ///
  /// In el, this message translates to:
  /// **'Κανένα λεωφορείο με GPS δεν έρχεται τώρα.'**
  String get stopNoBus;

  /// Section heading.
  ///
  /// In el, this message translates to:
  /// **'Οι γραμμές σου'**
  String get stopYourLines;

  /// Section heading.
  ///
  /// In el, this message translates to:
  /// **'Περνούν επίσης'**
  String get stopAlsoHere;

  /// No description provided for @stopAllLines.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι γραμμές · +{n} ›'**
  String stopAllLines(int n);

  /// No description provided for @stopMissed.
  ///
  /// In el, this message translates to:
  /// **'Δεν ξεκίνησαν · δεν φάνηκε λεωφορείο να φεύγει από την αφετηρία'**
  String get stopMissed;

  /// No description provided for @stopMissedRun.
  ///
  /// In el, this message translates to:
  /// **'→ {headsign} · των {time}'**
  String stopMissedRun(String headsign, String time);

  /// A button: plan another way.
  ///
  /// In el, this message translates to:
  /// **'Άλλη επιλογή'**
  String get stopOtherOption;

  /// No description provided for @stopPlanned.
  ///
  /// In el, this message translates to:
  /// **'Δεν ξεκίνησαν ακόμη · από το πρόγραμμα'**
  String get stopPlanned;

  /// Stop card heading in a city whose buses send no position: the timetable's runs, started or not
  ///
  /// In el, this message translates to:
  /// **'Από το πρόγραμμα'**
  String get stopPlannedTimetable;

  /// No description provided for @stopPlannedNote.
  ///
  /// In el, this message translates to:
  /// **'Ώρα αναχώρησης από την αφετηρία + η διαδρομή ως εδώ με μέση ταχύτητα. Όχι live.'**
  String get stopPlannedNote;

  /// Subtle note on a stop board when showing cached offline arrivals counting down from a past snapshot.
  ///
  /// In el, this message translates to:
  /// **'Εκτίμηση από {time} · οι χρόνοι ενδέχεται να έχουν αλλάξει'**
  String stopEstimatedFrom(String time);

  /// No description provided for @stopBoardLive.
  ///
  /// In el, this message translates to:
  /// **'Ζωντανά'**
  String get stopBoardLive;

  /// No description provided for @stopBoardEstimate.
  ///
  /// In el, this message translates to:
  /// **'Εκτίμηση'**
  String get stopBoardEstimate;

  /// No description provided for @stopBoardTimetable.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα'**
  String get stopBoardTimetable;

  /// No description provided for @stopBoardOffline.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς σύνδεση'**
  String get stopBoardOffline;

  /// No description provided for @stopBoardFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν ανανεώθηκε'**
  String get stopBoardFailed;

  /// No description provided for @stopBoardLoading.
  ///
  /// In el, this message translates to:
  /// **'Φορτώνουν ακόμη'**
  String get stopBoardLoading;

  /// No description provided for @stopBoardEmpty.
  ///
  /// In el, this message translates to:
  /// **'Ενημερώθηκε'**
  String get stopBoardEmpty;

  /// No description provided for @stopBoardFrom.
  ///
  /// In el, this message translates to:
  /// **'στοιχεία από {time}'**
  String stopBoardFrom(String time);

  /// No description provided for @stopFixAge.
  ///
  /// In el, this message translates to:
  /// **'Θέση πριν {ago}'**
  String stopFixAge(String ago);

  /// No description provided for @stopPlannedMore.
  ///
  /// In el, this message translates to:
  /// **'Περισσότερα (+{n})'**
  String stopPlannedMore(int n);

  /// No description provided for @stopPlannedBell.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίησέ με για το {line} (από το πρόγραμμα)'**
  String stopPlannedBell(String line);

  /// No description provided for @stopPlannedNoteTitle.
  ///
  /// In el, this message translates to:
  /// **'{line} → {to} · από το πρόγραμμα'**
  String stopPlannedNoteTitle(String line, String to);

  /// No description provided for @stopPlannedNoteBody.
  ///
  /// In el, this message translates to:
  /// **'{stop}: προγραμματισμένο πέρασμα σε ~{min}′ ({time}) · χωρίς GPS'**
  String stopPlannedNoteBody(String stop, int min, String time);

  /// No description provided for @stopPlannedNoteSet.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε στις {at}: το {line} περνά ~{time} (από το πρόγραμμα).'**
  String stopPlannedNoteSet(String at, String line, String time);

  /// No description provided for @stopPlannedNoteNow.
  ///
  /// In el, this message translates to:
  /// **'Το {line} περνά τώρα, σύμφωνα με το πρόγραμμα.'**
  String stopPlannedNoteNow(String line);

  /// No description provided for @stopQuiet.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς λεωφορείο κοντά τώρα: {lines}'**
  String stopQuiet(String lines);

  /// No description provided for @stopFixSent.
  ///
  /// In el, this message translates to:
  /// **'Έστειλες διόρθωση θέσης για αυτή τη στάση. Ευχαριστούμε!'**
  String get stopFixSent;

  /// A button: report that the stop is in the wrong place on the map.
  ///
  /// In el, this message translates to:
  /// **'Λάθος θέση;'**
  String get stopWrongPlace;

  /// No description provided for @vehicleOffline.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώνει το λεωφορείο: χωρίς σύνδεση. Νέα προσπάθεια σε λίγο.'**
  String get vehicleOffline;

  /// No description provided for @vehicleGone.
  ///
  /// In el, this message translates to:
  /// **'Το λεωφορείο #{id} δεν στέλνει θέση τώρα: μάλλον τελείωσε το δρομολόγιό του.'**
  String vehicleGone(String id);

  /// No description provided for @vehicleSeeLine.
  ///
  /// In el, this message translates to:
  /// **'Δες τα λεωφορεία του {line}'**
  String vehicleSeeLine(String line);

  /// No description provided for @vehicleAtYourStop.
  ///
  /// In el, this message translates to:
  /// **'στη στάση σου · {stop}'**
  String vehicleAtYourStop(String stop);

  /// No description provided for @vehicleAtNextStop.
  ///
  /// In el, this message translates to:
  /// **'στην επόμενη στάση · {stop}'**
  String vehicleAtNextStop(String stop);

  /// The bus card's one button while you wait: an alert for when to leave for your stop.
  ///
  /// In el, this message translates to:
  /// **'Πες μου πότε να φύγω'**
  String get vehicleLeaveWhen;

  /// The bus card's one button once GPS says you are on this bus and no stop to get off at is set.
  ///
  /// In el, this message translates to:
  /// **'Πού κατεβαίνεις;'**
  String get vehiclePickAlight;

  /// The bus card's one button on board, once a stop to get off at is set.
  ///
  /// In el, this message translates to:
  /// **'Άλλαξε στάση'**
  String get vehicleChangeAlight;

  /// Bus card (UX v2 1A): button, you are on this bus: pick where you get off
  ///
  /// In el, this message translates to:
  /// **'Είμαι μέσα'**
  String get vehicleImIn;

  /// Bus card (UX v2 1A): button, alert when to leave for your stop
  ///
  /// In el, this message translates to:
  /// **'Πότε να φύγω'**
  String get vehicleLeaveShort;

  /// Bus card: the bus marker above the next stops, with the last stop it passed
  ///
  /// In el, this message translates to:
  /// **'εδώ τώρα · πέρασε {stop}'**
  String vehicleHereNow(String stop);

  /// Bus card: the bus marker above the next stops, before its first stop
  ///
  /// In el, this message translates to:
  /// **'εδώ τώρα · στην αφετηρία'**
  String get vehicleHereStart;

  /// Above the big number on the bus card, when GPS says you are on this bus.
  ///
  /// In el, this message translates to:
  /// **'Είσαι μέσα'**
  String get vehicleOnBoard;

  /// Above the stop name on the bus card: where you get off.
  ///
  /// In el, this message translates to:
  /// **'Κατεβαίνεις'**
  String get vehicleGetOff;

  /// No description provided for @vehicleStopsAt.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{1 στάση} other{{n} στάσεις}} · {clock}'**
  String vehicleStopsAt(int n, String clock);

  /// No description provided for @vehicleSpeed.
  ///
  /// In el, this message translates to:
  /// **'{speed} χλμ/ώ'**
  String vehicleSpeed(int speed);

  /// A link to the speeds of the line.
  ///
  /// In el, this message translates to:
  /// **'ταχύτητες γραμμής'**
  String get vehicleLineSpeeds;

  /// The usual speed in km/h.
  ///
  /// In el, this message translates to:
  /// **'συνήθως {usual}'**
  String vehicleUsually(int usual);

  /// {ago} is a short age such as 20″ or 2′.
  ///
  /// In el, this message translates to:
  /// **'θέση πριν {ago}'**
  String vehicleFixAge(String ago);

  /// Bus card with no network: the position on the map is an estimate; clock is the last real fix, as 14:31.
  ///
  /// In el, this message translates to:
  /// **'~ εκτίμηση · τελευταία θέση {clock}'**
  String vehicleEstimate(String clock);

  /// No description provided for @vehicleId.
  ///
  /// In el, this message translates to:
  /// **'όχημα {id}'**
  String vehicleId(String id);

  /// No description provided for @vehicleTrip.
  ///
  /// In el, this message translates to:
  /// **'Δρομολόγιο {trip}'**
  String vehicleTrip(String trip);

  /// No description provided for @vehicleTripGuess.
  ///
  /// In el, this message translates to:
  /// **'Πιθανό δρομολόγιο {trip}'**
  String vehicleTripGuess(String trip);

  /// Section heading.
  ///
  /// In el, this message translates to:
  /// **'Επόμενες στάσεις'**
  String get vehicleNextStops;

  /// No description provided for @vehicleAllNext.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι επόμενες ({n})'**
  String vehicleAllNext(int n);

  /// No description provided for @vehicleUnknownTrip.
  ///
  /// In el, this message translates to:
  /// **'Δεν ξέρουμε ακόμη ποιο δρομολόγιο κάνει το λεωφορείο.'**
  String get vehicleUnknownTrip;

  /// No description provided for @vehicleYourStop.
  ///
  /// In el, this message translates to:
  /// **'{stop} · η στάση σου'**
  String vehicleYourStop(String stop);

  /// No description provided for @vehicleWhichStop.
  ///
  /// In el, this message translates to:
  /// **'Σε ποια στάση;'**
  String get vehicleWhichStop;

  /// No description provided for @vehicleWhichStopSub.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε πριν φτάσει εκεί το λεωφορείο.'**
  String get vehicleWhichStopSub;

  /// A kicker in capitals above a card title; keep it in capitals.
  ///
  /// In el, this message translates to:
  /// **'ΓΥΡΝΑΣ ΣΠΙΤΙ'**
  String get goHomeKickerHome;

  /// A kicker in capitals above a card title; keep it in capitals.
  ///
  /// In el, this message translates to:
  /// **'ΠΑΜΕ ΔΟΥΛΕΙΑ'**
  String get goHomeKickerWork;

  /// A kicker in capitals; {stop} is already in capitals.
  ///
  /// In el, this message translates to:
  /// **'ΑΠΟ {stop}'**
  String goHomeKickerFrom(String stop);

  /// No description provided for @goHomeAskHomeSub.
  ///
  /// In el, this message translates to:
  /// **'Αρκεί μια περιοχή. Μένει μόνο στο κινητό σου.'**
  String get goHomeAskHomeSub;

  /// No description provided for @goHomeNoneComing.
  ///
  /// In el, this message translates to:
  /// **'Κανένα από {lines} δεν έρχεται τώρα'**
  String goHomeNoneComing(String lines);

  /// No description provided for @goHomeNext.
  ///
  /// In el, this message translates to:
  /// **'Το {line} → {toward}'**
  String goHomeNext(String line, String toward);

  /// No description provided for @goHomeWith.
  ///
  /// In el, this message translates to:
  /// **'Με το {line} από {stop}'**
  String goHomeWith(String line, String stop);

  /// No description provided for @goHomeNoDirect.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς απευθείας λεωφορείο'**
  String get goHomeNoDirect;

  /// The start of a trip: where the phone is.
  ///
  /// In el, this message translates to:
  /// **'Η θέση μου'**
  String get goHomeMyLocation;

  /// {mins} is a short time such as 5′.
  ///
  /// In el, this message translates to:
  /// **'περνά σε {mins}'**
  String goHomePassesIn(String mins);

  /// No description provided for @goHomeTapForRoute.
  ///
  /// In el, this message translates to:
  /// **'Πάτα για διαδρομή με αλλαγή ή μετρό.'**
  String get goHomeTapForRoute;

  /// Small label above a minutes value.
  ///
  /// In el, this message translates to:
  /// **'φύγε σε'**
  String get goHomeLeaveIn;

  /// The last runs home today; {runs} is a list of goHomeRunAt.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{τελευταίο} other{τελευταία}}: {runs}'**
  String goHomeLast(int n, String runs);

  /// No description provided for @goHomeRunAt.
  ///
  /// In el, this message translates to:
  /// **'{line} στις {time}'**
  String goHomeRunAt(String line, String time);

  /// No description provided for @stopfixThanks.
  ///
  /// In el, this message translates to:
  /// **'Ευχαριστούμε, το λάβαμε!'**
  String get stopfixThanks;

  /// No description provided for @stopfixNotImmediate.
  ///
  /// In el, this message translates to:
  /// **'Η στάση δεν αλλάζει αμέσως: κάθε πρόταση ελέγχεται με το GPS των λεωφορείων.'**
  String get stopfixNotImmediate;

  /// No description provided for @stopfixTapMap.
  ///
  /// In el, this message translates to:
  /// **'Πάτα στον χάρτη εκεί που είναι το κολωνάκι'**
  String get stopfixTapMap;

  /// No description provided for @stopfixTooFar.
  ///
  /// In el, this message translates to:
  /// **'Πάνω από {m} μ. από τη στάση. Φέρε την πιο κοντά.'**
  String stopfixTooFar(int m);

  /// No description provided for @stopfixFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν στάλθηκε. Έλεγξε τη σύνδεση και ξαναδοκίμασε.'**
  String get stopfixFailed;

  /// No description provided for @stopfixKnown.
  ///
  /// In el, this message translates to:
  /// **'Η μικρή τελεία είναι η θέση που ξέρουμε.'**
  String get stopfixKnown;

  /// No description provided for @stopfixMoved.
  ///
  /// In el, this message translates to:
  /// **'Μετακίνηση {m} μ.'**
  String stopfixMoved(int m);

  /// No description provided for @stopfixSending.
  ///
  /// In el, this message translates to:
  /// **'Αποστολή…'**
  String get stopfixSending;

  /// A button.
  ///
  /// In el, this message translates to:
  /// **'Αποστολή'**
  String get stopfixSend;

  /// No description provided for @stopfixStreetView.
  ///
  /// In el, this message translates to:
  /// **'Δες το σημείο στο Street View ›'**
  String get stopfixStreetView;

  /// No description provided for @stopfixPrivacy.
  ///
  /// In el, this message translates to:
  /// **'Στέλνεται η θέση της πινέζας, η στάση και ένας τυχαίος κωδικός συσκευής.'**
  String get stopfixPrivacy;

  /// No description provided for @menuCity.
  ///
  /// In el, this message translates to:
  /// **'Πόλη'**
  String get menuCity;

  /// Menu item and page title: the trip planner.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή'**
  String get menuPlanner;

  /// No description provided for @menuLines.
  ///
  /// In el, this message translates to:
  /// **'Γραμμές'**
  String get menuLines;

  /// Menu item: the operator's announcements (strikes, changed routes).
  ///
  /// In el, this message translates to:
  /// **'Ενημερώσεις'**
  String get menuUpdates;

  /// Menu item: the user's alert rules.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποιήσεις'**
  String get menuAlerts;

  /// No description provided for @menuPlaces.
  ///
  /// In el, this message translates to:
  /// **'Μέρη'**
  String get menuPlaces;

  /// Menu item: the Android home-screen widgets.
  ///
  /// In el, this message translates to:
  /// **'Widgets'**
  String get menuWidgets;

  /// No description provided for @menuStats.
  ///
  /// In el, this message translates to:
  /// **'Στατιστικά'**
  String get menuStats;

  /// No description provided for @menuSettings.
  ///
  /// In el, this message translates to:
  /// **'Ρυθμίσεις'**
  String get menuSettings;

  /// No description provided for @menuAbout.
  ///
  /// In el, this message translates to:
  /// **'Σχετικά'**
  String get menuAbout;

  /// No description provided for @menuHowItWorks.
  ///
  /// In el, this message translates to:
  /// **'Πώς δουλεύει'**
  String get menuHowItWorks;

  /// After the agency in the city picker: «ΟΣΕΘ · λεωφορεία».
  ///
  /// In el, this message translates to:
  /// **'λεωφορεία'**
  String get menuCityBuses;

  /// A button: the list of lines failed to load.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν. Δοκίμασε ξανά'**
  String get menuLinesError;

  /// No description provided for @menuLinesHint.
  ///
  /// In el, this message translates to:
  /// **'Αριθμός ή όνομα γραμμής'**
  String get menuLinesHint;

  /// Under a faded menu row: the city has no data for it yet. inName is «στο Ηράκλειο».
  ///
  /// In el, this message translates to:
  /// **'όχι ακόμη {inName}'**
  String menuNotYet(String inName);

  /// No description provided for @menuMissingTitle.
  ///
  /// In el, this message translates to:
  /// **'Δεν υπάρχει ακόμη {inName}'**
  String menuMissingTitle(String inName);

  /// No description provided for @menuMissingPlanner.
  ///
  /// In el, this message translates to:
  /// **'Η διαδρομή θέλει τα δρομολόγια της πόλης στον server μας. Για αυτή την πόλη δεν τα έχουμε ακόμη.'**
  String get menuMissingPlanner;

  /// No description provided for @menuMissingUpdates.
  ///
  /// In el, this message translates to:
  /// **'Εδώ θα βλέπεις τις ανακοινώσεις του φορέα: απεργίες, αλλαγές γραμμών. Δεν τις παίρνουμε ακόμη για καμία πόλη.'**
  String get menuMissingUpdates;

  /// No description provided for @menuMissingLive.
  ///
  /// In el, this message translates to:
  /// **'Τα λεωφορεία εδώ δεν στέλνουν θέση, άρα δεν ξέρουμε πότε φτάνουν. Αυτό χρειάζεται για τις ειδοποιήσεις, τα widgets και τα στατιστικά.'**
  String get menuMissingLive;

  /// No description provided for @menuMissingMeanwhile.
  ///
  /// In el, this message translates to:
  /// **'Στο μεταξύ, οι στάσεις και οι γραμμές δείχνουν το πρόγραμμα.'**
  String get menuMissingMeanwhile;

  /// No description provided for @menuChangeCity.
  ///
  /// In el, this message translates to:
  /// **'Αλλαγή πόλης'**
  String get menuChangeCity;

  /// No description provided for @menuPlaceAdd.
  ///
  /// In el, this message translates to:
  /// **'Πρόσθεσε διεύθυνση ή περιοχή'**
  String get menuPlaceAdd;

  /// After a saved place's label: the place is an area, not an exact address.
  ///
  /// In el, this message translates to:
  /// **'περίπου'**
  String get menuPlaceApprox;

  /// No description provided for @menuOtherPlace.
  ///
  /// In el, this message translates to:
  /// **'Άλλο μέρος'**
  String get menuOtherPlace;

  /// No description provided for @menuPlacesNote.
  ///
  /// In el, this message translates to:
  /// **'Αρκεί μια περιοχή. Δεν κρατάμε κανένα δεδομένο: τα μέρη μένουν μόνο στο κινητό σου. Με το «Σπίτι» βλέπεις πώς γυρνάς· με τη «Δουλειά», πώς πας το πρωί.'**
  String get menuPlacesNote;

  /// No description provided for @menuNewPlace.
  ///
  /// In el, this message translates to:
  /// **'Νέο μέρος'**
  String get menuNewPlace;

  /// No description provided for @menuNewPlaceHint.
  ///
  /// In el, this message translates to:
  /// **'Όνομα, π.χ. Σχολείο'**
  String get menuNewPlaceHint;

  /// The name of a home-screen widget.
  ///
  /// In el, this message translates to:
  /// **'«Η στάση μου»'**
  String get menuWidgetStop;

  /// No description provided for @menuWidgetStopBody.
  ///
  /// In el, this message translates to:
  /// **'Οι επόμενες αφίξεις στην αγαπημένη σου στάση.'**
  String get menuWidgetStopBody;

  /// The name of a home-screen widget.
  ///
  /// In el, this message translates to:
  /// **'«Γυρνάς σπίτι»'**
  String get menuWidgetHome;

  /// No description provided for @menuWidgetHomeBody.
  ///
  /// In el, this message translates to:
  /// **'Τα τελευταία λεωφορεία για το σπίτι σήμερα. Γεμίζει όταν ανοίξεις την εφαρμογή μακριά από το σπίτι.'**
  String get menuWidgetHomeBody;

  /// No description provided for @menuLinkWrongStop.
  ///
  /// In el, this message translates to:
  /// **'Λάθος θέση στάσης; Πες μας'**
  String get menuLinkWrongStop;

  /// No description provided for @menuLinkAbout.
  ///
  /// In el, this message translates to:
  /// **'Σχετικά · δεδομένα · ανοιχτό API'**
  String get menuLinkAbout;

  /// No description provided for @menuLinkWeb.
  ///
  /// In el, this message translates to:
  /// **'Ο χάρτης στο web'**
  String get menuLinkWeb;

  /// In About and on the welcome: the app must not pass as an operator's official app.
  ///
  /// In el, this message translates to:
  /// **'Ανεπίσημη εφαρμογή. Δεν έχει σχέση με τον ΟΑΣΑ, τον ΟΑΣΘ, τη ΣΤΑΣΥ ή την Hellenic Train, και δεν εκπροσωπεί κανέναν από αυτούς.'**
  String get menuUnofficialNote;

  /// No description provided for @menuVersion.
  ///
  /// In el, this message translates to:
  /// **'Έκδοση {version}'**
  String menuVersion(String version);

  /// No description provided for @menuTerms.
  ///
  /// In el, this message translates to:
  /// **'Όροι χρήσης'**
  String get menuTerms;

  /// No description provided for @menuPrivacy.
  ///
  /// In el, this message translates to:
  /// **'Πολιτική απορρήτου'**
  String get menuPrivacy;

  /// No description provided for @menuLicenses.
  ///
  /// In el, this message translates to:
  /// **'Άδειες ανοιχτού κώδικα'**
  String get menuLicenses;

  /// No description provided for @menuDataSources.
  ///
  /// In el, this message translates to:
  /// **'Πηγές δεδομένων: ΟΑΣΑ (GTFS, άδεια CC BY-NC, και δημόσια δεδομένα telematics) · ΟΑΣΘ (δημόσια δεδομένα, data.gov.gr) · ΣΤΑΣΥ (GTFS) · Hellenic Train (railway.gov.gr). Χάρτης: OpenFreeMap, © OpenStreetMap contributors. Αναζήτηση διευθύνσεων: Tachyon, © OpenStreetMap contributors. Δηλώσεις διευθύνσεων: Ελληνικό Κτηματολόγιο, CC BY 4.0, μέσω OpenAddresses.'**
  String get menuDataSources;

  /// No description provided for @aboutFeedbackTitle.
  ///
  /// In el, this message translates to:
  /// **'Γνώμη ή πρόβλημα;'**
  String get aboutFeedbackTitle;

  /// No description provided for @aboutFeedbackBody.
  ///
  /// In el, this message translates to:
  /// **'Τι δεν δούλεψε, τι σου άρεσε, τι θα ήθελες να έχει;'**
  String get aboutFeedbackBody;

  /// No description provided for @aboutFeedbackHint.
  ///
  /// In el, this message translates to:
  /// **'π.χ. στη στάση Πειραιάς το 040 έδειχνε 3′ αλλά ήρθε σε 10′'**
  String get aboutFeedbackHint;

  /// No description provided for @aboutFeedbackLabel.
  ///
  /// In el, this message translates to:
  /// **'Η γνώμη σου'**
  String get aboutFeedbackLabel;

  /// No description provided for @aboutFeedbackAttach.
  ///
  /// In el, this message translates to:
  /// **'Πρόσθεσε screenshot'**
  String get aboutFeedbackAttach;

  /// No description provided for @aboutFeedbackImage.
  ///
  /// In el, this message translates to:
  /// **'Εικόνα μαζί'**
  String get aboutFeedbackImage;

  /// No description provided for @aboutFeedbackImageRemove.
  ///
  /// In el, this message translates to:
  /// **'Αφαίρεση εικόνας'**
  String get aboutFeedbackImageRemove;

  /// No description provided for @aboutFeedbackImageError.
  ///
  /// In el, this message translates to:
  /// **'Η εικόνα δεν διαβάστηκε. Δοκίμασε άλλη.'**
  String get aboutFeedbackImageError;

  /// No description provided for @aboutFeedbackImageTooBig.
  ///
  /// In el, this message translates to:
  /// **'Η εικόνα είναι πολύ μεγάλη. Δοκίμασε άλλη.'**
  String get aboutFeedbackImageTooBig;

  /// No description provided for @aboutFeedbackSend.
  ///
  /// In el, this message translates to:
  /// **'Αποστολή'**
  String get aboutFeedbackSend;

  /// No description provided for @aboutFeedbackSending.
  ///
  /// In el, this message translates to:
  /// **'Αποστολή…'**
  String get aboutFeedbackSending;

  /// No description provided for @aboutFeedbackFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν στάλθηκε. Έλεγξε τη σύνδεση και ξαναδοκίμασε σε λίγο.'**
  String get aboutFeedbackFailed;

  /// No description provided for @aboutFeedbackBusy.
  ///
  /// In el, this message translates to:
  /// **'Πολλά μηνύματα αυτή τη στιγμή. Ξαναδοκίμασε σε ένα λεπτό.'**
  String get aboutFeedbackBusy;

  /// No description provided for @aboutFeedbackBadImage.
  ///
  /// In el, this message translates to:
  /// **'Η εικόνα δεν έγινε δεκτή. Αφαίρεσέ την ή δοκίμασε άλλη.'**
  String get aboutFeedbackBadImage;

  /// No description provided for @aboutFeedbackPrivacy.
  ///
  /// In el, this message translates to:
  /// **'Δεν στέλνεται όνομα ή email. Μαζί πάνε αυτόματα η πόλη και η οθόνη, η έκδοση, η συσκευή και τα τελευταία αιτήματα και σφάλματα της εφαρμογής, για να βρούμε το πρόβλημα. Και η εικόνα, αν βάλεις.'**
  String get aboutFeedbackPrivacy;

  /// No description provided for @aboutFeedbackWhatIsSent.
  ///
  /// In el, this message translates to:
  /// **'Τι στέλνεται'**
  String get aboutFeedbackWhatIsSent;

  /// No description provided for @aboutFeedbackThanks.
  ///
  /// In el, this message translates to:
  /// **'Ευχαριστούμε, το πήραμε!'**
  String get aboutFeedbackThanks;

  /// No description provided for @aboutFeedbackFollowAsk.
  ///
  /// In el, this message translates to:
  /// **'Θες να μαθαίνεις τα νέα της εφαρμογής;'**
  String get aboutFeedbackFollowAsk;

  /// No description provided for @aboutFeedbackFollow.
  ///
  /// In el, this message translates to:
  /// **'Ακολούθησε το @twiceuponatimes'**
  String get aboutFeedbackFollow;

  /// No description provided for @aboutFeedbackAgain.
  ///
  /// In el, this message translates to:
  /// **'Στείλε κι άλλο'**
  String get aboutFeedbackAgain;

  /// The published GTFS timetable is past its last day.
  ///
  /// In el, this message translates to:
  /// **'Το πρόγραμμα του {agency} έληξε στις {date}.'**
  String aboutExpiredTitle(String agency, String date);

  /// What an expired GTFS timetable means for what the rider sees.
  ///
  /// In el, this message translates to:
  /// **'{agencyThe} δεν έχει δημοσιεύσει ακόμα νέο πρόγραμμα δρομολογίων (GTFS), οπότε η εφαρμογή χρησιμοποιεί το τελευταίο. Οι θέσεις των οχημάτων είναι ζωντανές· οι καθυστερήσεις και τα δρομολόγια βγαίνουν από το παλιό πρόγραμμα, άρα είναι κατά προσέγγιση. Μόλις βγει νέο, η εφαρμογή το παίρνει αυτόματα.'**
  String aboutExpiredBody(String agencyThe);

  /// Link to the operator's GTFS page.
  ///
  /// In el, this message translates to:
  /// **'Το αρχείο στο {host}'**
  String aboutExpiredLink(String host);

  /// No description provided for @aboutWhatsNew.
  ///
  /// In el, this message translates to:
  /// **'Τι νέο'**
  String get aboutWhatsNew;

  /// No description provided for @aboutWhatsNewLoading.
  ///
  /// In el, this message translates to:
  /// **'Φόρτωση…'**
  String get aboutWhatsNewLoading;

  /// No description provided for @aboutWhatsNewFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώθηκαν.'**
  String get aboutWhatsNewFailed;

  /// No description provided for @aboutWhatsNewOnGitHub.
  ///
  /// In el, this message translates to:
  /// **'Δες τες στο GitHub ›'**
  String get aboutWhatsNewOnGitHub;

  /// No description provided for @aboutWhatsNewEmpty.
  ///
  /// In el, this message translates to:
  /// **'Καμία έκδοση ακόμα.'**
  String get aboutWhatsNewEmpty;

  /// No description provided for @aboutWhatsNewAll.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι εκδόσεις ›'**
  String get aboutWhatsNewAll;

  /// No description provided for @updateTitle.
  ///
  /// In el, this message translates to:
  /// **'Νέα έκδοση διαθέσιμη'**
  String get updateTitle;

  /// The launch update prompt: installed version and available store version.
  ///
  /// In el, this message translates to:
  /// **'Έκδοση {installed} → {available}'**
  String updateVersions(String installed, String available);

  /// No description provided for @updateFallback.
  ///
  /// In el, this message translates to:
  /// **'Διορθώσεις και βελτιώσεις. Δες όλα όσα άλλαξαν στο κατάστημα.'**
  String get updateFallback;

  /// No description provided for @updateNow.
  ///
  /// In el, this message translates to:
  /// **'Ενημέρωση'**
  String get updateNow;

  /// No description provided for @updateLater.
  ///
  /// In el, this message translates to:
  /// **'Αργότερα'**
  String get updateLater;

  /// No description provided for @updateFailed.
  ///
  /// In el, this message translates to:
  /// **'Η ενημέρωση δεν ξεκίνησε. Άνοιξε το κατάστημα για να δοκιμάσεις ξανά.'**
  String get updateFailed;

  /// No description provided for @updateFlexibleReady.
  ///
  /// In el, this message translates to:
  /// **'Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'**
  String get updateFlexibleReady;

  /// No description provided for @updateCompleteFailed.
  ///
  /// In el, this message translates to:
  /// **'Η εγκατάσταση δεν ολοκληρώθηκε. Δοκίμασε ξανά.'**
  String get updateCompleteFailed;

  /// A release's date in «Τι νέο»: «10 Δεκεμβρίου», “10 December” (month: statsMonthName).
  ///
  /// In el, this message translates to:
  /// **'{day} {month}'**
  String aboutDate(int day, String month);

  /// No description provided for @settingsTheme.
  ///
  /// In el, this message translates to:
  /// **'Θέμα'**
  String get settingsTheme;

  /// Theme choice: follow the phone.
  ///
  /// In el, this message translates to:
  /// **'Σύστημα'**
  String get settingsThemeSystem;

  /// Theme choice.
  ///
  /// In el, this message translates to:
  /// **'Ανοιχτό'**
  String get settingsThemeLight;

  /// Theme choice.
  ///
  /// In el, this message translates to:
  /// **'Σκούρο'**
  String get settingsThemeDark;

  /// No description provided for @settingsWalk.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα ως τη στάση του σπιτιού'**
  String get settingsWalk;

  /// No description provided for @settingsWalkNote.
  ///
  /// In el, this message translates to:
  /// **'Για τον κανόνα «πότε να φύγω».'**
  String get settingsWalkNote;

  /// Settings: how the planner shows its trips
  ///
  /// In el, this message translates to:
  /// **'Προβολή διαδρομών'**
  String get settingsPlanView;

  /// No description provided for @settingsPlanViewNote.
  ///
  /// In el, this message translates to:
  /// **'Η χρονογραμμή βάζει όλες τις διαδρομές σε έναν άξονα ώρας. Αλλάζει και με το κουμπί πάνω από τις διαδρομές.'**
  String get settingsPlanViewNote;

  /// No description provided for @settingsLiveCard.
  ///
  /// In el, this message translates to:
  /// **'Live στην οθόνη κλειδώματος'**
  String get settingsLiveCard;

  /// No description provided for @settingsLiveCardBody.
  ///
  /// In el, this message translates to:
  /// **'Για νέες ειδοποιήσεις και διαδρομές. Η επιλογή αλλάζει και κάθε φορά χωριστά.'**
  String get settingsLiveCardBody;

  /// No description provided for @settingsLineDisruptions.
  ///
  /// In el, this message translates to:
  /// **'Αλλαγές στις αγαπημένες γραμμές'**
  String get settingsLineDisruptions;

  /// No description provided for @noticeOpenOasa.
  ///
  /// In el, this message translates to:
  /// **'Διάβασε την ανακοίνωση του ΟΑΣΑ'**
  String get noticeOpenOasa;

  /// No description provided for @noticeOpenFailed.
  ///
  /// In el, this message translates to:
  /// **'Η ανακοίνωση δεν άνοιξε. Δοκίμασε ξανά.'**
  String get noticeOpenFailed;

  /// No description provided for @settingsLineDisruptionsBody.
  ///
  /// In el, this message translates to:
  /// **'Για ανακοινώσεις του ΟΑΣΑ, στέλνουμε στο push.staseis.gr τους κωδικούς των αγαπημένων γραμμών λεωφορείων και τρόλεϊ στην Αθήνα και το αναγνωριστικό ειδοποιήσεων του iPhone.'**
  String get settingsLineDisruptionsBody;

  /// No description provided for @settingsLineDisruptionsNoLines.
  ///
  /// In el, this message translates to:
  /// **'Πρόσθεσε μια γραμμή λεωφορείου ή τρόλεϊ στα αγαπημένα σου.'**
  String get settingsLineDisruptionsNoLines;

  /// No description provided for @settingsLineDisruptionsLimited.
  ///
  /// In el, this message translates to:
  /// **'Οι ανακοινώσεις καλύπτουν μόνο τις {limit} πρώτες αγαπημένες γραμμές λεωφορείων και τρόλεϊ, με σειρά κωδικού.'**
  String settingsLineDisruptionsLimited(int limit);

  /// No description provided for @settingsLineDisruptionsPending.
  ///
  /// In el, this message translates to:
  /// **'Η ενεργοποίηση εκκρεμεί. Θα δοκιμάσουμε ξανά όταν συνδεθείς ή ανοίξεις την εφαρμογή.'**
  String get settingsLineDisruptionsPending;

  /// No description provided for @settingsLineDisruptionsRejected.
  ///
  /// In el, this message translates to:
  /// **'Η ενημέρωση απέτυχε. Τυχόν προηγούμενες ειδοποιήσεις μπορεί να συνεχιστούν. Άλλαξε τις αγαπημένες γραμμές για νέα δοκιμή.'**
  String get settingsLineDisruptionsRejected;

  /// No description provided for @settingsLineDisruptionsPermission.
  ///
  /// In el, this message translates to:
  /// **'Επίτρεψε τις ειδοποιήσεις στις Ρυθμίσεις του iPhone για ενεργοποίηση.'**
  String get settingsLineDisruptionsPermission;

  /// No description provided for @settingsLineDisruptionsRemoving.
  ///
  /// In el, this message translates to:
  /// **'Η απενεργοποίηση εκκρεμεί. Θα δοκιμάσουμε ξανά όταν συνδεθείς ή ανοίξεις την εφαρμογή.'**
  String get settingsLineDisruptionsRemoving;

  /// No description provided for @settingsLastBus.
  ///
  /// In el, this message translates to:
  /// **'Τελευταίο λεωφορείο για το σπίτι'**
  String get settingsLastBus;

  /// No description provided for @settingsLastBusBody.
  ///
  /// In el, this message translates to:
  /// **'Κάθε βράδυ στις 21:00 θα λαμβάνεις υπενθύμιση για το τελευταίο λεωφορείο της στάσης «Σπίτι».'**
  String get settingsLastBusBody;

  /// No description provided for @settingsMapHelp.
  ///
  /// In el, this message translates to:
  /// **'Πώς διαβάζεται ο χάρτης'**
  String get settingsMapHelp;

  /// No description provided for @settingsMapHelpBody.
  ///
  /// In el, this message translates to:
  /// **'Χρώματα, σύμβολα, από πού έρχονται οι χρόνοι'**
  String get settingsMapHelpBody;

  /// No description provided for @settingsDeleteAll.
  ///
  /// In el, this message translates to:
  /// **'Διαγραφή όλων των δεδομένων'**
  String get settingsDeleteAll;

  /// No description provided for @settingsDeleteAllBody.
  ///
  /// In el, this message translates to:
  /// **'Αγαπημένα, μέρη, ειδοποιήσεις, ρυθμίσεις. Η εφαρμογή ξεκινά από την αρχή.'**
  String get settingsDeleteAllBody;

  /// No description provided for @settingsDeleteAllTitle.
  ///
  /// In el, this message translates to:
  /// **'Διαγραφή όλων των δεδομένων;'**
  String get settingsDeleteAllTitle;

  /// No description provided for @settingsDeleteAllWarning.
  ///
  /// In el, this message translates to:
  /// **'Θα διαγραφούν από αυτό το κινητό τα αγαπημένα, τα μέρη, οι ειδοποιήσεις και οι ρυθμίσεις. Δεν αναιρείται.'**
  String get settingsDeleteAllWarning;

  /// No description provided for @welcomeHomeTitle.
  ///
  /// In el, this message translates to:
  /// **'Καλώς ήρθες στις Στάσεις'**
  String get welcomeHomeTitle;

  /// No description provided for @welcomeHomeBody.
  ///
  /// In el, this message translates to:
  /// **'Κάθε λεωφορείο, μετρό και τραμ στον χάρτη, ζωντανά. Πάτα μια στάση για αφίξεις και κράτα τις αγαπημένες σου.'**
  String get welcomeHomeBody;

  /// No description provided for @welcomeStopTitle.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις και αγαπημένα'**
  String get welcomeStopTitle;

  /// No description provided for @welcomeStopBody.
  ///
  /// In el, this message translates to:
  /// **'Πάτα μια στάση για να δεις τι έρχεται και σε πόσα λεπτά. Με το αστέρι την κρατάς στα αγαπημένα.'**
  String get welcomeStopBody;

  /// No description provided for @welcomeAlertTitle.
  ///
  /// In el, this message translates to:
  /// **'Πες μου πότε να φύγω'**
  String get welcomeAlertTitle;

  /// No description provided for @welcomeAlertBody.
  ///
  /// In el, this message translates to:
  /// **'Πάτα το καμπανάκι δίπλα σε ένα λεωφορείο και θα σε ειδοποιήσουμε λίγο πριν φτάσει. Ή φτιάξε κανόνα για κάθε πρωί.'**
  String get welcomeAlertBody;

  /// No description provided for @welcomePlanTitle.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομές & ειδοποιήσεις'**
  String get welcomePlanTitle;

  /// No description provided for @welcomePlanBody.
  ///
  /// In el, this message translates to:
  /// **'Βρες διαδρομές με ζωντανούς χρόνους και πάτα το καμπανάκι σε μια στάση για να ξέρεις πότε να φύγεις.'**
  String get welcomePlanBody;

  /// No description provided for @welcomeSkip.
  ///
  /// In el, this message translates to:
  /// **'Παράλειψη'**
  String get welcomeSkip;

  /// Secondary button on onboarding permission steps to skip granting the permission for now.
  ///
  /// In el, this message translates to:
  /// **'Όχι τώρα'**
  String get welcomeNotNow;

  /// The last welcome button: opens the map.
  ///
  /// In el, this message translates to:
  /// **'Ξεκίνα'**
  String get welcomeStart;

  /// No description provided for @welcomePermissionsTitle.
  ///
  /// In el, this message translates to:
  /// **'Δύο άδειες'**
  String get welcomePermissionsTitle;

  /// No description provided for @welcomePermissionsBody.
  ///
  /// In el, this message translates to:
  /// **'Και οι δύο είναι προαιρετικές. Τις αλλάζεις όποτε θέλεις από τις ρυθμίσεις του κινητού.'**
  String get welcomePermissionsBody;

  /// No description provided for @welcomePrivacyTitle.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς λογαριασμό, διαφημίσεις ή tracking'**
  String get welcomePrivacyTitle;

  /// No description provided for @welcomePrivacyBody.
  ///
  /// In el, this message translates to:
  /// **'Η θέση σου, το σπίτι και η δουλειά μένουν στο κινητό σου.'**
  String get welcomePrivacyBody;

  /// A permission card.
  ///
  /// In el, this message translates to:
  /// **'Τοποθεσία'**
  String get welcomeLocationTitle;

  /// No description provided for @welcomeLocationBody.
  ///
  /// In el, this message translates to:
  /// **'Για τις στάσεις κοντά σου και τον χρόνο περπατήματος. Η θέση μένει στο κινητό.'**
  String get welcomeLocationBody;

  /// A permission card.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποιήσεις'**
  String get welcomeNotificationsTitle;

  /// No description provided for @welcomeNotificationsBody.
  ///
  /// In el, this message translates to:
  /// **'Για να σου λέμε πότε να φύγεις και πότε φτάνει το λεωφορείο σου. Αν ενεργοποιήσεις τις ανακοινώσεις ΟΑΣΑ στο iPhone, στέλνουμε τους κωδικούς των αγαπημένων γραμμών σου στον διακομιστή ειδοποιήσεων.'**
  String get welcomeNotificationsBody;

  /// A permission was granted.
  ///
  /// In el, this message translates to:
  /// **'Δόθηκε'**
  String get welcomeGranted;

  /// A button: a permission was refused; ask again.
  ///
  /// In el, this message translates to:
  /// **'Δεν δόθηκε · δοκίμασε ξανά'**
  String get welcomeDenied;

  /// A button: ask for the permission.
  ///
  /// In el, this message translates to:
  /// **'Επίτρεψε'**
  String get welcomeAllow;

  /// A weekday's full name, in a date such as «Δευτέρα 24 Νοεμβρίου».
  ///
  /// In el, this message translates to:
  /// **'{day, select, mon{Δευτέρα} tue{Τρίτη} wed{Τετάρτη} thu{Πέμπτη} fri{Παρασκευή} sat{Σάββατο} other{Κυριακή}}'**
  String statsDayName(String day);

  /// A month's name as it reads in a date (Greek: the genitive, «24 Νοεμβρίου»).
  ///
  /// In el, this message translates to:
  /// **'{month, select, jan{Ιανουαρίου} feb{Φεβρουαρίου} mar{Μαρτίου} apr{Απριλίου} may{Μαΐου} jun{Ιουνίου} jul{Ιουλίου} aug{Αυγούστου} sep{Σεπτεμβρίου} oct{Οκτωβρίου} nov{Νοεμβρίου} other{Δεκεμβρίου}}'**
  String statsMonthName(String month);

  /// A date: «Δευτέρα 24 Νοεμβρίου», “Monday 24 November”.
  ///
  /// In el, this message translates to:
  /// **'{weekday} {day} {month}'**
  String statsDate(String weekday, int day, String month);

  /// No description provided for @statsTitle.
  ///
  /// In el, this message translates to:
  /// **'Στατιστικά δικτύου'**
  String get statsTitle;

  /// A tab: the newest full day.
  ///
  /// In el, this message translates to:
  /// **'Χθες'**
  String get statsTabYesterday;

  /// A tab: the stored days together.
  ///
  /// In el, this message translates to:
  /// **'Τάσεις'**
  String get statsTabTrends;

  /// No description provided for @statsLongError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν οι προηγούμενες μέρες.'**
  String get statsLongError;

  /// No description provided for @statsNeedDays.
  ///
  /// In el, this message translates to:
  /// **'Χρειάζονται τουλάχιστον 2 πλήρεις μέρες.'**
  String get statsNeedDays;

  /// No description provided for @statsLastDays.
  ///
  /// In el, this message translates to:
  /// **'Οι τελευταίες {count} πλήρεις μέρες'**
  String statsLastDays(int count);

  /// No description provided for @statsSpeedByHour.
  ///
  /// In el, this message translates to:
  /// **'Μέση ταχύτητα ανά ώρα'**
  String get statsSpeedByHour;

  /// No description provided for @statsSpeedNote.
  ///
  /// In el, this message translates to:
  /// **'Η μπάρα: από την πιο αργή ως την πιο γρήγορη μέρα. Η τελεία: όλες μαζί.'**
  String get statsSpeedNote;

  /// No description provided for @statsWeekdaysWeekends.
  ///
  /// In el, this message translates to:
  /// **'Καθημερινές και Σαββατοκύριακα'**
  String get statsWeekdaysWeekends;

  /// Under a speed; count: the number of days.
  ///
  /// In el, this message translates to:
  /// **'χλμ/ώ καθημερινές ({count})'**
  String statsKmhWeekdays(int count);

  /// Under a speed; count: the number of days.
  ///
  /// In el, this message translates to:
  /// **'χλμ/ώ Σ/Κ ({count})'**
  String statsKmhWeekends(int count);

  /// No description provided for @statsBusesByHour.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορεία ανά ώρα'**
  String get statsBusesByHour;

  /// A chart legend.
  ///
  /// In el, this message translates to:
  /// **'καθημερινή'**
  String get statsLegendWeekday;

  /// A chart legend.
  ///
  /// In el, this message translates to:
  /// **'Σαββατοκύριακο'**
  String get statsLegendWeekend;

  /// No description provided for @statsChanged.
  ///
  /// In el, this message translates to:
  /// **'Γραμμές που άλλαξαν ({date})'**
  String statsChanged(String date);

  /// No description provided for @statsComparedWeekdays.
  ///
  /// In el, this message translates to:
  /// **'Σε σχέση με {count} προηγούμενες καθημερινές.'**
  String statsComparedWeekdays(int count);

  /// No description provided for @statsComparedWeekends.
  ///
  /// In el, this message translates to:
  /// **'Σε σχέση με {count} προηγούμενες μέρες Σαββατοκύριακου.'**
  String statsComparedWeekends(int count);

  /// No description provided for @statsLongSource.
  ///
  /// In el, this message translates to:
  /// **'Μόνο πλήρεις μέρες (χωρίς κενά στις καταγραφές). Πηγή: καταγραφές θέσεων των λεωφορείων από τον server μας.'**
  String get statsLongSource;

  /// No description provided for @statsAccuracyTitle.
  ///
  /// In el, this message translates to:
  /// **'Ακρίβεια των αφίξεων'**
  String get statsAccuracyTitle;

  /// No description provided for @statsAccuracyRead.
  ///
  /// In el, this message translates to:
  /// **'{from}–{to}: {measured} προβλέψεις σε {stops} στάσεις, με λεωφορείο έως 20′ μακριά.'**
  String statsAccuracyRead(String from, String to, int measured, int stops);

  /// No description provided for @statsAccuracyColIn.
  ///
  /// In el, this message translates to:
  /// **'Έρχεται σε'**
  String get statsAccuracyColIn;

  /// No description provided for @statsAccuracyColUsually.
  ///
  /// In el, this message translates to:
  /// **'Συνήθως'**
  String get statsAccuracyColUsually;

  /// No description provided for @statsAccuracyColWithin.
  ///
  /// In el, this message translates to:
  /// **'Μέσα σε 2′'**
  String get statsAccuracyColWithin;

  /// No description provided for @statsAccuracyUpTo5.
  ///
  /// In el, this message translates to:
  /// **'έως 5′'**
  String get statsAccuracyUpTo5;

  /// No description provided for @statsAccuracySaid.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορείο που έρχεται σε {range}: συνήθως πέφτουμε έξω {error}, {pct}% μέσα σε 2 λεπτά'**
  String statsAccuracySaid(String range, String error, int pct);

  /// No description provided for @statsAccuracyNote.
  ///
  /// In el, this message translates to:
  /// **'Η ώρα άφιξης που δείχνει ο χάρτης, μπροστά στην ώρα που πέρασε το λεωφορείο από τη στάση (GPS). «Συνήθως»: οι μισές προβλέψεις πέφτουν έξω λιγότερο. Πάνω από 20′ η πρόβλεψη είναι πιο χοντρική, γιατί το λεωφορείο συχνά δεν έχει ξεκινήσει ακόμα. Σε {pct}% των προβλέψεων δεν είδαμε το λεωφορείο να περνά (συνήθως κενό στο GPS) και δεν μετράνε. Ανανεώνεται κάθε εβδομάδα.'**
  String statsAccuracyNote(int pct);

  /// No description provided for @statsWorst.
  ///
  /// In el, this message translates to:
  /// **'Χειρότερες γραμμές'**
  String get statsWorst;

  /// No description provided for @statsDaysCount.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 μέρα} other{{count} μέρες}}'**
  String statsDaysCount(int count);

  /// No description provided for @statsMissedTitle.
  ///
  /// In el, this message translates to:
  /// **'Δρομολόγια που δεν έγιναν'**
  String get statsMissedTitle;

  /// No description provided for @statsNoLines.
  ///
  /// In el, this message translates to:
  /// **'Καμία γραμμή με αρκετά δρομολόγια.'**
  String get statsNoLines;

  /// No description provided for @statsMissedOf.
  ///
  /// In el, this message translates to:
  /// **'{missed} από {measured} δεν έγιναν'**
  String statsMissedOf(int missed, int measured);

  /// No description provided for @statsExpiredDays.
  ///
  /// In el, this message translates to:
  /// **'{expired} από τις {count} μέρες μετρήθηκαν με παλιό πρόγραμμα: κάποια «χαμένα» δρομολόγια μπορεί να μην υπάρχουν πια.'**
  String statsExpiredDays(int expired, int count);

  /// No description provided for @statsSlowest.
  ///
  /// In el, this message translates to:
  /// **'Πιο αργές'**
  String get statsSlowest;

  /// A speed, already formatted: «12,3 χλμ/ώ».
  ///
  /// In el, this message translates to:
  /// **'{speed} χλμ/ώ'**
  String statsKmh(String speed);

  /// Vehicle-hours measured on a line.
  ///
  /// In el, this message translates to:
  /// **'{count} ώρες'**
  String statsHours(int count);

  /// No description provided for @statsNoDelayNote.
  ///
  /// In el, this message translates to:
  /// **'Καθυστέρηση ανά δρομολόγιο δεν καταγράφεται ακόμη· εδώ μετράνε τα χαμένα δρομολόγια και η ταχύτητα.'**
  String get statsNoDelayNote;

  /// No description provided for @statsStartDelayTitle.
  ///
  /// In el, this message translates to:
  /// **'Καθυστέρηση στην αφετηρία'**
  String get statsStartDelayTitle;

  /// A line's start delay: the mean as formatted text («4,2»), and the minutes 9 in 10 runs stayed under.
  ///
  /// In el, this message translates to:
  /// **'μέση {mean}′ · 9 στις 10 κάτω από {p90}′'**
  String statsStartDelayRow(String mean, int p90);

  /// No description provided for @statsStartDelayRuns.
  ///
  /// In el, this message translates to:
  /// **'{count} αναχ.'**
  String statsStartDelayRuns(int count);

  /// No description provided for @statsStartDelayNone.
  ///
  /// In el, this message translates to:
  /// **'Καμία γραμμή με αρκετές μετρημένες αναχωρήσεις ακόμη.'**
  String get statsStartDelayNone;

  /// No description provided for @statsStartDelayNote.
  ///
  /// In el, this message translates to:
  /// **'Λεπτά που έφυγε το λεωφορείο από την αφετηρία μετά την ώρα του ημερήσιου προγράμματος (μείον: νωρίτερα). Μετράνε μόνο αναχωρήσεις που είδαμε να ξεκινούν και γραμμές με τουλάχιστον {min} αναχωρήσεις.'**
  String statsStartDelayNote(int min);

  /// No description provided for @statsTrend.
  ///
  /// In el, this message translates to:
  /// **'{speed} χλμ/ώ (συνήθως {usual})'**
  String statsTrend(String speed, String usual);

  /// No description provided for @statsDayError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν τα στατιστικά.'**
  String get statsDayError;

  /// Under a number in a tile.
  ///
  /// In el, this message translates to:
  /// **'λεωφορεία'**
  String get statsBuses;

  /// Under a number in a tile.
  ///
  /// In el, this message translates to:
  /// **'γραμμές'**
  String get statsLines;

  /// Under a speed in a tile.
  ///
  /// In el, this message translates to:
  /// **'μέση χλμ/ώ'**
  String get statsAvgKmh;

  /// No description provided for @statsSlowLines.
  ///
  /// In el, this message translates to:
  /// **'Πιο αργές γραμμές'**
  String get statsSlowLines;

  /// No description provided for @statsFastLines.
  ///
  /// In el, this message translates to:
  /// **'Πιο γρήγορες γραμμές'**
  String get statsFastLines;

  /// No description provided for @statsDaySource.
  ///
  /// In el, this message translates to:
  /// **'Πηγή: καταγραφές θέσεων των λεωφορείων από τον server μας. Ανανεώνεται μία φορά τη μέρα.'**
  String get statsDaySource;

  /// No description provided for @statsTrips.
  ///
  /// In el, this message translates to:
  /// **'Δρομολόγια'**
  String get statsTrips;

  /// No description provided for @statsTripsShare.
  ///
  /// In el, this message translates to:
  /// **'Έγινε το {percent}% των δρομολογίων'**
  String statsTripsShare(int percent);

  /// No description provided for @statsRunOf.
  ///
  /// In el, this message translates to:
  /// **'{run} από {measured}'**
  String statsRunOf(int run, int measured);

  /// date: d/m/yyyy.
  ///
  /// In el, this message translates to:
  /// **'Η σύγκριση γίνεται με το πρόγραμμα της {date}, γιατί νεότερο δεν έχει δημοσιευτεί. Μερικά δρομολόγια που λείπουν μπορεί να μην υπάρχουν πια.'**
  String statsExpired(String date);

  /// No description provided for @statsPlanDaily.
  ///
  /// In el, this message translates to:
  /// **'Η σύγκριση γίνεται με το ημερήσιο πρόγραμμα {agencyOf}.'**
  String statsPlanDaily(String agencyOf);

  /// No description provided for @statsCitybusPlan.
  ///
  /// In el, this message translates to:
  /// **'Τα δρομολόγια μετρούν με το ωράριο του citybus.gr. Λεωφορείο χωρίς κωδικό δρομολογίου ταιριάζει σε δρομολόγιο περίπου 3 φορές στις 4, άρα κάποια δρομολόγια που έγιναν μετρούν σαν να μη φάνηκαν.'**
  String get statsCitybusPlan;

  /// No description provided for @statsExpiredMixed.
  ///
  /// In el, this message translates to:
  /// **'Για {count, plural, =1{1 γραμμή} other{{count} γραμμές}} χωρίς ημερήσιο πρόγραμμα, η σύγκριση γίνεται με το ληγμένο επίσημο πρόγραμμα (GTFS), από την έκδοση {gtfs}.'**
  String statsExpiredMixed(int count, String gtfs);

  /// No description provided for @statsUnseen.
  ///
  /// In el, this message translates to:
  /// **'{count} γραμμές χωρίς κανένα δρομολόγιο'**
  String statsUnseen(int count);

  /// No description provided for @statsKmHours.
  ///
  /// In el, this message translates to:
  /// **'{km} χλμ · {hours} ώρες'**
  String statsKmHours(int km, int hours);

  /// Screen-reader label of a live arrival time.
  ///
  /// In el, this message translates to:
  /// **'ζωντανά: {time}'**
  String widgetsLive(String time);

  /// No description provided for @widgetsLate.
  ///
  /// In el, this message translates to:
  /// **'αργεί {minutes}′'**
  String widgetsLate(int minutes);

  /// No description provided for @widgetsEarly.
  ///
  /// In el, this message translates to:
  /// **'νωρίτερα {minutes}′'**
  String widgetsEarly(int minutes);

  /// Under a headsign: the time is from the timetable, no GPS.
  ///
  /// In el, this message translates to:
  /// **'από το πρόγραμμα'**
  String get widgetsFromTimetable;

  /// Under a headsign: offline, the time is estimated from the last data.
  ///
  /// In el, this message translates to:
  /// **'εκτίμηση'**
  String get widgetsEstimate;

  /// No description provided for @widgetsStopsAway.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{1 στάση μακριά} other{{count} στάσεις μακριά}}'**
  String widgetsStopsAway(int count);

  /// The next arrivals after the first: «μετά 12′, 25′».
  ///
  /// In el, this message translates to:
  /// **'μετά {times}'**
  String widgetsThen(String times);

  /// A loop line on its way back.
  ///
  /// In el, this message translates to:
  /// **'{headsign} (επιστροφή)'**
  String widgetsReturn(String headsign);

  /// No description provided for @widgetsOffline.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς σύνδεση'**
  String get widgetsOffline;

  /// After «Offline ·»; when: the Athens clock of the last data, «14:32», or «3/12 14:32» when it is not from today.
  ///
  /// In el, this message translates to:
  /// **'δεδομένα {when}'**
  String widgetsLastData(String when);

  /// Live data, before the first update time is known.
  ///
  /// In el, this message translates to:
  /// **'Live'**
  String get widgetsLiveNote;

  /// No description provided for @widgetsUpdatedAt.
  ///
  /// In el, this message translates to:
  /// **'Τελευταία ενημέρωση {time}'**
  String widgetsUpdatedAt(String time);

  /// No description provided for @widgetsLineTooltip.
  ///
  /// In el, this message translates to:
  /// **'Η γραμμή {line}'**
  String widgetsLineTooltip(String line);

  /// No description provided for @lineRemoveMine.
  ///
  /// In el, this message translates to:
  /// **'Βγάλε από τις γραμμές μου'**
  String get lineRemoveMine;

  /// No description provided for @lineAddMine.
  ///
  /// In el, this message translates to:
  /// **'Στις γραμμές μου'**
  String get lineAddMine;

  /// No description provided for @lineMaxMine.
  ///
  /// In el, this message translates to:
  /// **'Ως 5 γραμμές. Βγάλε μία από τις γραμμές σου πρώτα.'**
  String get lineMaxMine;

  /// A tab of a line: its buses now.
  ///
  /// In el, this message translates to:
  /// **'Τώρα'**
  String get lineNow;

  /// A tab of a line: today's runs.
  ///
  /// In el, this message translates to:
  /// **'Δρομολόγια'**
  String get lineTimetable;

  /// A chip: every direction of the line.
  ///
  /// In el, this message translates to:
  /// **'Όλες'**
  String get lineAll;

  /// Beside a direction: opens its stops.
  ///
  /// In el, this message translates to:
  /// **'στάσεις'**
  String get lineStopsLink;

  /// No description provided for @lineStopsTitle.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις'**
  String get lineStopsTitle;

  /// No description provided for @lineScheduleError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φόρτωσαν τα δρομολόγια.'**
  String get lineScheduleError;

  /// No description provided for @lineScheduleMissing.
  ///
  /// In el, this message translates to:
  /// **'Τα δρομολόγια δεν είναι ακόμη διαθέσιμα.'**
  String get lineScheduleMissing;

  /// No description provided for @lineNoRunsToday.
  ///
  /// In el, this message translates to:
  /// **'Κανένα δρομολόγιο σήμερα.'**
  String get lineNoRunsToday;

  /// No description provided for @lineExpired.
  ///
  /// In el, this message translates to:
  /// **'Το πρόγραμμα του {agency} έχει λήξει: δείχνουμε τις ώρες του παλιού για την ίδια μέρα της εβδομάδας.'**
  String lineExpired(String agency);

  /// No description provided for @lineRunsToday.
  ///
  /// In el, this message translates to:
  /// **'{count} δρομολόγια σήμερα'**
  String lineRunsToday(int count);

  /// No description provided for @lineRanSoFar.
  ///
  /// In el, this message translates to:
  /// **'έγιναν {seen} από {known} ως τώρα'**
  String lineRanSoFar(int seen, int known);

  /// No description provided for @lineSourceDaily.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα ημέρας {agency}, ώρα αναχώρησης από την αφετηρία.'**
  String lineSourceDaily(String agency);

  /// No description provided for @lineSource.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα {agency}, ώρα αναχώρησης από την αφετηρία. Διαγραμμένη: δεν φάνηκε λεωφορείο.'**
  String lineSource(String agency);

  /// No description provided for @lineNoGps.
  ///
  /// In el, this message translates to:
  /// **'Κανένα λεωφορείο με GPS τώρα.'**
  String get lineNoGps;

  /// No description provided for @lineEnRoute.
  ///
  /// In el, this message translates to:
  /// **'στη διαδρομή'**
  String get lineEnRoute;

  /// No description provided for @lineNextStop.
  ///
  /// In el, this message translates to:
  /// **'επόμενη: {stop}'**
  String lineNextStop(String stop);

  /// Line card (UX v2 2C): the stop list with the buses in it
  ///
  /// In el, this message translates to:
  /// **'Στάσεις και λεωφορεία τώρα'**
  String get lineStopsAndBuses;

  /// No description provided for @lineFirstStop.
  ///
  /// In el, this message translates to:
  /// **'{stop} · αφετηρία'**
  String lineFirstStop(String stop);

  /// No description provided for @lineLastStop.
  ///
  /// In el, this message translates to:
  /// **'{stop} · τέρμα'**
  String lineLastStop(String stop);

  /// No description provided for @lineYourStop.
  ///
  /// In el, this message translates to:
  /// **'{stop} · η στάση σου'**
  String lineYourStop(String stop);

  /// No description provided for @lineNearYou.
  ///
  /// In el, this message translates to:
  /// **'{stop} · κοντά σου'**
  String lineNearYou(String stop);

  /// A bus row: minutes behind the bus ahead
  ///
  /// In el, this message translates to:
  /// **'{n}′ πίσω από το επόμενο'**
  String lineBehind(int n);

  /// A bus row: a big gap (level much_worse) to the bus ahead
  ///
  /// In el, this message translates to:
  /// **'{n}′ κενό από το επόμενο'**
  String lineGapBig(int n);

  /// A bus row: bunched with the bus ahead
  ///
  /// In el, this message translates to:
  /// **'σχεδόν μαζί με το επόμενο'**
  String get lineBunchedNext;

  /// A folded run of stops: opens them
  ///
  /// In el, this message translates to:
  /// **'άνοιξε'**
  String get lineFoldOpen;

  /// Line card (UX v2 2E): above the drawing of routes that join
  ///
  /// In el, this message translates to:
  /// **'{n} αφετηρίες · πάτα μία για τη διαδρομή της'**
  String lineStarts(int n);

  /// No description provided for @lineFromRoute.
  ///
  /// In el, this message translates to:
  /// **'Από {name}'**
  String lineFromRoute(String name);

  /// No description provided for @lineRouteStops.
  ///
  /// In el, this message translates to:
  /// **'{n} στάσεις'**
  String lineRouteStops(int n);

  /// Line card (UX v2 2D): the list of routes
  ///
  /// In el, this message translates to:
  /// **'Διάλεξε διαδρομή ({n})'**
  String linePickRoute(int n);

  /// No description provided for @lineAllRoutes.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι διαδρομές'**
  String get lineAllRoutes;

  /// No description provided for @lineVia.
  ///
  /// In el, this message translates to:
  /// **'{name} · μέσω {via}'**
  String lineVia(String name, String via);

  /// Line card: the buses of the direction on a branch the stop list does not hold
  ///
  /// In el, this message translates to:
  /// **'Σε άλλο σκέλος της γραμμής'**
  String get lineOtherStart;

  /// No description provided for @lineLoading.
  ///
  /// In el, this message translates to:
  /// **'Φόρτωση…'**
  String get lineLoading;

  /// No description provided for @lineNoneOnWay.
  ///
  /// In el, this message translates to:
  /// **'Κανένα καθ’ οδόν τώρα'**
  String get lineNoneOnWay;

  /// No description provided for @lineAlertTooltip.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση για το {line} στη στάση {stop}'**
  String lineAlertTooltip(String line, String stop);

  /// No description provided for @lineWalkDirections.
  ///
  /// In el, this message translates to:
  /// **'Οδηγίες με τα πόδια ως τη στάση'**
  String get lineWalkDirections;

  /// Android notification channel name: alerts when a bus nears the stop
  ///
  /// In el, this message translates to:
  /// **'Το λεωφορείο έρχεται'**
  String get serviceHitChannelName;

  /// Android notification channel description
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση όταν το λεωφορείο πλησιάζει στη στάση σου'**
  String get serviceHitChannelDescription;

  /// Android notification channel name: the ongoing live card
  ///
  /// In el, this message translates to:
  /// **'Live πορεία λεωφορείου'**
  String get serviceLiveChannelName;

  /// Android notification channel description
  ///
  /// In el, this message translates to:
  /// **'Η πορεία του λεωφορείου σου ως τη στάση'**
  String get serviceLiveChannelDescription;

  /// Dialog title: ask for the exact-alarm permission so a weekly alert starts on time
  ///
  /// In el, this message translates to:
  /// **'Να ξεκινά ακριβώς στην ώρα του;'**
  String get serviceExactAlarmTitle;

  /// No description provided for @serviceExactAlarmBody.
  ///
  /// In el, this message translates to:
  /// **'Το Android θέλει την άδεια «Ξυπνητήρια και υπενθυμίσεις» για αυτό. Θα ανοίξουν οι ρυθμίσεις: άνοιξε τον διακόπτη και γύρνα πίσω. Χωρίς αυτήν, ο κανόνας ξεκινά, αλλά ίσως λίγα λεπτά αργότερα.'**
  String get serviceExactAlarmBody;

  /// Button
  ///
  /// In el, this message translates to:
  /// **'Όχι τώρα'**
  String get serviceExactAlarmLater;

  /// Button
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε τις ρυθμίσεις'**
  String get serviceExactAlarmOpenSettings;

  /// Title of the foreground-service notification while alerts run
  ///
  /// In el, this message translates to:
  /// **'Στάσεις · live'**
  String get serviceRunningTitle;

  /// No description provided for @serviceRunningText.
  ///
  /// In el, this message translates to:
  /// **'Οι ειδοποιήσεις σου είναι ενεργές'**
  String get serviceRunningText;

  /// Notification when a weekly alert rule starts and the app must be opened
  ///
  /// In el, this message translates to:
  /// **'Ξεκινά ο κανόνας σου'**
  String get serviceRuleStartsTitle;

  /// No description provided for @serviceRuleStartsBody.
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε την εφαρμογή για live ειδοποιήσεις.'**
  String get serviceRuleStartsBody;

  /// Friday-evening notification title about the last bus home
  ///
  /// In el, this message translates to:
  /// **'Βράδυ Παρασκευής · το τελευταίο για το σπίτι'**
  String get serviceNudgeTitleFriday;

  /// Saturday-evening notification title about the last bus home
  ///
  /// In el, this message translates to:
  /// **'Βράδυ Σαββάτου · το τελευταίο για το σπίτι'**
  String get serviceNudgeTitleSaturday;

  /// No description provided for @serviceNudgeBody.
  ///
  /// In el, this message translates to:
  /// **'Δες πότε φεύγει το τελευταίο {line} για {stop} και βάλε ειδοποίηση.'**
  String serviceNudgeBody(String line, String stop);

  /// time: 24 h H:mm; from: the first stop
  ///
  /// In el, this message translates to:
  /// **'Το τελευταίο {line} φεύγει {time} από {from}. Θες ειδοποίηση;'**
  String serviceNudgeLastRun(String line, String time, String from);

  /// No description provided for @serviceBoardedTitle.
  ///
  /// In el, this message translates to:
  /// **'Είσαι στο {line}'**
  String serviceBoardedTitle(String line);

  /// No description provided for @serviceOneStopBefore.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε μία στάση πριν από {stop}.'**
  String serviceOneStopBefore(String stop);

  /// No description provided for @serviceTripTitle.
  ///
  /// In el, this message translates to:
  /// **'Ταξίδι με το {line}'**
  String serviceTripTitle(String line);

  /// No description provided for @serviceTripText.
  ///
  /// In el, this message translates to:
  /// **'Μόλις ανέβεις, θα σε ειδοποιήσουμε μία στάση πριν από {stop}.'**
  String serviceTripText(String stop);

  /// No description provided for @serviceIdleText.
  ///
  /// In el, this message translates to:
  /// **'Θα σε ειδοποιήσουμε όταν πλησιάσει το λεωφορείο.'**
  String get serviceIdleText;

  /// No description provided for @serviceNoBusYet.
  ///
  /// In el, this message translates to:
  /// **'Δεν φαίνεται ακόμη λεωφορείο με GPS.'**
  String get serviceNoBusYet;

  /// Live card title
  ///
  /// In el, this message translates to:
  /// **'{line} τώρα · {stop}'**
  String serviceArrivingNow(String line, String stop);

  /// Live card title; eta like 3′ or ~3′
  ///
  /// In el, this message translates to:
  /// **'{line} σε {eta} · {stop}'**
  String serviceArrivingIn(String line, String stop, String eta);

  /// time: 24 h H:mm, maybe with a leading ~
  ///
  /// In el, this message translates to:
  /// **'φτάνει {time}'**
  String serviceArrivesAt(String time);

  /// Live card: the bus is one stop away
  ///
  /// In el, this message translates to:
  /// **'επόμενη στάση'**
  String get serviceNextStop;

  /// No description provided for @serviceOfflineEstimate.
  ///
  /// In el, this message translates to:
  /// **'χωρίς σήμα, εκτίμηση'**
  String get serviceOfflineEstimate;

  /// Live card subtitle when the phone has no network
  ///
  /// In el, this message translates to:
  /// **'χωρίς σήμα'**
  String get serviceOffline;

  /// iPhone Live Activity when the app stopped updating it: the minutes are hidden
  ///
  /// In el, this message translates to:
  /// **'Δεν ενημερώνεται · άνοιξε τις Στάσεις'**
  String get serviceLiveStale;

  /// Live card button: stop this alert for today
  ///
  /// In el, this message translates to:
  /// **'Σταμάτα'**
  String get serviceStop;

  /// Home-screen widget: a saved stop that is neither home nor work
  ///
  /// In el, this message translates to:
  /// **'Η στάση μου'**
  String get homeWidgetMyStop;

  /// Home-screen widget subtitle
  ///
  /// In el, this message translates to:
  /// **'{place} · κανένα λεωφορείο με GPS'**
  String homeWidgetNoBus(String place);

  /// Shown in brackets after the stop
  ///
  /// In el, this message translates to:
  /// **'καθυστέρηση {min}′'**
  String ruleHitDelay(int min);

  /// No description provided for @ruleHitIn.
  ///
  /// In el, this message translates to:
  /// **'σε ~{min}′'**
  String ruleHitIn(int min);

  /// late: empty or ' (3 min late)'
  ///
  /// In el, this message translates to:
  /// **'Το {line} έρχεται: επόμενη στάση {stop}{late}.'**
  String ruleHitNextStop(String line, String stop, String late);

  /// late: empty or ' (3 min late)'; eta: empty or ' in ~5 min'
  ///
  /// In el, this message translates to:
  /// **'Το {line} φτάνει στη στάση {stop}{late}{eta}.'**
  String ruleHitArrives(String line, String stop, String late, String eta);

  /// stops: '3 stops'; late: empty or ' (3 min late)'; eta: empty or ', in ~5 min'
  ///
  /// In el, this message translates to:
  /// **'Το {line} είναι {stops} πριν από {stop}{late}{eta}.'**
  String ruleHitStopsAway(
    String line,
    String stops,
    String stop,
    String late,
    String eta,
  );

  /// No description provided for @ruleHitLateTitle.
  ///
  /// In el, this message translates to:
  /// **'{line} αργεί {min}′'**
  String ruleHitLateTitle(String line, int min);

  /// eta: empty or ': arrives in ~5 min'; stops: empty or ' (3 stops)'
  ///
  /// In el, this message translates to:
  /// **'Για τη στάση {stop}{eta}{stops}.'**
  String ruleHitLateBody(String stop, String eta, String stops);

  /// No description provided for @ruleHitLateEta.
  ///
  /// In el, this message translates to:
  /// **'φτάνει σε ~{min}′'**
  String ruleHitLateEta(int min);

  /// No description provided for @ruleHitLeaveTitle.
  ///
  /// In el, this message translates to:
  /// **'Φύγε τώρα για το {line}'**
  String ruleHitLeaveTitle(String line);

  /// eta: empty or ' (in ~5 min)'
  ///
  /// In el, this message translates to:
  /// **'Για να είσαι στη στάση {stop} πριν έρθει{eta}.'**
  String ruleHitLeaveBody(String stop, String eta);

  /// No description provided for @ruleHitRideTitle.
  ///
  /// In el, this message translates to:
  /// **'Κατέβα στην επόμενη'**
  String get ruleHitRideTitle;

  /// No description provided for @ruleHitRideBody.
  ///
  /// In el, this message translates to:
  /// **'Επόμενη στάση: {stop}.'**
  String ruleHitRideBody(String stop);

  /// No description provided for @cityAthensName.
  ///
  /// In el, this message translates to:
  /// **'Αθήνα'**
  String get cityAthensName;

  /// The transit agency of Athens
  ///
  /// In el, this message translates to:
  /// **'ΟΑΣΑ'**
  String get cityAthensAgency;

  /// No description provided for @cityAthensAgencyOf.
  ///
  /// In el, this message translates to:
  /// **'του ΟΑΣΑ'**
  String get cityAthensAgencyOf;

  /// No description provided for @cityAthensAgencyThe.
  ///
  /// In el, this message translates to:
  /// **'Ο ΟΑΣΑ'**
  String get cityAthensAgencyThe;

  /// No description provided for @cityAthensIn.
  ///
  /// In el, this message translates to:
  /// **'στην Αθήνα'**
  String get cityAthensIn;

  /// No description provided for @cityThessalonikiName.
  ///
  /// In el, this message translates to:
  /// **'Θεσσαλονίκη'**
  String get cityThessalonikiName;

  /// The transit agency of Thessaloniki
  ///
  /// In el, this message translates to:
  /// **'ΟΣΕΘ'**
  String get cityThessalonikiAgency;

  /// No description provided for @cityThessalonikiAgencyOf.
  ///
  /// In el, this message translates to:
  /// **'του ΟΣΕΘ'**
  String get cityThessalonikiAgencyOf;

  /// No description provided for @cityThessalonikiAgencyThe.
  ///
  /// In el, this message translates to:
  /// **'Ο ΟΣΕΘ'**
  String get cityThessalonikiAgencyThe;

  /// No description provided for @cityThessalonikiIn.
  ///
  /// In el, this message translates to:
  /// **'στη Θεσσαλονίκη'**
  String get cityThessalonikiIn;

  /// The transit agency of a citybus.gr city
  ///
  /// In el, this message translates to:
  /// **'ΚΤΕΛ'**
  String get cityCitybusAgency;

  /// No description provided for @cityCitybusAgencyOf.
  ///
  /// In el, this message translates to:
  /// **'του Αστικού ΚΤΕΛ'**
  String get cityCitybusAgencyOf;

  /// No description provided for @cityCitybusAgencyThe.
  ///
  /// In el, this message translates to:
  /// **'Το ΚΤΕΛ'**
  String get cityCitybusAgencyThe;

  /// «in the city» of a citybus.gr city. Greek uses the stored Greek form, so this is only used in other languages: «in Patras»
  ///
  /// In el, this message translates to:
  /// **'{name}'**
  String cityCitybusIn(String name);

  /// A tag on a city whose buses mostly send no position
  ///
  /// In el, this message translates to:
  /// **'λίγα live'**
  String get serviceTagPartial;

  /// A tag on a city whose buses send no position: the timetable only
  ///
  /// In el, this message translates to:
  /// **'μόνο πρόγραμμα'**
  String get serviceTagTimetable;

  /// A tag on a city whose timetable has gaps
  ///
  /// In el, this message translates to:
  /// **'ελλιπές πρόγραμμα'**
  String get serviceTagGaps;

  /// Note on a city with no live positions. {inName} starts the sentence: «Στη Δράμα»
  ///
  /// In el, this message translates to:
  /// **'{inName} τα λεωφορεία δεν στέλνουν θέση. Βλέπεις μόνο τις ώρες του προγράμματος.'**
  String serviceNoteTimetable(String inName);

  /// Note on a city where only some buses send a position. {inName} starts the sentence: «Στη Βέροια»
  ///
  /// In el, this message translates to:
  /// **'{inName} μόνο μερικά λεωφορεία στέλνουν θέση. Οι υπόλοιπες ώρες είναι από το πρόγραμμα.'**
  String serviceNotePartial(String inName);

  /// Note on a city whose citybus.gr timetable is incomplete. {inName} starts the sentence: «Στην Άρτα»
  ///
  /// In el, this message translates to:
  /// **'{inName} το πρόγραμμα του citybus.gr είναι ελλιπές. Μπορεί να λείπουν δρομολόγια.'**
  String serviceNoteGaps(String inName);

  /// The city picker's search field hint
  ///
  /// In el, this message translates to:
  /// **'Βρες πόλη…'**
  String get menuCityFind;

  /// The city picker when the search finds nothing
  ///
  /// In el, this message translates to:
  /// **'Καμία πόλη.'**
  String get menuCityNone;

  /// The city picker's section of the citybus.gr cities
  ///
  /// In el, this message translates to:
  /// **'Άλλες πόλεις (αστικά ΚΤΕΛ)'**
  String get menuCityOthers;

  /// On the map: the phone is in another city the app knows; {name} is «στην Πάτρα» / "in Patras"
  ///
  /// In el, this message translates to:
  /// **'Η θέση σου είναι {name}.'**
  String mapInCityGo(String name);

  /// The button that switches the app to the city the phone is in
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε'**
  String get mapInCityOpen;

  /// No description provided for @coreKindBusStop.
  ///
  /// In el, this message translates to:
  /// **'στάση λεωφορείων'**
  String get coreKindBusStop;

  /// No description provided for @coreKindMetro.
  ///
  /// In el, this message translates to:
  /// **'σταθμός μετρό'**
  String get coreKindMetro;

  /// No description provided for @coreKindTram.
  ///
  /// In el, this message translates to:
  /// **'στάση τραμ'**
  String get coreKindTram;

  /// No description provided for @coreKindRail.
  ///
  /// In el, this message translates to:
  /// **'σταθμός προαστιακού'**
  String get coreKindRail;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'τη Δευτέρα'**
  String get coreLastRunOnMonday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'την Τρίτη'**
  String get coreLastRunOnTuesday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'την Τετάρτη'**
  String get coreLastRunOnWednesday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'την Πέμπτη'**
  String get coreLastRunOnThursday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'την Παρασκευή'**
  String get coreLastRunOnFriday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'το Σάββατο'**
  String get coreLastRunOnSaturday;

  /// The day of a last run: «the last 040 passes on Thursday ~0:40»
  ///
  /// In el, this message translates to:
  /// **'την Κυριακή'**
  String get coreLastRunOnSunday;

  /// A place in the trip planner
  ///
  /// In el, this message translates to:
  /// **'Κοντινότερος σταθμός μετρό'**
  String get coreNearestMetro;

  /// The direction of a stop: its next stops' names
  ///
  /// In el, this message translates to:
  /// **'προς {names}'**
  String coreToward(String names);

  /// No description provided for @coreDistanceM.
  ///
  /// In el, this message translates to:
  /// **'{m} μ.'**
  String coreDistanceM(int m);

  /// km: a number with one decimal, formatted by the app
  ///
  /// In el, this message translates to:
  /// **'{km} χλμ.'**
  String coreDistanceKm(String km);

  /// 8-point compass: north (short, next to a distance: «80 μ. Β»)
  ///
  /// In el, this message translates to:
  /// **'Β'**
  String get compassN;

  /// No description provided for @compassNE.
  ///
  /// In el, this message translates to:
  /// **'ΒΑ'**
  String get compassNE;

  /// No description provided for @compassE.
  ///
  /// In el, this message translates to:
  /// **'Α'**
  String get compassE;

  /// No description provided for @compassSE.
  ///
  /// In el, this message translates to:
  /// **'ΝΑ'**
  String get compassSE;

  /// No description provided for @compassS.
  ///
  /// In el, this message translates to:
  /// **'Ν'**
  String get compassS;

  /// No description provided for @compassSW.
  ///
  /// In el, this message translates to:
  /// **'ΝΔ'**
  String get compassSW;

  /// No description provided for @compassW.
  ///
  /// In el, this message translates to:
  /// **'Δ'**
  String get compassW;

  /// No description provided for @compassNW.
  ///
  /// In el, this message translates to:
  /// **'ΒΔ'**
  String get compassNW;

  /// Nearby stops: where the buses from a stop go (terminus names)
  ///
  /// In el, this message translates to:
  /// **'προς {dest}'**
  String mapStopTowards(String dest);

  /// Map button: rotate the map back so north is up.
  ///
  /// In el, this message translates to:
  /// **'Βόρειος πάνω'**
  String get mapNorthUp;

  /// Map button tooltip after centring: the next tap rotates the map with the phone's compass.
  ///
  /// In el, this message translates to:
  /// **'Γύρνα τον χάρτη με την πυξίδα'**
  String get mapCompassOn;

  /// Map button tooltip while the map follows the compass.
  ///
  /// In el, this message translates to:
  /// **'Σταμάτα την πυξίδα'**
  String get mapCompassOff;

  /// Map lock toggle tooltip when auto-zoom is enabled.
  ///
  /// In el, this message translates to:
  /// **'Αυτόματο ζουμ: ενεργό — πάτα για να το κλείσεις'**
  String get mapAutoFrameOn;

  /// Map lock toggle tooltip when auto-zoom is disabled.
  ///
  /// In el, this message translates to:
  /// **'Αυτόματο ζουμ: κλειστό — πάτα για να το ανοίξεις'**
  String get mapAutoFrameOff;

  /// Heading of a line's stop list with their number.
  ///
  /// In el, this message translates to:
  /// **'Στάσεις · {n}'**
  String lineStopsCount(int n);

  /// Button: open every stop of the line.
  ///
  /// In el, this message translates to:
  /// **'Όλες'**
  String get lineStopsAll;

  /// Button: fold the line's stop list again.
  ///
  /// In el, this message translates to:
  /// **'Λιγότερες'**
  String get lineStopsFewer;

  /// A folded run of stops in a line's list; tap opens them.
  ///
  /// In el, this message translates to:
  /// **'{n} στάσεις'**
  String lineStopsFolded(int n);

  /// Buses within a folded run of stops.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{1 λεωφορείο} other{{n} λεωφορεία}}'**
  String lineBusesOn(int n);

  /// Button on the line card: the line's statistics.
  ///
  /// In el, this message translates to:
  /// **'Στατιστικά'**
  String get lineStats;

  /// Collapsed disclosure header on line/vehicle panels grouping yesterday's quality summary, 7-day chart, and statistics.
  ///
  /// In el, this message translates to:
  /// **'Ποιότητα γραμμής'**
  String get qualitySectionTitle;

  /// Quality pill: the day of the stats.
  ///
  /// In el, this message translates to:
  /// **'Χθες'**
  String get qualityYesterday;

  /// Quality pill: the day of the stats, while yesterday's is not written.
  ///
  /// In el, this message translates to:
  /// **'Προχθές'**
  String get qualityDayBefore;

  /// Quality pill: the mean wait at a stop, followed by the minutes.
  ///
  /// In el, this message translates to:
  /// **'αναμονή'**
  String get qualityWait;

  /// Quality pill: the wait with even service.
  ///
  /// In el, this message translates to:
  /// **'(κανονικά {min})'**
  String qualityUsual(String min);

  /// Quality pill of a sparse line: runs that left on time out of 10.
  ///
  /// In el, this message translates to:
  /// **'{n} στα 10 δρομολόγια στην ώρα'**
  String qualityOnTime(String n);

  /// Planner section: the backend's trips with times and changes.
  ///
  /// In el, this message translates to:
  /// **'Επόμενες διαδρομές'**
  String get plannerTimed;

  /// Planner section under the timed trips: the bus lines found on the phone, as estimates (the web's heading).
  ///
  /// In el, this message translates to:
  /// **'Γραμμές κοντά, χωρίς ώρες'**
  String get plannerNoTimes;

  /// Planner: while the timed trips load.
  ///
  /// In el, this message translates to:
  /// **'Ψάχνω διαδρομές με ώρες…'**
  String get plannerTimedLoading;

  /// Planner: the backend planner did not answer (busy or offline); the app asks again after 30 s, up to three times, then shows the estimates.
  ///
  /// In el, this message translates to:
  /// **'Ο planner είναι απασχολημένος, ξαναδοκιμάζω…'**
  String get plannerTimedBusy;

  /// A timed trip that starts now.
  ///
  /// In el, this message translates to:
  /// **'Φύγε τώρα'**
  String get plannerLeaveNow;

  /// A timed trip: minutes until the user should set off.
  ///
  /// In el, this message translates to:
  /// **'Φύγε σε {min}′'**
  String plannerLeaveIn(int min);

  /// Planner row (UX v2 7A): where the first ride leaves from
  ///
  /// In el, this message translates to:
  /// **'από {stop}'**
  String plannerFromStop(String stop);

  /// Planner row: 3 min or more to spare at the change
  ///
  /// In el, this message translates to:
  /// **'αλλαγή άνετα'**
  String get plannerChangeEasy;

  /// Planner row: under 3 min to spare at a change
  ///
  /// In el, this message translates to:
  /// **'αλλαγή οριακά'**
  String get plannerChangeTight;

  /// No description provided for @plannerTight.
  ///
  /// In el, this message translates to:
  /// **'Οριακά'**
  String get plannerTight;

  /// No description provided for @plannerTightMissed.
  ///
  /// In el, this message translates to:
  /// **'Οριακά: η ανταπόκριση μάλλον χάνεται'**
  String get plannerTightMissed;

  /// No description provided for @plannerOnTime.
  ///
  /// In el, this message translates to:
  /// **'Προλαβαίνεις'**
  String get plannerOnTime;

  /// No description provided for @plannerOnTimeChange.
  ///
  /// In el, this message translates to:
  /// **'Προλαβαίνεις · φτάνεις {min}′ πριν την αλλαγή'**
  String plannerOnTimeChange(int min);

  /// No description provided for @plannerAlternative.
  ///
  /// In el, this message translates to:
  /// **'Πιο άνετη επιλογή: {depart} → {arrive} · {mins}′'**
  String plannerAlternative(String depart, String arrive, int mins);

  /// No description provided for @plannerAlternativeSame.
  ///
  /// In el, this message translates to:
  /// **'ίδια διάρκεια'**
  String get plannerAlternativeSame;

  /// No description provided for @plannerSeeAlternative.
  ///
  /// In el, this message translates to:
  /// **'Δες την'**
  String get plannerSeeAlternative;

  /// No description provided for @plannerTightLeaveNow.
  ///
  /// In el, this message translates to:
  /// **'Οριακά: ξεκίνα τώρα'**
  String get plannerTightLeaveNow;

  /// No description provided for @plannerTightLeaveIn.
  ///
  /// In el, this message translates to:
  /// **'Οριακά: {min}′ για να ξεκινήσεις'**
  String plannerTightLeaveIn(int min);

  /// No description provided for @plannerTightChangeNow.
  ///
  /// In el, this message translates to:
  /// **'Οριακά: αλλαγή χωρίς αναμονή'**
  String get plannerTightChangeNow;

  /// No description provided for @plannerTightChangeIn.
  ///
  /// In el, this message translates to:
  /// **'Οριακά: αλλαγή με {min}′ αναμονή'**
  String plannerTightChangeIn(int min);

  /// No description provided for @plannerChangeEasyAt.
  ///
  /// In el, this message translates to:
  /// **'αλλαγή {stop} άνετα'**
  String plannerChangeEasyAt(String stop);

  /// No description provided for @plannerChangeTightAt.
  ///
  /// In el, this message translates to:
  /// **'αλλαγή {stop} οριακά'**
  String plannerChangeTightAt(String stop);

  /// Planner: a departure from the timetable
  ///
  /// In el, this message translates to:
  /// **'πρόγραμμα'**
  String get plannerScheduled;

  /// No description provided for @plannerLiveDeparture.
  ///
  /// In el, this message translates to:
  /// **'ζωντανά'**
  String get plannerLiveDeparture;

  /// No description provided for @plannerLikelyMissed.
  ///
  /// In el, this message translates to:
  /// **'Μάλλον χάνεται'**
  String get plannerLikelyMissed;

  /// No description provided for @plannerMissedDeparture.
  ///
  /// In el, this message translates to:
  /// **'μάλλον χάνεται · ώρα κατ’ εκτίμηση'**
  String get plannerMissedDeparture;

  /// Planner (UX v2 7C): show the trips on one time axis
  ///
  /// In el, this message translates to:
  /// **'Χρονογραμμή'**
  String get plannerAsTimeline;

  /// Planner (UX v2 7A): show the trips as rows
  ///
  /// In el, this message translates to:
  /// **'Λίστα'**
  String get plannerAsList;

  /// No description provided for @plannerTapBar.
  ///
  /// In el, this message translates to:
  /// **'Πάτα μια μπάρα για να διαλέξεις.'**
  String get plannerTapBar;

  /// No description provided for @plannerGoAt.
  ///
  /// In el, this message translates to:
  /// **'Φύγε {clock}'**
  String plannerGoAt(String clock);

  /// No description provided for @plannerSteps.
  ///
  /// In el, this message translates to:
  /// **'Βήματα'**
  String get plannerSteps;

  /// Number of changes of a timed trip.
  ///
  /// In el, this message translates to:
  /// **'{n, plural, =1{1 αλλαγή} other{{n} αλλαγές}}'**
  String plannerChanges(int n);

  /// Metres walked on a timed trip.
  ///
  /// In el, this message translates to:
  /// **'{m} μ. με τα πόδια'**
  String plannerWalkM(int m);

  /// Route screen of a timed trip: its times are the timetable's.
  ///
  /// In el, this message translates to:
  /// **'Ώρες από το πρόγραμμα, όχι ζωντανά.'**
  String get routeTimedNote;

  /// Route screen of a timed trip: shows the whole trip on the map, walks dotted and rides in the line colour.
  ///
  /// In el, this message translates to:
  /// **'Δες τη διαδρομή στον χάρτη'**
  String get routeShowOnMap;

  /// No description provided for @routeStepOnMap.
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε στον χάρτη'**
  String get routeStepOnMap;

  /// Route screen: shares the trip as a Telegram message.
  ///
  /// In el, this message translates to:
  /// **'Στείλε το στο Telegram'**
  String get routeShareTelegram;

  /// Route screen: what the Telegram switch shares, while it is off.
  ///
  /// In el, this message translates to:
  /// **'Η διαδρομή και η ώρα έναρξης.'**
  String get routeTelegramNote;

  /// Route screen: the Telegram switch after it opened the app.
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε το Telegram · Ξεκίνα στις {time}'**
  String routeTelegramOpened(String time);

  /// Route screen: a switch that arms a reminder at the trip's departure time.
  ///
  /// In el, this message translates to:
  /// **'Πες μου πότε να ξεκινήσω'**
  String get routeStartReminder;

  /// Route screen: what the start reminder switch does, while it is off.
  ///
  /// In el, this message translates to:
  /// **'Υπενθύμιση όταν έρθει η ώρα.'**
  String get routeStartReminderNote;

  /// Route screen: the start reminder is armed for a time.
  ///
  /// In el, this message translates to:
  /// **'Θα σου πω στις {time}.'**
  String routeStartReminderArmed(String time);

  /// Route screen: the start reminder is armed and the time is close.
  ///
  /// In el, this message translates to:
  /// **'Θα σου πω στις {time} (σε {mins}′).'**
  String routeStartReminderSoon(String time, int mins);

  /// Route screen: the start reminder could not be set.
  ///
  /// In el, this message translates to:
  /// **'Δεν ορίστηκε υπενθύμιση εκκίνησης.'**
  String get routeStartReminderFailed;

  /// Route screen: the shared trip could not open Telegram.
  ///
  /// In el, this message translates to:
  /// **'Δεν άνοιξε το Telegram.'**
  String get routeTelegramFailed;

  /// The start reminder notification's title.
  ///
  /// In el, this message translates to:
  /// **'Ώρα να ξεκινήσεις!'**
  String get routeStartReminderNow;

  /// The start reminder notification: the trip and its departure time.
  ///
  /// In el, this message translates to:
  /// **'{from} → {to} · Ξεκίνα στις {time}'**
  String routeStartReminderBody(String from, String to, String time);

  /// The inline stop board under a route step.
  ///
  /// In el, this message translates to:
  /// **'Επόμενες αφίξεις'**
  String get stopNextArrivals;

  /// The inline stop board's link to the full stop card.
  ///
  /// In el, this message translates to:
  /// **'Κάρτα στάσης ›'**
  String get stopCardLink;

  /// The inline stop board refreshes every 30 seconds.
  ///
  /// In el, this message translates to:
  /// **'Ενημέρωση κάθε 30″'**
  String get stopPollNote;

  /// Route screen: first line of the shared Telegram message.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή: {from} → {to}'**
  String routeShareHeader(String from, String to);

  /// Route screen: one ride in the shared Telegram message (line, direction, boarding and alighting stops).
  ///
  /// In el, this message translates to:
  /// **'{line} προς {toward}: {from} → {to}'**
  String routeShareRide(String line, String toward, String from, String to);

  /// Route step: minutes waiting at the first stop or station of a timed trip.
  ///
  /// In el, this message translates to:
  /// **'Αναμονή στη στάση ~{wait}′'**
  String routeStopWait(int wait);

  /// The one line at the bottom of the screen while there is no network (#59).
  ///
  /// In el, this message translates to:
  /// **'Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει'**
  String get netDown;

  /// The bar at the bottom with no network. when: the data's clock, 14:32, or «χθες 22:10».
  ///
  /// In el, this message translates to:
  /// **'Χωρίς σύνδεση · δεδομένα {when}'**
  String netDownData(String when);

  /// No description provided for @netDownAgo.
  ///
  /// In el, this message translates to:
  /// **'πριν {ago}'**
  String netDownAgo(String ago);

  /// No description provided for @netYesterday.
  ///
  /// In el, this message translates to:
  /// **'χθες {clock}'**
  String netYesterday(String clock);

  /// No description provided for @netBack.
  ///
  /// In el, this message translates to:
  /// **'Συνδέθηκε · ενημέρωση…'**
  String get netBack;

  /// Settings switch: keep the city's map on the phone (#59).
  ///
  /// In el, this message translates to:
  /// **'Χάρτης χωρίς δίκτυο'**
  String get settingsOfflineMap;

  /// No description provided for @settingsOfflineMapSize.
  ///
  /// In el, this message translates to:
  /// **'{mb} MB στο κινητό · ενημερώνεται μόνο σε Wi-Fi'**
  String settingsOfflineMapSize(int mb);

  /// No description provided for @settingsOfflineMapWait.
  ///
  /// In el, this message translates to:
  /// **'Κατεβαίνει την επόμενη φορά που θα έχεις Wi-Fi (περίπου 40 MB)'**
  String get settingsOfflineMapWait;

  /// Live note under a list: the time of the last fetch that worked.
  ///
  /// In el, this message translates to:
  /// **'τελ. ενημέρωση: {time}'**
  String widgetsLastUpdate(String time);

  /// Quality pill: screen-reader name of the opened detail.
  ///
  /// In el, this message translates to:
  /// **'Λεπτομέρειες ποιότητας'**
  String get qualityDetailLabel;

  /// Quality pill, screen reader: level 3.
  ///
  /// In el, this message translates to:
  /// **'κανονικά'**
  String get qualityLevelNormal;

  /// Quality pill, screen reader: level 2.
  ///
  /// In el, this message translates to:
  /// **'λίγο χειρότερα από το συνηθισμένο'**
  String get qualityLevelWorse;

  /// Quality pill, screen reader: level 1.
  ///
  /// In el, this message translates to:
  /// **'πολύ χειρότερα από το συνηθισμένο'**
  String get qualityLevelMuchWorse;

  /// Quality pill detail: the 7 days are loading.
  ///
  /// In el, this message translates to:
  /// **'Φόρτωση…'**
  String get qualityLoading;

  /// Quality pill chart, screen reader: a day with no data.
  ///
  /// In el, this message translates to:
  /// **'χωρίς στοιχεία'**
  String get qualityNoData;

  /// Quality chart: short day names Sunday to Saturday, separated by |.
  ///
  /// In el, this message translates to:
  /// **'Κυ|Δε|Τρ|Τε|Πε|Πα|Σα'**
  String get qualityWeekdays;

  /// Quality detail of a frequent line: chart title.
  ///
  /// In el, this message translates to:
  /// **'Μέση αναμονή στη στάση, τελευταίες 7 μέρες'**
  String get qualityWaitTitle;

  /// Quality detail of a frequent line: what the dashed line is.
  ///
  /// In el, this message translates to:
  /// **'Διακεκομμένη: η αναμονή αν τα λεωφορεία έρχονταν ομοιόμορφα (το μισό του μεσοδιαστήματος).'**
  String get qualityWaitNote;

  /// Quality detail: passes of the day. window is « 07–21» or empty; off is qualityOffHeadway or empty.
  ///
  /// In el, this message translates to:
  /// **'{word}: {n} διελεύσεις{window}, κάθε ~{mean}′ κατά μέσο όρο{off}.'**
  String qualityWaitPasses(
    String word,
    String n,
    String window,
    String mean,
    String off,
  );

  /// Quality detail: share of passes that were bunched or after a long gap, out of 10.
  ///
  /// In el, this message translates to:
  /// **'· {k} στις 10 ήρθαν μαζί με άλλο ή μετά από μεγάλο κενό'**
  String qualityOffHeadway(String k);

  /// Quality detail of a sparse line: heading over the early / on time / late bar.
  ///
  /// In el, this message translates to:
  /// **'{word}, αναχώρηση από την αφετηρία ({measured} δρομολόγια)'**
  String qualityOtpHead(String word, String measured);

  /// Quality detail key: runs that left early.
  ///
  /// In el, this message translates to:
  /// **'νωρίτερα {n}'**
  String qualityKeyEarly(String n);

  /// Quality detail key: runs on time.
  ///
  /// In el, this message translates to:
  /// **'στην ώρα {n}'**
  String qualityKeyOnTime(String n);

  /// Quality detail key: runs that left late.
  ///
  /// In el, this message translates to:
  /// **'πιο αργά {n}'**
  String qualityKeyLate(String n);

  /// Quality detail of a sparse line: chart title.
  ///
  /// In el, this message translates to:
  /// **'Στην ώρα, τελευταίες 7 μέρες'**
  String get qualityOtpTitle;

  /// Quality detail of a sparse line: what on time means.
  ///
  /// In el, this message translates to:
  /// **'«Στην ώρα»: {window} από το πρόγραμμα. Όποιο φεύγει νωρίτερα από αυτό μετράει εκτός, γιατί όποιος έρχεται στην ώρα το χάνει. Διακεκομμένη: 80%.'**
  String qualityOtpNote(String window);

  /// The on-time window with an early limit.
  ///
  /// In el, this message translates to:
  /// **'από {early}′ νωρίτερα έως {late}′ αργότερα'**
  String qualityWindowEarly(String early, String late);

  /// The on-time window without an early limit.
  ///
  /// In el, this message translates to:
  /// **'από την ώρα του έως {late}′ αργότερα'**
  String qualityWindowOnTime(String late);

  /// No description provided for @helpLevelBus.
  ///
  /// In el, this message translates to:
  /// **'Όχημα της γραμμής που άνοιξες ή μιας από τις γραμμές σου: έχει το χρώμα της γραμμής. Το περίγραμμα το συγκρίνει με το συνηθισμένο αυτής της ώρας: πράσινο κανονικά, κίτρινο λίγο χειρότερα, κόκκινο πολύ χειρότερα, γκρι άγνωστο. Συχνή γραμμή: η απόσταση από το προηγούμενο όχημα· αραιή: η καθυστέρηση.'**
  String get helpLevelBus;

  /// No description provided for @levelLegendTitle.
  ///
  /// In el, this message translates to:
  /// **'Σε σύγκριση με το συνηθισμένο'**
  String get levelLegendTitle;

  /// No description provided for @levelLegendNormal.
  ///
  /// In el, this message translates to:
  /// **'κανονικά'**
  String get levelLegendNormal;

  /// No description provided for @levelLegendWorse.
  ///
  /// In el, this message translates to:
  /// **'λίγο χειρότερα'**
  String get levelLegendWorse;

  /// No description provided for @levelLegendMuchWorse.
  ///
  /// In el, this message translates to:
  /// **'πολύ χειρότερα'**
  String get levelLegendMuchWorse;

  /// No description provided for @levelLegendUnknown.
  ///
  /// In el, this message translates to:
  /// **'άγνωστο'**
  String get levelLegendUnknown;

  /// No description provided for @helpSlowRoute.
  ///
  /// In el, this message translates to:
  /// **'Κίτρινο περίγραμμα στη διαδρομή: κίνηση πιο αργή από συνήθως· κόκκινο: πολύ πιο αργή. Πάτημα: η ταχύτητα.'**
  String get helpSlowRoute;

  /// One live level phrase on a line card's vehicle row: the gap to the bus ahead, in whole minutes.
  ///
  /// In el, this message translates to:
  /// **'{min}′ μετά'**
  String levelGap(int min);

  /// Live level phrase: two buses are right behind each other.
  ///
  /// In el, this message translates to:
  /// **'κολλητά'**
  String get levelBunched;

  /// Live level phrase: the bus is within a minute of its schedule.
  ///
  /// In el, this message translates to:
  /// **'στην ώρα'**
  String get levelOnTime;

  /// Live level phrase: minutes behind the schedule. Keep the plus sign.
  ///
  /// In el, this message translates to:
  /// **'+{min}′'**
  String levelLate(int min);

  /// Live level phrase: minutes ahead of the schedule.
  ///
  /// In el, this message translates to:
  /// **'νωρίτερα {min}′'**
  String levelEarly(int min);

  /// Segment words: slower than usual.
  ///
  /// In el, this message translates to:
  /// **'πιο αργό'**
  String get levelSlower;

  /// Segment words: much slower than usual.
  ///
  /// In el, this message translates to:
  /// **'πολύ πιο αργό'**
  String get levelMuchSlower;

  /// How much slower than usual, the speed now and the usual speed, both in km/h. {how} is levelSlower or levelMuchSlower.
  ///
  /// In el, this message translates to:
  /// **'{how}: {speed} km/h, συνήθως {usual}'**
  String levelSegmentSpeed(String how, int speed, int usual);

  /// As levelSegmentSpeed, when the usual speed is not known.
  ///
  /// In el, this message translates to:
  /// **'{how}: {speed} km/h'**
  String levelSegmentSpeedNoUsual(String how, int speed);

  /// Note above the vehicle rows while the live levels are the last good answer. {age} is «3′» (minutes) or «40″» (seconds).
  ///
  /// In el, this message translates to:
  /// **'Ενημέρωση σε εξέλιξη · επίπεδα πριν από {age}'**
  String levelHeldNote(String age);

  /// Route screen: the sticky button that starts trip focus mode on the map (UX v2 7A).
  ///
  /// In el, this message translates to:
  /// **'Ακολούθησε τη διαδρομή'**
  String get routeFollowTrip;

  /// Route screen: under «Ακολούθησε τη διαδρομή».
  ///
  /// In el, this message translates to:
  /// **'Βήμα-βήμα στον χάρτη · και χωρίς σύνδεση'**
  String get routeFollowTripNote;

  /// Route screen: a walk step's button that opens walking directions in Google Maps.
  ///
  /// In el, this message translates to:
  /// **'Google Maps'**
  String get routeWalkMaps;

  /// Route screen: tooltip and screen-reader label of the Google Maps button.
  ///
  /// In el, this message translates to:
  /// **'Οδηγίες με τα πόδια στο Google Maps'**
  String get routeWalkMapsTip;

  /// Route screen: a walk's distance in metres (straight line, rounded).
  ///
  /// In el, this message translates to:
  /// **'~{m} μ.'**
  String routeWalkDist(int m);

  /// Trip focus card (UX v2 7A frame 3): which step of the trip.
  ///
  /// In el, this message translates to:
  /// **'Βήμα {n} από {total}'**
  String tripStepOf(int n, int total);

  /// A Προαστιακός corridor inside a trip sentence («Περιμένεις το …», «Στο …»), in place of its code.
  ///
  /// In el, this message translates to:
  /// **'Προαστιακό {name}'**
  String tripSuburbanLine(String name);

  /// Trip focus card: waiting at the stop or platform.
  ///
  /// In el, this message translates to:
  /// **'Περιμένεις το {line}'**
  String tripWaitFor(String line);

  /// Trip focus card: riding, when the stop to get off at has no name.
  ///
  /// In el, this message translates to:
  /// **'Στο {line}'**
  String tripRideOn(String line);

  /// No description provided for @tripReplan.
  ///
  /// In el, this message translates to:
  /// **'Βρες νέα διαδρομή'**
  String get tripReplan;

  /// No description provided for @tripReroute.
  ///
  /// In el, this message translates to:
  /// **'Νέα διαδρομή από εδώ'**
  String get tripReroute;

  /// No description provided for @tripRerouteSearching.
  ///
  /// In el, this message translates to:
  /// **'Εκτός διαδρομής · αναζήτηση νέας διαδρομής…'**
  String get tripRerouteSearching;

  /// No description provided for @tripRerouteReady.
  ///
  /// In el, this message translates to:
  /// **'Νέα διαδρομή από τη θέση σου'**
  String get tripRerouteReady;

  /// No description provided for @tripRerouteUndo.
  ///
  /// In el, this message translates to:
  /// **'Αναίρεση'**
  String get tripRerouteUndo;

  /// No description provided for @tripRerouteFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε νέα διαδρομή'**
  String get tripRerouteFailed;

  /// No description provided for @tripRerouteOffline.
  ///
  /// In el, this message translates to:
  /// **'Η αναπροσαρμογή χρειάζεται σύνδεση και θέση'**
  String get tripRerouteOffline;

  /// No description provided for @tripRerouteFromHere.
  ///
  /// In el, this message translates to:
  /// **'Η θέση μου'**
  String get tripRerouteFromHere;

  /// Trip focus card: the planned bus has gone, the user is still at the stop.
  ///
  /// In el, this message translates to:
  /// **'Το έχασες · περίμενε το επόμενο {line}'**
  String tripMissed(String line);

  /// Trip focus card: the trip is over.
  ///
  /// In el, this message translates to:
  /// **'Έφτασες!'**
  String get tripArrived;

  /// Trip focus card: where and when the ride leaves.
  ///
  /// In el, this message translates to:
  /// **'από {stop} · {clock}'**
  String tripFrom(String stop, String clock);

  /// Trip focus card: on a walk, the ride that follows.
  ///
  /// In el, this message translates to:
  /// **'μετά το {line} στις {clock}'**
  String tripThenLine(String line, String clock);

  /// Trip focus card: on a ride, when you get off.
  ///
  /// In el, this message translates to:
  /// **'κατεβαίνεις {clock}'**
  String tripOffAt(String clock);

  /// Trip focus card: the step after this one.
  ///
  /// In el, this message translates to:
  /// **'Μετά: {what}'**
  String tripNext(String what);

  /// Trip focus card: the countdown at zero.
  ///
  /// In el, this message translates to:
  /// **'τώρα'**
  String get tripNow;

  /// Trip focus bar: opens the list of the trip's steps.
  ///
  /// In el, this message translates to:
  /// **'Όλα τα βήματα'**
  String get tripAllSteps;

  /// No description provided for @tripMore.
  ///
  /// In el, this message translates to:
  /// **'Περισσότερα'**
  String get tripMore;

  /// Trip focus bar: ends trip focus mode.
  ///
  /// In el, this message translates to:
  /// **'Σταμάτα'**
  String get tripStopBtn;

  /// SnackBar shown when hardware Back stops the followed trip, with an Undo action.
  ///
  /// In el, this message translates to:
  /// **'Η διαδρομή σταμάτησε'**
  String get tripStopped;

  /// Trip focus card: on a walk, opens walking directions in Google Maps.
  ///
  /// In el, this message translates to:
  /// **'Οδηγίες στο Google Maps'**
  String get tripWalkMaps;

  /// Trip focus card: tooltip of the button that frames the whole trip on the map.
  ///
  /// In el, this message translates to:
  /// **'Όλη η διαδρομή στον χάρτη'**
  String get tripFitTrip;

  /// Station panel: heading of the metro station's exits (OpenStreetMap).
  ///
  /// In el, this message translates to:
  /// **'Έξοδοι σταθμού'**
  String get stationExits;

  /// Station panel: shows every exit of the station; n is how many.
  ///
  /// In el, this message translates to:
  /// **'Όλες ({n})'**
  String stationExitsAll(int n);

  /// Station panel: shows the first exits only again.
  ///
  /// In el, this message translates to:
  /// **'Λιγότερες'**
  String get stationExitsFewer;

  /// Station panel, route screen, trip focus: tooltip of the lift icon of an exit.
  ///
  /// In el, this message translates to:
  /// **'Ανελκυστήρας'**
  String get stationExitElevator;

  /// Route screen and trip focus: the station exit nearest to where the trip goes on; name is the exit's name.
  ///
  /// In el, this message translates to:
  /// **'Έξοδος: {name}'**
  String routeExitVia(String name);

  /// Route screen and trip focus: the station entrance nearest to where the trip comes from; name is the exit's name.
  ///
  /// In el, this message translates to:
  /// **'Είσοδος: {name}'**
  String routeEntryVia(String name);

  /// Trip mode live card (#60): a walk to a stop whose name is too long for the title (the name goes in the text below).
  ///
  /// In el, this message translates to:
  /// **'Περπάτα ως τη στάση'**
  String get tripCardWalkStop;

  /// Trip mode live card: the way into a station, down to the platform.
  ///
  /// In el, this message translates to:
  /// **'Κατέβα στην αποβάθρα'**
  String get tripCardEntry;

  /// Trip mode live card: the way out of a station.
  ///
  /// In el, this message translates to:
  /// **'Βγες από τον σταθμό'**
  String get tripCardExit;

  /// Trip mode live card: a transfer to another line, e.g. «Αλλαγή σε Μ2».
  ///
  /// In el, this message translates to:
  /// **'Αλλαγή σε {line}'**
  String tripCardChange(String line);

  /// Trip mode live card, under a walk: the ride after it leaves in min («7′»).
  ///
  /// In el, this message translates to:
  /// **'το {line} σε {min}'**
  String tripCardBusIn(String line, String min);

  /// Trip mode live card: on a ride; to is where the bus goes (its headsign's end).
  ///
  /// In el, this message translates to:
  /// **'Στο {line} → {to}'**
  String tripCardRide(String line, String to);

  /// Trip mode live card, under a ride: the stop to get off at.
  ///
  /// In el, this message translates to:
  /// **'Κατεβαίνεις {stop}'**
  String tripCardGetOff(String stop);

  /// Trip mode live card, under a wait: where the bus goes.
  ///
  /// In el, this message translates to:
  /// **'προς {to}'**
  String tripCardToward(String to);

  /// Trip mode live card: the planned bus has gone; the next one of the line comes in min («12′»).
  ///
  /// In el, this message translates to:
  /// **'Το έχασες · επόμενο {line} σε {min}'**
  String tripCardMissedNext(String line, String min);

  /// Trip mode live card: the planned bus has gone and no next one is known.
  ///
  /// In el, this message translates to:
  /// **'Το έχασες το {line}'**
  String tripCardMissed(String line);

  /// Trip mode notification (vibrates): time to leave for the first stop.
  ///
  /// In el, this message translates to:
  /// **'Φύγε τώρα'**
  String get tripMomentLeave;

  /// Trip mode notification (vibrates): the bus to take is about 2 minutes away.
  ///
  /// In el, this message translates to:
  /// **'Έρχεται το {line}'**
  String tripMomentBus(String line);

  /// Trip mode notification (vibrates): the next stop is the one to get off at.
  ///
  /// In el, this message translates to:
  /// **'Κατέβα στην επόμενη'**
  String get tripMomentOff;

  /// Trip mode notification (vibrates): off the ride, on to the next line.
  ///
  /// In el, this message translates to:
  /// **'Αλλαγή'**
  String get tripMomentTransfer;

  /// Trip mode notification (vibrates): the planned bus has gone.
  ///
  /// In el, this message translates to:
  /// **'Το έχασες'**
  String get tripMomentMissed;

  /// Trip mode: the foreground service's notification before the first card.
  ///
  /// In el, this message translates to:
  /// **'Ακολουθείς τη διαδρομή'**
  String get tripServiceTitle;

  /// Planner: after «~4′», a metro or tram time estimated from the STASY timetable, not live
  ///
  /// In el, this message translates to:
  /// **'εκτ.'**
  String get plannerEstShort;

  /// Planner offline card: suburban rail between two stations
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα {walk}′ συνολικά · τρένο κάθε 15–60′ (πρόγραμμα, όχι live)'**
  String plannerRailWalk(int walk);

  /// Planner offline card: a bus and the suburban rail
  ///
  /// In el, this message translates to:
  /// **'Προαστιακός κατά προσέγγιση, αναμονή ~{wait}′· live τρένα στον σταθμό.'**
  String plannerRailWait(int wait);

  /// Route step: the suburban board is loading
  ///
  /// In el, this message translates to:
  /// **'Αναζήτηση τρένου…'**
  String get routeSearchingTrain;

  /// Route step: the suburban train, live from railway.gov.gr
  ///
  /// In el, this message translates to:
  /// **'Το τρένο σε {eta} ({clock})'**
  String routeTrainLive(String eta, String clock);

  /// No description provided for @routeTrainTooEarly.
  ///
  /// In el, this message translates to:
  /// **'Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'**
  String get routeTrainTooEarly;

  /// Route step: the planned suburban train is cancelled
  ///
  /// In el, this message translates to:
  /// **'Το τρένο των {clock} ακυρώθηκε'**
  String routeTrainCancelled(String clock);

  /// Route step: the planned suburban train is not on the live board
  ///
  /// In el, this message translates to:
  /// **'Το τρένο του σχεδίου ({clock}) δεν φαίνεται στον πίνακα'**
  String routeTrainNotOnBoard(String clock);

  /// Route step: the next metro or tram by the STASY timetable (an estimate, not live)
  ///
  /// In el, this message translates to:
  /// **'Επόμενο σε ~{eta} ({clock})'**
  String routeStasyNext(String eta, String clock);

  /// No description provided for @vehicleSeeStop.
  ///
  /// In el, this message translates to:
  /// **'Δες τη στάση {stop}'**
  String vehicleSeeStop(String stop);

  /// No description provided for @settingsLanguage.
  ///
  /// In el, this message translates to:
  /// **'Γλώσσα'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In el, this message translates to:
  /// **'Συστήματος'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsGroupLook.
  ///
  /// In el, this message translates to:
  /// **'Εμφάνιση και γλώσσα'**
  String get settingsGroupLook;

  /// No description provided for @settingsGroupTrips.
  ///
  /// In el, this message translates to:
  /// **'Μετακινήσεις'**
  String get settingsGroupTrips;

  /// No description provided for @settingsGroupMap.
  ///
  /// In el, this message translates to:
  /// **'Χάρτης'**
  String get settingsGroupMap;

  /// No description provided for @settingsGroupAlerts.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποιήσεις'**
  String get settingsGroupAlerts;

  /// No description provided for @settingsGroupData.
  ///
  /// In el, this message translates to:
  /// **'Δεδομένα'**
  String get settingsGroupData;

  /// No description provided for @languageGreek.
  ///
  /// In el, this message translates to:
  /// **'Ελληνικά'**
  String get languageGreek;

  /// No description provided for @languageEnglish.
  ///
  /// In el, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Alert sheet, iPhone only, under the main button: the push server sends the alert (#37)
  ///
  /// In el, this message translates to:
  /// **'Στο iPhone έρχεται ως ειδοποίηση και φαίνεται στην οθόνη κλειδώματος, και με την εφαρμογή κλειστή.'**
  String get alertIosPushNote;

  /// Station card opened from a planned trip's step: the banner over what the trip needs here
  ///
  /// In el, this message translates to:
  /// **'Για τη διαδρομή σου'**
  String get stationTripTitle;

  /// Station card from a trip: the trip's line here
  ///
  /// In el, this message translates to:
  /// **'Για τη διαδρομή σου: {line}'**
  String stationTripLine(String line);

  /// Station card from a trip: the trip's line and its way here
  ///
  /// In el, this message translates to:
  /// **'Για τη διαδρομή σου: {line} προς {toward}'**
  String stationTripLineToward(String line, String toward);

  /// Station card from a trip: the named entrance or exit the trip uses
  ///
  /// In el, this message translates to:
  /// **'Είσοδος/έξοδος: {name}'**
  String stationTripGate(String name);

  /// Station card from a trip: show every departure, exit and nearby bus stop
  ///
  /// In el, this message translates to:
  /// **'Εμφάνιση όλου του σταθμού (έξοδοι & στάσεις)'**
  String get stationTripShowAll;

  /// Station card from a trip: back to the trip's line, way and exit only
  ///
  /// In el, this message translates to:
  /// **'Μόνο ό,τι χρειάζεται η διαδρομή'**
  String get stationTripShowLess;

  /// Trip focus: look at the step before (the trip keeps running)
  ///
  /// In el, this message translates to:
  /// **'Δες το προηγούμενο'**
  String get tripPrevStep;

  /// Trip focus: look at the step after (the trip keeps running)
  ///
  /// In el, this message translates to:
  /// **'Δες το επόμενο'**
  String get tripNextStep;

  /// Trip focus: the card shows another step than the current one; a tap goes back to the current step
  ///
  /// In el, this message translates to:
  /// **'Προεπισκόπηση · Επιστροφή στο τρέχον'**
  String get tripPreviewBack;

  /// Planner: shown when the user picks a 'Leave at' time that already passed on today's Athens service day
  ///
  /// In el, this message translates to:
  /// **'Η ώρα πέρασε. Διάλεξε νέα ώρα.'**
  String get plannerLaterPassed;

  /// Planner: one section under the timed trips with the phone's own estimates (bus lines, one change), not repeating a timed trip.
  ///
  /// In el, this message translates to:
  /// **'Άλλες διαδρομές'**
  String get plannerOtherRoutes;

  /// Trip card: a live delay makes the rider reach a later ride's stop after it leaves.
  ///
  /// In el, this message translates to:
  /// **'Δεν προλαβαίνεις το {line}'**
  String tripLinkMissed(String line);

  /// Trip card: why the connection is missed: the train's live delay in minutes.
  ///
  /// In el, this message translates to:
  /// **'το τρένο αργεί {min}′'**
  String tripLinkWhy(int min);

  /// Trip card: the followed suburban train is cancelled on the live board.
  ///
  /// In el, this message translates to:
  /// **'Το τρένο {line} ακυρώθηκε'**
  String tripTrainCancelled(String line);

  /// No description provided for @departureToday.
  ///
  /// In el, this message translates to:
  /// **'Σήμερα'**
  String get departureToday;

  /// No description provided for @departureTomorrow.
  ///
  /// In el, this message translates to:
  /// **'Αύριο'**
  String get departureTomorrow;

  /// No description provided for @placeSaveAction.
  ///
  /// In el, this message translates to:
  /// **'Αποθήκευση μέρους'**
  String get placeSaveAction;

  /// No description provided for @placeSaveOther.
  ///
  /// In el, this message translates to:
  /// **'Άλλο όνομα'**
  String get placeSaveOther;

  /// No description provided for @placeSavedAs.
  ///
  /// In el, this message translates to:
  /// **'Αποθηκεύτηκε ως {name}'**
  String placeSavedAs(String name);

  /// No description provided for @placeReplaceQuestion.
  ///
  /// In el, this message translates to:
  /// **'Αντικατάσταση του μέρους «{name}»;'**
  String placeReplaceQuestion(String name);

  /// No description provided for @placeReplaceAction.
  ///
  /// In el, this message translates to:
  /// **'Αντικατάσταση'**
  String get placeReplaceAction;

  /// No description provided for @placeSaveFailed.
  ///
  /// In el, this message translates to:
  /// **'Η αποθήκευση απέτυχε'**
  String get placeSaveFailed;

  /// Title of the emoji picker sheet/section for a saved place.
  ///
  /// In el, this message translates to:
  /// **'Εικονίδιο μέρους'**
  String get placeEmojiTitle;

  /// No description provided for @nearestMetroSuggestion.
  ///
  /// In el, this message translates to:
  /// **'Πλησιέστερο μετρό · {metres} μ.'**
  String nearestMetroSuggestion(int metres);

  /// No description provided for @mapTracks.
  ///
  /// In el, this message translates to:
  /// **'Γραμμές και συρμοί'**
  String get mapTracks;

  /// No description provided for @mapTracksHint.
  ///
  /// In el, this message translates to:
  /// **'Μετρό και τραμ από πρόγραμμα (~) · Προαστιακός από GPS'**
  String get mapTracksHint;

  /// No description provided for @stopArrivalsSchedule.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα'**
  String get stopArrivalsSchedule;

  /// No description provided for @stopArrivalsLoading.
  ///
  /// In el, this message translates to:
  /// **'Φόρτωση αφίξεων…'**
  String get stopArrivalsLoading;

  /// No description provided for @stopArrivalsUnknown.
  ///
  /// In el, this message translates to:
  /// **'Δεν υπάρχουν στοιχεία αφίξεων'**
  String get stopArrivalsUnknown;

  /// No description provided for @stopArrivalsEmpty.
  ///
  /// In el, this message translates to:
  /// **'Δεν υπάρχουν επόμενες αφίξεις'**
  String get stopArrivalsEmpty;

  /// No description provided for @stopArrivalsStale.
  ///
  /// In el, this message translates to:
  /// **'Παλιά δεδομένα'**
  String get stopArrivalsStale;

  /// No description provided for @stopArrivalsCode.
  ///
  /// In el, this message translates to:
  /// **'Κωδ. {code}'**
  String stopArrivalsCode(String code);

  /// No description provided for @widgetStopPick.
  ///
  /// In el, this message translates to:
  /// **'Στάση widget · {name}'**
  String widgetStopPick(String name);

  /// No description provided for @widgetStopAdd.
  ///
  /// In el, this message translates to:
  /// **'Προσθήκη στην αρχική οθόνη'**
  String get widgetStopAdd;

  /// No description provided for @widgetStopEmpty.
  ///
  /// In el, this message translates to:
  /// **'Πρόσθεσε μια στάση στα Αγαπημένα'**
  String get widgetStopEmpty;

  /// No description provided for @tripBoarded.
  ///
  /// In el, this message translates to:
  /// **'Επιβιβάστηκα'**
  String get tripBoarded;

  /// No description provided for @tripUndoBoarding.
  ///
  /// In el, this message translates to:
  /// **'Αναίρεση επιβίβασης'**
  String get tripUndoBoarding;

  /// No description provided for @tripAlighted.
  ///
  /// In el, this message translates to:
  /// **'Κατέβηκα'**
  String get tripAlighted;

  /// No description provided for @tripReached.
  ///
  /// In el, this message translates to:
  /// **'Έφτασα'**
  String get tripReached;

  /// No description provided for @tripReachedPlatform.
  ///
  /// In el, this message translates to:
  /// **'Είμαι στην αποβάθρα'**
  String get tripReachedPlatform;

  /// No description provided for @tripExitedStation.
  ///
  /// In el, this message translates to:
  /// **'Βγήκα από τον σταθμό'**
  String get tripExitedStation;

  /// No description provided for @tripAlightAlerts.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποιήσεις αποβίβασης'**
  String get tripAlightAlerts;

  /// No description provided for @tripAlightNext.
  ///
  /// In el, this message translates to:
  /// **'Επόμενη στάση: {stop}'**
  String tripAlightNext(String stop);

  /// No description provided for @tripAlightNow.
  ///
  /// In el, this message translates to:
  /// **'Κατέβα τώρα: {stop}'**
  String tripAlightNow(String stop);

  /// No description provided for @tripAlightPrepare.
  ///
  /// In el, this message translates to:
  /// **'Ετοιμάσου να κατέβεις'**
  String get tripAlightPrepare;

  /// No description provided for @tripAlightScheduled.
  ///
  /// In el, this message translates to:
  /// **'Πλησιάζει η αποβίβαση'**
  String get tripAlightScheduled;

  /// No description provided for @tripAlightTimetable.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα {time}'**
  String tripAlightTimetable(String time);

  /// No description provided for @searchLocalOffline.
  ///
  /// In el, this message translates to:
  /// **'Χωρίς σύνδεση · Τοπικά αποτελέσματα'**
  String get searchLocalOffline;

  /// No description provided for @eveningHomeTitle.
  ///
  /// In el, this message translates to:
  /// **'Τελευταία για σπίτι'**
  String get eveningHomeTitle;

  /// No description provided for @eveningOptions.
  ///
  /// In el, this message translates to:
  /// **'Επιλογές για το σπίτι'**
  String get eveningOptions;

  /// No description provided for @eveningUnavailable.
  ///
  /// In el, this message translates to:
  /// **'Οι ώρες αναχώρησης δεν είναι διαθέσιμες.'**
  String get eveningUnavailable;

  /// No description provided for @eveningNoTrips.
  ///
  /// In el, this message translates to:
  /// **'Δεν βρέθηκε άλλη διαδρομή για απόψε.'**
  String get eveningNoTrips;

  /// No description provided for @eveningTimetable.
  ///
  /// In el, this message translates to:
  /// **'βάσει προγράμματος'**
  String get eveningTimetable;

  /// No description provided for @eveningWalk.
  ///
  /// In el, this message translates to:
  /// **'Περπάτημα {min}′ · Google Maps'**
  String eveningWalk(int min);

  /// No description provided for @eveningPlanB.
  ///
  /// In el, this message translates to:
  /// **'Αν το χάσεις, πάρε {lines} · φύγε στις {time}'**
  String eveningPlanB(String lines, String time);

  /// No description provided for @eveningAlert.
  ///
  /// In el, this message translates to:
  /// **'Ειδοποίηση αναχώρησης για το τελευταίο'**
  String get eveningAlert;

  /// No description provided for @eveningCancelAlert.
  ///
  /// In el, this message translates to:
  /// **'Ακύρωση ειδοποίησης'**
  String get eveningCancelAlert;

  /// The evening card: a reminder armed from a different departure point is kept, not cancelled.
  ///
  /// In el, this message translates to:
  /// **'Υπενθύμιση από άλλη τοποθεσία · {time}'**
  String eveningAlertElsewhere(String time);

  /// No description provided for @eveningAlertFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν ορίστηκε ειδοποίηση αναχώρησης.'**
  String get eveningAlertFailed;

  /// Search: a chip that opens the city picker, with the current city.
  ///
  /// In el, this message translates to:
  /// **'Πόλη: {city} · Αλλαγή πόλης'**
  String searchCityBar(String city);

  /// Search: the subtitle of a suggested city to switch to.
  ///
  /// In el, this message translates to:
  /// **'Πόλη · πάτα για αλλαγή πόλης'**
  String get searchCityHint;

  /// Route screen: the shared Telegram message names when to start.
  ///
  /// In el, this message translates to:
  /// **'Ξεκίνα στις {time}'**
  String routeShareStart(String time);

  /// Route screen: primary action button for a scheduled trip.
  ///
  /// In el, this message translates to:
  /// **'Ξεκίνα στις {time} · Ακολούθησε'**
  String routeStartAtFollow(String time);

  /// Route screen: direction text beside a line badge without repeating the line number.
  ///
  /// In el, this message translates to:
  /// **'προς {toward}'**
  String routeToward(String toward);

  /// Route screen: compact label for live arrival status on a ride step.
  ///
  /// In el, this message translates to:
  /// **'Live'**
  String get routeLiveShort;

  /// Route screen: compact label for scheduled/timetable arrival status on a ride step.
  ///
  /// In el, this message translates to:
  /// **'Πρόγρ.'**
  String get routeScheduledShort;

  /// Planner: badge on the top-ranked route when multiple options exist.
  ///
  /// In el, this message translates to:
  /// **'Καλύτερη επιλογή'**
  String get plannerBestChoice;

  /// Planner and route screen: cue under grouped co-serving corridor line badges (e.g. 040 Α2 Β2).
  ///
  /// In el, this message translates to:
  /// **'όποιο έρθει πρώτο'**
  String get plannerFirstToArrive;

  /// Area search: action to save a place or pin directly as Home.
  ///
  /// In el, this message translates to:
  /// **'Αποθήκευση ως σπίτι'**
  String get saveAsHome;

  /// Area search: tooltip when a result is already saved as Home.
  ///
  /// In el, this message translates to:
  /// **'Αποθηκευμένο ως σπίτι'**
  String get savedHomeCurrent;

  /// Area search: confirmation snackbar after saving a place as Home.
  ///
  /// In el, this message translates to:
  /// **'Αποθηκεύτηκε ως σπίτι: {place}'**
  String savedAsHome(String place);

  /// Route screen: snackbar confirming the Telegram bot share link opened.
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε το @oasa_bus_bot'**
  String get routeTelegramBotOpened;

  /// Leave notification when ETA is uncertain or projected: a minute range.
  ///
  /// In el, this message translates to:
  /// **'Φύγε σε {low}–{high}′'**
  String ruleLeaveInRange(int low, int high);

  /// Quiet follow-up notification when the bus delays by 3+ minutes after leave-now.
  ///
  /// In el, this message translates to:
  /// **'{line}: καθυστέρηση +{min}′'**
  String ruleLeaveDelayedTitle(String line, int min);

  /// Body of the quiet follow-up notification when the bus delays after leave-now.
  ///
  /// In el, this message translates to:
  /// **'Πλησιάζει στη στάση {stop} σε {eta}.'**
  String ruleLeaveDelayedBody(String stop, String eta);

  /// Vehicle panel: collapsed 1-tap disclosure header for vehicle ID, fresh GPS age, speed, and trip guess.
  ///
  /// In el, this message translates to:
  /// **'Λεπτομέρειες οχήματος'**
  String get vehicleDetails;

  /// Accessibility label for an estimated arrival time.
  ///
  /// In el, this message translates to:
  /// **'εκτίμηση: {time}'**
  String etaEstimateSemantics(String time);

  /// Accessibility label for a scheduled timetable arrival time.
  ///
  /// In el, this message translates to:
  /// **'προγραμματισμένο: {time}'**
  String etaScheduledSemantics(String time);

  /// No description provided for @menuUpdatesToday.
  ///
  /// In el, this message translates to:
  /// **'Ενημερώσεις σήμερα'**
  String get menuUpdatesToday;

  /// No description provided for @alertsYourLines.
  ///
  /// In el, this message translates to:
  /// **'Για τις γραμμές και στάσεις σου'**
  String get alertsYourLines;

  /// No description provided for @alertsAll.
  ///
  /// In el, this message translates to:
  /// **'Όλες οι ενημερώσεις'**
  String get alertsAll;

  /// No description provided for @alertsEmpty.
  ///
  /// In el, this message translates to:
  /// **'Δεν υπάρχουν ενεργές ενημερώσεις σήμερα.'**
  String get alertsEmpty;

  /// No description provided for @alertsError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώθηκαν οι ενημερώσεις.'**
  String get alertsError;

  /// No description provided for @alertsOpenNotice.
  ///
  /// In el, this message translates to:
  /// **'Άνοιγμα ανακοίνωσης'**
  String get alertsOpenNotice;

  /// No description provided for @alertsImpactStrike.
  ///
  /// In el, this message translates to:
  /// **'Απεργία'**
  String get alertsImpactStrike;

  /// No description provided for @alertsImpactStopSkipped.
  ///
  /// In el, this message translates to:
  /// **'Δεν σταματά εδώ'**
  String get alertsImpactStopSkipped;

  /// No description provided for @alertsImpactDiversion.
  ///
  /// In el, this message translates to:
  /// **'Εκτροπή'**
  String get alertsImpactDiversion;

  /// No description provided for @alertsImpactGeneral.
  ///
  /// In el, this message translates to:
  /// **'Ανακοίνωση'**
  String get alertsImpactGeneral;

  /// No description provided for @alertsDiversionNote.
  ///
  /// In el, this message translates to:
  /// **'Ο χάρτης δείχνει την κανονική διαδρομή: ο ΟΑΣΑ δεν δίνει γεωμετρία εκτροπής.'**
  String get alertsDiversionNote;

  /// No description provided for @alertsPeriod.
  ///
  /// In el, this message translates to:
  /// **'{from} – {until}'**
  String alertsPeriod(String from, String until);

  /// No description provided for @cityCapLiveGps.
  ///
  /// In el, this message translates to:
  /// **'Live GPS'**
  String get cityCapLiveGps;

  /// No description provided for @cityCapRoutes.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομές'**
  String get cityCapRoutes;

  /// No description provided for @cityCapTimetableOnly.
  ///
  /// In el, this message translates to:
  /// **'Μόνο Πρόγραμμα'**
  String get cityCapTimetableOnly;

  /// No description provided for @favsRoutines.
  ///
  /// In el, this message translates to:
  /// **'Ρουτίνες'**
  String get favsRoutines;

  /// No description provided for @favsSetPlace.
  ///
  /// In el, this message translates to:
  /// **'Όρισε διεύθυνση'**
  String get favsSetPlace;

  /// No description provided for @favsLiveBadge.
  ///
  /// In el, this message translates to:
  /// **'Live'**
  String get favsLiveBadge;

  /// No description provided for @favsTimetableBadge.
  ///
  /// In el, this message translates to:
  /// **'Πρόγραμμα'**
  String get favsTimetableBadge;

  /// No description provided for @favsTimetableOnlyBadge.
  ///
  /// In el, this message translates to:
  /// **'Μόνο πρόγραμμα'**
  String get favsTimetableOnlyBadge;

  /// No description provided for @favsPlanTo.
  ///
  /// In el, this message translates to:
  /// **'Διαδρομή'**
  String get favsPlanTo;

  /// No description provided for @lineLoadError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώθηκε η γραμμή.'**
  String get lineLoadError;

  /// No description provided for @lineOftenMissed.
  ///
  /// In el, this message translates to:
  /// **'Συχνά δεν περνάει: {times}'**
  String lineOftenMissed(String times);

  /// No description provided for @lineOftenMissedMore.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{και άλλη 1} other{και άλλες {count}}}'**
  String lineOftenMissedMore(int count);

  /// No description provided for @lineOftenMissedDetail.
  ///
  /// In el, this message translates to:
  /// **'Δεν είδαμε λεωφορείο σε τουλάχιστον 4 από τις 5 τελευταίες μετρημένες καθημερινές. Ίσως έλειπε μόνο το GPS.'**
  String get lineOftenMissedDetail;

  /// No description provided for @stopLoadError.
  ///
  /// In el, this message translates to:
  /// **'Δεν φορτώθηκαν οι αφίξεις.'**
  String get stopLoadError;

  /// No description provided for @welcomeLanguageLabel.
  ///
  /// In el, this message translates to:
  /// **'Ελληνικά'**
  String get welcomeLanguageLabel;

  /// No description provided for @welcomePermissionsHeader.
  ///
  /// In el, this message translates to:
  /// **'Άδειες'**
  String get welcomePermissionsHeader;

  /// No description provided for @welcomePermissionsSubtitle.
  ///
  /// In el, this message translates to:
  /// **'Και οι δύο είναι προαιρετικές. Τις αλλάζεις όποτε θέλεις από τις ρυθμίσεις.'**
  String get welcomePermissionsSubtitle;

  /// No description provided for @lineReliabilityLabel.
  ///
  /// In el, this message translates to:
  /// **'Δεν φάνηκαν'**
  String get lineReliabilityLabel;

  /// No description provided for @lineReliabilityWeekdays.
  ///
  /// In el, this message translates to:
  /// **'καθημερινές'**
  String get lineReliabilityWeekdays;

  /// No description provided for @lineReliabilityWeekend.
  ///
  /// In el, this message translates to:
  /// **'Σαββατοκύριακα'**
  String get lineReliabilityWeekend;

  /// No description provided for @lineReliabilityNote.
  ///
  /// In el, this message translates to:
  /// **'{from}–{to} · {count, plural, =1{1 πλήρης μέρα} other{{count} πλήρεις μέρες}}. Μπορεί να έλειπε μόνο το GPS.'**
  String lineReliabilityNote(String from, String to, int count);

  /// No description provided for @lineReliabilityUnavailable.
  ///
  /// In el, this message translates to:
  /// **'Η αξιοπιστία δεν είναι διαθέσιμη τώρα.'**
  String get lineReliabilityUnavailable;

  /// No description provided for @widgetsAtStart.
  ///
  /// In el, this message translates to:
  /// **'στην αφετηρία'**
  String get widgetsAtStart;

  /// No description provided for @etaRangeSpoken.
  ///
  /// In el, this message translates to:
  /// **'σε {low} έως {high} λεπτά'**
  String etaRangeSpoken(int low, int high);

  /// No description provided for @etaAboutSpoken.
  ///
  /// In el, this message translates to:
  /// **'{count, plural, =1{περίπου 1 λεπτό} other{περίπου {count} λεπτά}}'**
  String etaAboutSpoken(int count);

  /// No description provided for @helpEtaRangeText.
  ///
  /// In el, this message translates to:
  /// **'Το 3–7′ σημαίνει ότι το λεωφορείο έρχεται συνήθως μέσα σε αυτά τα λεπτά: περίπου 8 στις 10 φορές, από μετρήσεις Δεκεμβρίου στην Αθήνα.'**
  String get helpEtaRangeText;

  /// No description provided for @muniReportLink.
  ///
  /// In el, this message translates to:
  /// **'Κάτι δεν ισχύει;'**
  String get muniReportLink;

  /// No description provided for @muniReportThanks.
  ///
  /// In el, this message translates to:
  /// **'Ευχαριστούμε. Θα ελέγξουμε το ωράριο με την πηγή του δήμου.'**
  String get muniReportThanks;

  /// No description provided for @muniReportMunicipality.
  ///
  /// In el, this message translates to:
  /// **'Δήμος'**
  String get muniReportMunicipality;

  /// No description provided for @muniReportLine.
  ///
  /// In el, this message translates to:
  /// **'Γραμμή'**
  String get muniReportLine;

  /// No description provided for @muniReportStop.
  ///
  /// In el, this message translates to:
  /// **'Στάση'**
  String get muniReportStop;

  /// No description provided for @muniReportShown.
  ///
  /// In el, this message translates to:
  /// **'Έδειξε'**
  String get muniReportShown;

  /// No description provided for @muniReportNoneShown.
  ///
  /// In el, this message translates to:
  /// **'κανένα άλλο σήμερα'**
  String get muniReportNoneShown;

  /// No description provided for @muniReportWhat.
  ///
  /// In el, this message translates to:
  /// **'Τι δεν ισχύει;'**
  String get muniReportWhat;

  /// No description provided for @muniReportNoShow.
  ///
  /// In el, this message translates to:
  /// **'Δεν πέρασε'**
  String get muniReportNoShow;

  /// No description provided for @muniReportOtherTime.
  ///
  /// In el, this message translates to:
  /// **'Πέρασε άλλη ώρα'**
  String get muniReportOtherTime;

  /// No description provided for @muniReportWrongRoute.
  ///
  /// In el, this message translates to:
  /// **'Άλλη διαδρομή ή στάση'**
  String get muniReportWrongRoute;

  /// No description provided for @muniReportDiscontinued.
  ///
  /// In el, this message translates to:
  /// **'Δεν κυκλοφορεί πια'**
  String get muniReportDiscontinued;

  /// No description provided for @muniReportOther.
  ///
  /// In el, this message translates to:
  /// **'Άλλο'**
  String get muniReportOther;

  /// No description provided for @muniReportDetails.
  ///
  /// In el, this message translates to:
  /// **'Λεπτομέρειες'**
  String get muniReportDetails;

  /// No description provided for @muniReportDetailsOptional.
  ///
  /// In el, this message translates to:
  /// **'Λεπτομέρειες (προαιρετικά)'**
  String get muniReportDetailsOptional;

  /// No description provided for @muniReportHint.
  ///
  /// In el, this message translates to:
  /// **'π.χ. Περίμενα από τις 14:00, πέρασε 14:25. Ή: Στη στάση γράφει άλλο ωράριο.'**
  String get muniReportHint;

  /// No description provided for @muniReportNote.
  ///
  /// In el, this message translates to:
  /// **'Στέλνονται τα παραπάνω και η ώρα τώρα ({time}). Όχι η θέση σου.'**
  String muniReportNote(String time);

  /// No description provided for @muniReportFailed.
  ///
  /// In el, this message translates to:
  /// **'Δεν στάλθηκε. Δοκίμασε ξανά.'**
  String get muniReportFailed;

  /// No description provided for @chartShowTable.
  ///
  /// In el, this message translates to:
  /// **'Πίνακας δεδομένων'**
  String get chartShowTable;

  /// No description provided for @chartHideTable.
  ///
  /// In el, this message translates to:
  /// **'Απόκρυψη πίνακα'**
  String get chartHideTable;

  /// No description provided for @chartColHour.
  ///
  /// In el, this message translates to:
  /// **'Ώρα'**
  String get chartColHour;

  /// No description provided for @chartColSpeed.
  ///
  /// In el, this message translates to:
  /// **'Ταχύτητα'**
  String get chartColSpeed;

  /// No description provided for @chartColRange.
  ///
  /// In el, this message translates to:
  /// **'Εύρος'**
  String get chartColRange;

  /// No description provided for @chartColSegment.
  ///
  /// In el, this message translates to:
  /// **'Τμήμα'**
  String get chartColSegment;

  /// No description provided for @chartColDate.
  ///
  /// In el, this message translates to:
  /// **'Ημερομηνία'**
  String get chartColDate;

  /// No description provided for @chartColDayType.
  ///
  /// In el, this message translates to:
  /// **'Τύπος'**
  String get chartColDayType;

  /// No description provided for @chartColDay.
  ///
  /// In el, this message translates to:
  /// **'Ημέρα'**
  String get chartColDay;

  /// No description provided for @chartColValue.
  ///
  /// In el, this message translates to:
  /// **'Τιμή'**
  String get chartColValue;

  /// No description provided for @chartColLevel.
  ///
  /// In el, this message translates to:
  /// **'Επίπεδο'**
  String get chartColLevel;

  /// No description provided for @chartSummarySpeedByHour.
  ///
  /// In el, this message translates to:
  /// **'Ωριαία ταχύτητα: από {min} έως {max} km/h στις {hours} ώρες με δεδομένα.'**
  String chartSummarySpeedByHour(String min, String max, int hours);

  /// No description provided for @chartSummaryBusesByHour.
  ///
  /// In el, this message translates to:
  /// **'Λεωφορεία ανά ώρα: μέγιστο {weekdayPeak} τις καθημερινές και {weekendPeak} τα Σαββατοκύριακα.'**
  String chartSummaryBusesByHour(int weekdayPeak, int weekendPeak);

  /// No description provided for @chartSummaryNext2km.
  ///
  /// In el, this message translates to:
  /// **'Επόμενα 2 χλμ: τρέχουσα ταχύτητα {now} km/h, τυπική ταχύτητα {min}–{max} km/h.'**
  String chartSummaryNext2km(int now, int min, int max);

  /// No description provided for @chartSummaryDailyHistory.
  ///
  /// In el, this message translates to:
  /// **'Ιστορικό {days} ημερών: από {min} έως {max} km/h.'**
  String chartSummaryDailyHistory(int days, String min, String max);

  /// No description provided for @chartSummaryQuality7d.
  ///
  /// In el, this message translates to:
  /// **'{title}: τελευταίες {count} ημέρες, πιο πρόσφατη τιμή {latest}, όριο αναφοράς {ref}.'**
  String chartSummaryQuality7d(
    String title,
    int count,
    String latest,
    String ref,
  );

  /// No description provided for @plannerServiceUnconfirmed.
  ///
  /// In el, this message translates to:
  /// **'μη επιβεβαιωμένη'**
  String get plannerServiceUnconfirmed;

  /// No description provided for @plannerServiceNotice.
  ///
  /// In el, this message translates to:
  /// **'Άνοιξε την επίσημη ανακοίνωση'**
  String get plannerServiceNotice;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['el', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'el':
      return AppLocalizationsEl();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
