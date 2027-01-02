// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Staseis';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSave => 'Save';

  @override
  String get commonRetry => 'Try again';

  @override
  String get commonLess => 'Less';

  @override
  String get commonMore => 'More';

  @override
  String get commonClose => 'Close';

  @override
  String get commonNext => 'Next';

  @override
  String get commonOk => 'OK';

  @override
  String get commonNow => 'now';

  @override
  String get commonAtStop => 'at the stop';

  @override
  String get commonOnTime => 'on time';

  @override
  String get commonSearching => 'Searching…';

  @override
  String get commonLocating => 'Finding your location…';

  @override
  String get commonHome => 'Home';

  @override
  String get commonWork => 'Work';

  @override
  String get commonMetro => 'Metro';

  @override
  String get commonTram => 'Tram';

  @override
  String get commonSuburban => 'Suburban rail';

  @override
  String get commonBuses => 'Buses';

  @override
  String get commonNoNotificationPermission =>
      'To notify you, the app needs permission to send notifications.';

  @override
  String stopsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
    );
    return '$_temp0';
  }

  @override
  String minutesShort(int n) {
    return '$n′';
  }

  @override
  String mapOnBusSnack(String line) {
    return 'On the $line? Pick where you get off.';
  }

  @override
  String get mapOnBusSnackAction => 'Open it';

  @override
  String get mapOutsideCities =>
      'You\'re outside our cities: no timetables here.';

  @override
  String get mapLayersMine => 'Map: my lines';

  @override
  String get mapLayers => 'What the map shows';

  @override
  String get mapWhereAmI => 'Where am I';

  @override
  String get mapMenu => 'Menu';

  @override
  String get mapTitle => 'Map';

  @override
  String get mapLegend => 'What each symbol means';

  @override
  String get mapBusesAllHint => 'Buses: all. Star a line to see only yours.';

  @override
  String get mapAllBuses => 'All buses';

  @override
  String get mapMyLines => 'My lines';

  @override
  String get mapAdvanced => 'Advanced';

  @override
  String get mapOthersWhenSelected =>
      'When you tap a bus or a line, the others:';

  @override
  String get mapOthersNormal => 'Show';

  @override
  String get mapOthersDim => 'Dim';

  @override
  String get mapOthersHide => 'Hide';

  @override
  String get mapRecentOnly => 'Recent position only';

  @override
  String get mapRecentOnlyHint => 'Sent a position in the last 1½ min.';

  @override
  String get mapOnTimeOnly => 'On time only';

  @override
  String get mapOnTimeOnlyHint => 'Up to 5 min late.';

  @override
  String get mapShowAge => 'How old the position is';

  @override
  String get mapShowAgeHint => 'Next to each bus. Old ones always show it.';

  @override
  String get mapAttribution =>
      'Map: © OpenStreetMap contributors · OpenFreeMap';

  @override
  String get mapSeeNearby => 'See what passes near you';

  @override
  String get mapLocationPitch =>
      'With your location you see the nearest stops and when the bus is coming. Your location stays on your phone.';

  @override
  String get mapUseMyLocation => 'Use my location';

  @override
  String get mapOrSearch => 'Or type a stop or line in the search.';

  @override
  String get mapLoadingStops => 'Loading stops…';

  @override
  String get mapLoadingVehicles => 'Loading vehicles…';

  @override
  String get mapLoadFailed => 'Couldn’t load vehicles ·';

  @override
  String get mapLoadRetry => 'Try again';

  @override
  String get mapNoStopWithin => 'No stops within 2.5 km.';

  @override
  String get mapDragForMore => 'drag for more stops';

  @override
  String get mapNoSavedStops =>
      'No saved stops yet. Open a stop and tap the star.';

  @override
  String get mapFavorites => 'Favourites';

  @override
  String get mapAllFavorites => 'All favourites · add, home, work';

  @override
  String get mapNearPin => 'Near the pin';

  @override
  String get mapAreaSearch => 'Search an area';

  @override
  String get mapTapPoint => 'Or tap a point on the map.';

  @override
  String get mapAreaEmpty => 'No area found.';

  @override
  String get mapNearYou => 'Near you';

  @override
  String mapQuietLines(String lines) {
    return '$lines: no bus with GPS right now';
  }

  @override
  String get mapWalkDirections => 'Walking directions';

  @override
  String mapWalkDirectionsMin(int m) {
    return 'Walking directions, $m min';
  }

  @override
  String get mapCancelled => 'cancelled';

  @override
  String get mapRailLive => 'live from railway.gov.gr';

  @override
  String get mapMetroSchedule => 'STASY timetable, not live';

  @override
  String get mapModeAll => 'All';

  @override
  String get mapSheetCollapse => 'Collapse';

  @override
  String get mapSheetExpand => 'Expand';

  @override
  String get mapStopsNear => 'Stops nearby';

  @override
  String get mapPlanToPlace => 'Directions here';

  @override
  String get mapPlanFromPlace => 'From here';

  @override
  String get addressCheck => 'Check the pin: this address is uncertain.';

  @override
  String get addressAmbiguous => 'Check the location';

  @override
  String addressNumberUnconfirmed(String number) {
    return 'House number $number was not confirmed';
  }

  @override
  String get addressNumberUnknown => 'House number was not confirmed';

  @override
  String get addressPickPin => 'Choose a point on the map';

  @override
  String get addressPinHint => 'Choose the exact point on the map.';

  @override
  String get addressConfirmPin => 'Confirm point';

  @override
  String get addressSelectedPoint => 'Selected point';

  @override
  String addressPlannerChoose(String reason) {
    return '$reason. Open search and choose a point on the map.';
  }

  @override
  String get shareNoPlace => 'Couldn\'t find the place you shared.';

  @override
  String get mapNoStopWithin600 => 'No stops within 600 m.';

  @override
  String mapStopDistLines(int dist, String lines) {
    return '$dist m · $lines';
  }

  @override
  String mapBusesOnRoad(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count buses on the road',
      one: '1 bus on the road',
    );
    return '$_temp0';
  }

  @override
  String get mapAllOnTime => 'all on time';

  @override
  String mapLateCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count are over 5′ late',
      one: '1 is over 5′ late',
    );
    return '$_temp0';
  }

  @override
  String get mapMyLinesNow => 'My lines now';

  @override
  String get mapMyLinesHint => 'other buses hidden · tap a line for its route';

  @override
  String get mapNoLineSelected =>
      'No line selected. Pick one from the map button (drag the panel down).';

  @override
  String get plannerTitle => 'Directions';

  @override
  String get plannerMyLocation => 'My location';

  @override
  String get plannerClear => 'Clear';

  @override
  String get stopPlanTo => 'Get directions here';

  @override
  String get stopPlanFrom => 'Start a trip here';

  @override
  String get plannerPickOnMap => 'Choose on map';

  @override
  String get plannerTapOrigin => 'Tap your starting point on the map';

  @override
  String get plannerTapDestination => 'Tap your destination on the map';

  @override
  String get plannerMapOrigin => 'Start on map';

  @override
  String get plannerMapDestination => 'Destination on map';

  @override
  String get plannerFrom => 'From';

  @override
  String get plannerTo => 'To';

  @override
  String get plannerWhereAreYou => 'Where are you?';

  @override
  String get plannerWhereTo => 'Where to? stop, area, shop, address';

  @override
  String get plannerSwap => 'Swap';

  @override
  String get plannerNow => 'Now';

  @override
  String get plannerLater => 'Later';

  @override
  String plannerLeaveAt(String time) {
    return 'Leave $time';
  }

  @override
  String get plannerWithMetro => 'Metro, tram, suburban rail';

  @override
  String get plannerSamePoint => 'Origin and destination are the same point.';

  @override
  String get plannerChangeTo => 'Change destination';

  @override
  String get plannerWalkTitle => 'Walk';

  @override
  String plannerWalkEstimate(int m, int min) {
    return '$m m · about $min min';
  }

  @override
  String get plannerShowTransit => 'Show transit';

  @override
  String get plannerLinesFailed =>
      'The lines didn’t load. You need a connection the first time.';

  @override
  String get plannerPickFrom =>
      'Pick where you leave from or allow location: that is how your walk to the stop is worked out.';

  @override
  String get plannerPickTo =>
      'Pick where you’re going. You’ll see buses with no change or one, and the metro, tram or suburban rail when it suits you.';

  @override
  String get plannerNoBus =>
      'No bus within 500 m of your start and destination, not even with one change. Try a nearby stop, the metro, the tram or suburban rail.';

  @override
  String get plannerPickToBus =>
      'Pick where you’re going. You’ll see buses with no change or one.';

  @override
  String get plannerNoBusOnly =>
      'No bus within 500 m of your start and destination, not even with one change. Try a nearby stop.';

  @override
  String get plannerModeBus => 'Bus';

  @override
  String get plannerNoSelectedModes => 'No routes found with these modes.';

  @override
  String get plannerDirect => 'No change';

  @override
  String get plannerOneChange => 'One change';

  @override
  String plannerTimeBreakdown(int walk, int wait, int ride) {
    return 'Walk $walk′ · Wait $wait′ · Ride $ride′';
  }

  @override
  String get plannerTimesLive =>
      'Times: walking 4.5 km/h, bus 15 km/h with stops; the wait is live from the buses’ GPS.';

  @override
  String get plannerTimesLater =>
      'For later we don’t know which bus will come: the times leave out the wait.';

  @override
  String plannerMetroWalk(int walk) {
    return '$walk′ walk in total · a train every few minutes (timetable, not live)';
  }

  @override
  String get plannerMetroWait => 'Metro by the timetable (not live), wait ~5′.';

  @override
  String plannerBoardChange(String board, String change) {
    return 'Board: $board · change: $change';
  }

  @override
  String plannerTransferWalk(int m) {
    return ' ($m m on foot)';
  }

  @override
  String plannerStopsWalk(int stops, int walk) {
    return '$stops stops · $walk′ walk';
  }

  @override
  String plannerBoard(String stop) {
    return 'Board: $stop';
  }

  @override
  String plannerGetOff(String stop) {
    return 'Get off: $stop';
  }

  @override
  String get plannerNearMyLocation => 'near your location';

  @override
  String plannerNearStop(String stop) {
    return 'near $stop';
  }

  @override
  String get plannerNearMeApprox => 'Near my location (approximate)';

  @override
  String plannerPlaceHint(String name) {
    return '$name: address or area';
  }

  @override
  String get plannerFromHint => 'From: stop, area, address';

  @override
  String get plannerToHint => 'To: stop, area, shop, address';

  @override
  String get plannerPlacePrivacy =>
      'An area nearby is enough. We keep nothing: the place stays only on your phone.';

  @override
  String get plannerNoLocation =>
      'Couldn’t find your location. Turn on location or pick a place.';

  @override
  String routeArrive(String time) {
    return 'arrive ~$time';
  }

  @override
  String routeEstimateMetro(int wait) {
    return 'Estimate with a ~$wait′ wait for the train.';
  }

  @override
  String get routeEstimateLive =>
      'Estimate without the wait for the first bus; the wait shows live in its step.';

  @override
  String get routeEstimateLater => 'For later: estimate without the wait.';

  @override
  String get routeWalkToDest => 'Walk to your destination';

  @override
  String routeStationExit(String name) {
    return 'Exit $name station';
  }

  @override
  String routeStationEntry(String name) {
    return 'To the platform · $name station';
  }

  @override
  String routeStationChange(String line, String name) {
    return 'Change to $line · $name';
  }

  @override
  String routeWalkToStation(String name) {
    return 'Walk to $name station';
  }

  @override
  String routeWalkToStop(String name) {
    return 'Walk to the $name stop';
  }

  @override
  String routeWalkTo(String name) {
    return 'Walk to $name';
  }

  @override
  String routeBoard(String line) {
    return 'Board the $line';
  }

  @override
  String routeBoardToward(String line, String toward) {
    return 'Board the $line towards $toward';
  }

  @override
  String routeStop(String name) {
    return 'Stop: $name';
  }

  @override
  String routeGetOff(String name) {
    return 'Get off: $name';
  }

  @override
  String routeChangeWait(int wait) {
    return 'Change: wait ~$wait′';
  }

  @override
  String routeTrainEvery(int wait) {
    return 'A train every few minutes (timetable, not live), wait ~$wait′';
  }

  @override
  String get routeWhereGetOff => 'Where do I get off?';

  @override
  String get routeLeaveInTime => 'Leave on time';

  @override
  String get routeNoBusNear => 'No bus with GPS nearby right now';

  @override
  String get routeCantCatch => 'You can’t catch the ones coming now';

  @override
  String routeJustMissed(Object eta, Object walk) {
    return 'in $eta · needs $walk′ walking';
  }

  @override
  String get routeSearchingNext => 'Looking for the next bus…';

  @override
  String routeNextCatch(String eta, String clock) {
    return 'Next one you can catch: $eta ($clock)';
  }

  @override
  String routePlannedBus(String eta, String clock) {
    return 'Your planned bus in $eta ($clock)';
  }

  @override
  String routePlannedNotLive(String clock) {
    return 'Your planned bus ($clock) is not live yet';
  }

  @override
  String get routeLeaveNow => 'leave now';

  @override
  String routeLeaveIn(int n) {
    return 'leave in $n′';
  }

  @override
  String get mapSelBack => 'Back';

  @override
  String mapSelLine(String line) {
    return 'Line $line';
  }

  @override
  String get mapSelStop => 'Stop';

  @override
  String get plannerPlaceNotFound => 'No place by that name.';

  @override
  String searchNoResults(String q) {
    return 'Nothing for “$q”.';
  }

  @override
  String get searchClear => 'Clear';

  @override
  String get searchComplete => 'Fill in';

  @override
  String get searchHint => 'Stop, line or place';

  @override
  String get searchRecent => 'Recent';

  @override
  String get searchSectionLines => 'Lines';

  @override
  String get searchSectionStations => 'Stations';

  @override
  String get searchSectionStops => 'Stops';

  @override
  String get searchSectionPlaces => 'Places';

  @override
  String get searchRecentRemove => 'Remove from recent';

  @override
  String get searchBackLabel => 'Search';

  @override
  String searchHiddenResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results in hidden modes',
      one: '1 result in hidden modes',
    );
    return '$_temp0';
  }

  @override
  String get searchShow => 'Show';

  @override
  String searchMunicipal(String municipality) {
    return 'Municipal · $municipality';
  }

  @override
  String get stationRail => 'Suburban rail station';

  @override
  String get stationMetroTram => 'Metro / tram station';

  @override
  String get stationDeparturesFailed =>
      'The departures didn’t load. Trying again shortly.';

  @override
  String get stationBusStopsNear => 'Bus stops nearby';

  @override
  String get stationNoTrain => 'No trains in the next few hours.';

  @override
  String get railExactTitle => 'Notify me on time?';

  @override
  String get railExactBody =>
      'Allow “Alarms & reminders” in Android settings to receive this alert on time.';

  @override
  String get railInexact => 'Without exact alarms, this alert may arrive late.';

  @override
  String get railSnapshot =>
      'The alert uses the estimate shown here. It won’t adjust for later delays.';

  @override
  String get railBefore => 'Remind me before the estimated arrival';

  @override
  String get railCancel => 'Cancel arrival alert';

  @override
  String get railFailure => 'Couldn’t update the arrival alert. Try again.';

  @override
  String stationTrain(String train) {
    return 'Train $train';
  }

  @override
  String stationDelay(int n) {
    return '+$n′ late';
  }

  @override
  String get stationLine => 'line';

  @override
  String get stationRailNote =>
      'Live from railway.gov.gr. The board only gives the next stop; “towards” is the end of the line.';

  @override
  String stationToward(String name) {
    return 'towards $name';
  }

  @override
  String stationNextStop(String name) {
    return 'next stop $name';
  }

  @override
  String get stationNoMetroTimes =>
      'Metro and tram times are not available yet.';

  @override
  String get stationNoDeparture => 'No departures in the next hour.';

  @override
  String get stationIndicative =>
      'Indicative, from the STASY timetable (not live).';

  @override
  String get stationSchedule => 'From the STASY timetable (not live).';

  @override
  String get muniBadge => 'M';

  @override
  String muniFromStop(String stop) {
    return ' from $stop';
  }

  @override
  String get muniScheduled => 'Scheduled · not live';

  @override
  String muniLine(String municipality) {
    return 'Municipal line · $municipality';
  }

  @override
  String get muniNoTimetable =>
      'We don’t have a checked timetable for this line.';

  @override
  String get muniTimetableLink => 'Municipality’s timetable';

  @override
  String get muniNextDepartures => 'Next departures';

  @override
  String get muniNoMoreToday =>
      'No more trips today, according to the timetable.';

  @override
  String get muniApproxNote =>
      '≈: the municipality gives a frequency, not exact times.';

  @override
  String muniTimetableChecked(String municipality, String date) {
    return 'Timetable: $municipality, checked $date.';
  }

  @override
  String get muniPageLink => 'Municipality’s page';

  @override
  String muniRouteSource(String source) {
    return 'Route and stops: $source';
  }

  @override
  String get muniStopKicker => 'Municipal line stop';

  @override
  String get muniLinesFailed =>
      'The municipal lines didn’t load. Try again shortly.';

  @override
  String get muniNoCheckedTimetable => 'No checked timetable';

  @override
  String get muniNoMoreTodayShort => 'No more trips today';

  @override
  String get muniTimesFromStart =>
      'The times are from the first stop the municipality gives, not from this stop.';

  @override
  String get helpDelayUpTo2 => 'up to 2′ or early';

  @override
  String get helpDelayOver10 => 'over 10′';

  @override
  String get helpDelayNoTrip => 'no scheduled trip';

  @override
  String get helpDelayTitle => 'Delay against the timetable';

  @override
  String get helpBus =>
      'A bus. Tap it to open its whole line, with a ring round every vehicle.';

  @override
  String get helpMyBus =>
      'A bus on one of your lines: it has the line’s colour, and the ring around it shows the delay.';

  @override
  String get helpDirection =>
      'The direction it is heading. Missing when unknown.';

  @override
  String get helpFaded =>
      'Faded: its position is old, over 1½ min. Next to it you see how old (e.g. 2′).';

  @override
  String get helpBlueRing => 'Blue ring: the bus or line you opened.';

  @override
  String get helpRoute =>
      'The route, with arrows showing the way it goes. Each direction has its own lane.';

  @override
  String get helpStop => 'A stop. Tap it to see what’s coming.';

  @override
  String get helpTapEmpty =>
      'Tap an empty spot on the map to close whatever is open.';

  @override
  String get helpDataTitle => 'Where the data comes from';

  @override
  String get helpPosition => 'Position';

  @override
  String helpPositionText(String agency) {
    return 'Every bus sends its GPS to $agency. Our server reads it about every 30″. Between two positions the app moves the bus along its route at its own speed.';
  }

  @override
  String get helpEta => 'Arrival time';

  @override
  String helpEtaText(String agency) {
    return 'The app works it out from where the bus is and the typical speed on each stretch of road (from the positions of the last 14 days). It isn’t $agency’s prediction.';
  }

  @override
  String get helpDelay => 'Delay';

  @override
  String helpDelayText(String agency) {
    return 'Compared with $agency’s timetable for the trip the bus is running.';
  }

  @override
  String get helpTilde => '“~” before a time';

  @override
  String get helpTildeText =>
      'About: the bus is still far away or at its start. Offline: an estimate from the latest data. It corrects itself once there is signal.';

  @override
  String get lineSpeedTitle => 'Line speed';

  @override
  String get lineSpeedDaysFailed => 'The daily statistics didn’t load.';

  @override
  String get lineSpeedNext2km => 'The next 2 km';

  @override
  String lineSpeedAheadHint(int kmh) {
    return 'The usual speed per 200 m on this day and time; the line is the bus now ($kmh km/h).';
  }

  @override
  String get lineSpeedNoData =>
      'No measurements for this line in the last few days.';

  @override
  String get lineSpeedNoAhead =>
      'No usual speeds for the road ahead of this bus yet.';

  @override
  String get lineSpeedNoStats =>
      'Speeds are not measured in this city: its buses send no position.';

  @override
  String lineSpeedLastDays(int n) {
    return 'The last $n days';
  }

  @override
  String get lineSpeedKmhWeekdays => 'km/h weekdays';

  @override
  String get lineSpeedKmhWeekends => 'km/h weekends';

  @override
  String lineSpeedRank(int place, int total) {
    return 'Yesterday: no. $place slowest of $total lines.';
  }

  @override
  String lineSpeedDayKmh(String date, String kmh) {
    return '$date: $kmh km/h';
  }

  @override
  String get lineSpeedWeekday => 'weekday';

  @override
  String get lineSpeedWeekend => 'weekend';

  @override
  String lineSpeedFooter(String agency) {
    return 'Mean speed over the whole day, stops included. Source: $agency position logs from our server.';
  }

  @override
  String get lineSpeedMon => 'Mo';

  @override
  String get lineSpeedTue => 'Tu';

  @override
  String get lineSpeedWed => 'We';

  @override
  String get lineSpeedThu => 'Th';

  @override
  String get lineSpeedFri => 'Fr';

  @override
  String get lineSpeedSat => 'Sa';

  @override
  String get lineSpeedSun => 'Su';

  @override
  String alertNoSchedule(String line) {
    return 'No timetable found for the $line.';
  }

  @override
  String alertLastGone(String line, String time) {
    return 'The last $line has already gone (~$time).';
  }

  @override
  String alertLastNoteTitle(String line) {
    return 'The last $line is coming soon';
  }

  @override
  String alertLastNoteBody(String stop, String time, String departs) {
    return 'At $stop ~$time (leaves the first stop at $departs).';
  }

  @override
  String alertLastSet(int before, String line, String time) {
    return 'We’ll notify you $before min before: the last $line passes at ~$time.';
  }

  @override
  String alertLastSetDay(int before, String line, String day, String time) {
    return 'We’ll notify you $before min before: the last $line passes $day at ~$time.';
  }

  @override
  String get alertOnMonday => 'on Monday';

  @override
  String get alertOnTuesday => 'on Tuesday';

  @override
  String get alertOnWednesday => 'on Wednesday';

  @override
  String get alertOnThursday => 'on Thursday';

  @override
  String get alertOnFriday => 'on Friday';

  @override
  String get alertOnSaturday => 'on Saturday';

  @override
  String get alertOnSunday => 'on Sunday';

  @override
  String get alertScheduleOffline =>
      'The timetable didn’t load. Try again when you’re online.';

  @override
  String get alertNoLocation =>
      'Couldn’t find your location (permission or GPS). Set the walking time by hand.';

  @override
  String alertWeeklySet(String days) {
    return 'Rule: $days at this time.';
  }

  @override
  String get alertWeeklyInexact =>
      'Without permission for exact alarms it may start a few minutes late.';

  @override
  String alertLeaveSet(String line) {
    return 'We’ll tell you when to leave for the $line.';
  }

  @override
  String alertSet(String line) {
    return 'We’ll notify you about the $line.';
  }

  @override
  String get alertPushPending =>
      'The alert is saved, but the server has not confirmed it yet. I’ll try again.';

  @override
  String get alertPushRefused =>
      'The server did not accept the alert. Try again later.';

  @override
  String get alertWalkQuestion => 'How far are you from the stop?';

  @override
  String get alertWalkExplain =>
      'Your location is used to work out your walk to the stop and when to set off, so you get there in time. Your location stays on your phone.';

  @override
  String get alertUseMyLocation => 'Use my location';

  @override
  String get alertLeaveNow => 'Leave now';

  @override
  String alertLeaveIn(int n) {
    return 'Leave in $n min';
  }

  @override
  String alertAtClock(String time) {
    return 'at $time';
  }

  @override
  String alertWalkTo(int n, String stop) {
    return '$n min walk to $stop';
  }

  @override
  String get alertTooLate => 'you probably won’t make this one';

  @override
  String alertBarNow(int n) {
    return 'now · $n′';
  }

  @override
  String alertBarWalk(int n) {
    return 'walk $n′';
  }

  @override
  String alertBarWait(int n) {
    return 'wait $n′';
  }

  @override
  String get alertBeAtStop => 'Be at the stop';

  @override
  String alertMarginBefore(int n) {
    return '$n′ early';
  }

  @override
  String get alertWalk => 'Walk';

  @override
  String get alertLeaveLateHint =>
      'If the bus runs late, we tell you to leave later: the time updates with every new position of the bus.';

  @override
  String get alertBeforeArrives => 'before it arrives';

  @override
  String alertStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'stops before',
      one: 'stop before',
    );
    return '$_temp0';
  }

  @override
  String alertTitle(String stop) {
    return 'Alert for $stop';
  }

  @override
  String alertToward(String headsign) {
    return 'to $headsign';
  }

  @override
  String get alertNearStart =>
      'Your stop is near the start of the line: we’ll notify you as soon as the bus sets off.';

  @override
  String get alertMeansNow => 'Right now that means';

  @override
  String get alertWhenAt => 'when it’s at ';

  @override
  String alertWhenAtTail(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n stops before',
      one: '1 stop before',
    );
    return ', $_temp0';
  }

  @override
  String get alertTimeUpdates =>
      'The time updates with every new position of the bus.';

  @override
  String get alertLeaveButton => 'Tell me when to leave';

  @override
  String alertNotifyMinutes(int n) {
    return 'Notify me $n min before';
  }

  @override
  String alertNotifyStops(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n stops',
      one: '1 stop',
    );
    return 'Notify me $_temp0 before';
  }

  @override
  String get alertMoreOptions => 'More options';

  @override
  String get alertOneOffExpiryNote => 'A one-off alert is valid for 2 hours.';

  @override
  String get alertModeMinutes => 'Minutes before';

  @override
  String get alertModeStops => 'Stops before';

  @override
  String get alertModeLeave => 'Leave on time';

  @override
  String get alertLiveLockScreen => 'Live on the lock screen';

  @override
  String get alertNotificationOnly => 'Notification only';

  @override
  String get alertViewMap => 'Show on map';

  @override
  String get rulePickLine => 'Choose a line';

  @override
  String get alertLiveLockScreenSub => 'Follow the bus to your stop';

  @override
  String get alertEveryBus => 'For every bus';

  @override
  String get alertEveryBusSub =>
      'Otherwise one alert, for the first bus that comes';

  @override
  String get alertLateToo => 'Also tell me if it’s late';

  @override
  String alertLateTooSub(int n) {
    return 'One alert when a bus to your stop is $n min late or more';
  }

  @override
  String get alertRepeat => 'Repeat';

  @override
  String get alertRepeatWeekdays => 'Weekdays';

  @override
  String get alertRepeatEveryDay => 'Every day';

  @override
  String get alertRepeatWeekend => 'Weekends';

  @override
  String get alertRepeatWeekdaysAction => 'Notify me on weekdays';

  @override
  String get alertRepeatEveryDayAction => 'Notify me every day';

  @override
  String get alertRepeatWeekendAction => 'Notify me every weekend';

  @override
  String get alertLastOfDay => 'For the last one of the day';

  @override
  String get alertLastOfDaySub =>
      'An alert 15 min before it passes here, from the timetable';

  @override
  String ruleEditMinutesBefore(int n) {
    return '$n′ before it arrives';
  }

  @override
  String ruleEditStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n stops before it arrives',
      one: '1 stop before it arrives',
    );
    return '$_temp0';
  }

  @override
  String get ruleEditWhenLeave => 'when to leave';

  @override
  String get ruleEditTitle => 'Rule';

  @override
  String get ruleEditNoStop => 'Save a stop first (Stops tab).';

  @override
  String get ruleEditEvery => 'Every';

  @override
  String get ruleEditFrom => 'from';

  @override
  String get ruleEditUntil => 'to';

  @override
  String get ruleEditTellMe => 'tell me';

  @override
  String get ruleEditForThe => 'for the';

  @override
  String get ruleEditAt => 'at';

  @override
  String ruleEditNotServed(String line) {
    return 'The $line doesn’t stop here (or this is its last stop).';
  }

  @override
  String ruleEditLeaveMath(int walk, int n) {
    return '$walk′ walk + 5′ early at the stop = an alert $n′ before it arrives.';
  }

  @override
  String get ruleEditEndAfterStart => 'The end must be after the start.';

  @override
  String ruleEditLateSub(int n) {
    return 'When the delay reaches $n min';
  }

  @override
  String get ruleEditEarlier => '15 min earlier';

  @override
  String get ruleEditLater => '15 min later';

  @override
  String get ruleEditPickStopFirst => 'Pick a stop first.';

  @override
  String get rulesDayMon => 'Mo';

  @override
  String get rulesDayTue => 'Tu';

  @override
  String get rulesDayWed => 'We';

  @override
  String get rulesDayThu => 'Th';

  @override
  String get rulesDayFri => 'Fr';

  @override
  String get rulesDaySat => 'Sa';

  @override
  String get rulesDaySun => 'Su';

  @override
  String get rulesMonFri => 'Mon–Fri';

  @override
  String get rulesEveryDay => 'Every day';

  @override
  String get rulesWeekend => 'Sat–Sun';

  @override
  String rulesMinutesBefore(int n) {
    return '$n′ before';
  }

  @override
  String rulesStopsBefore(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n stops before',
      one: '1 stop before',
    );
    return '$_temp0';
  }

  @override
  String get rulesAndIfLate => 'and if it’s late';

  @override
  String get rulesNewRule => 'New rule';

  @override
  String get rulesNow => 'Now';

  @override
  String get rulesNowEmpty => 'Tap the bell next to a line at your stop.';

  @override
  String rulesTrip(String line, String stop) {
    return 'Riding the $line · getting off at $stop';
  }

  @override
  String get rulesStoppedFromCard => 'Tracking stopped';

  @override
  String rulesUntil(String time) {
    return 'until $time';
  }

  @override
  String get rulesWeekly => 'Every week';

  @override
  String get rulesWeeklyEmpty =>
      'E.g. “Mon–Fri 08:00–08:40, 5′ before the 602 at your stop”.';

  @override
  String get rulesPaused => 'Paused';

  @override
  String get rulesStoppedToday => 'Stopped for today';

  @override
  String get rulesRunningNow => 'Running now';

  @override
  String rulesNext(String when, String time) {
    return 'Next: $when, $time';
  }

  @override
  String get rulesToday => 'today';

  @override
  String get rulesTomorrow => 'tomorrow';

  @override
  String rulesInDays(int n) {
    return 'in $n days';
  }

  @override
  String get rulesResume => 'Resume';

  @override
  String get rulesExactHint =>
      'Rules may start a few minutes late: Android hasn’t given us permission for exact alarms.';

  @override
  String get rulesGrant => 'Allow';

  @override
  String get followNoLocation =>
      'Location permission is needed so the app can tell when you get on.';

  @override
  String get followStopNotOnLine => 'The stop isn’t on this line.';

  @override
  String get followNotStarted =>
      'The alert didn’t start. Tap again with the app open.';

  @override
  String get followLineNotLoaded =>
      'The line didn’t load. Try again when you’re online.';

  @override
  String followReady(String line, String stop) {
    return 'All set. Get on the $line and we’ll notify you one stop before $stop, even with the app closed.';
  }

  @override
  String get followStop => 'Stop alert';

  @override
  String get followButton => 'Tell me when to get off';

  @override
  String get rideNoBus =>
      'No bus found near you. Pick it on the map and tap “Where do I get off?”.';

  @override
  String get rideAtTerminus =>
      'The bus is at its last stop: no stops after it.';

  @override
  String get rideWhere => 'Where are you getting off?';

  @override
  String get rideVibrate =>
      'Your phone will vibrate one stop before: “Get off at the next stop”.';

  @override
  String get rideVibrateAlerts =>
      'Your phone will vibrate one stop before: “Get off at the next stop”. You can also see it in Alerts.';

  @override
  String get rideOnBoard => 'You’re on board · we’ll notify you';

  @override
  String get rideNoPermission => 'No notification permission';

  @override
  String get rideGetOffAt => 'Getting off at';

  @override
  String rideAbout(String mins) {
    return 'about $mins';
  }

  @override
  String get favsAddStop => 'Add stop';

  @override
  String get favsWhereHome => 'Where’s your home?';

  @override
  String get favsPlacesSub =>
      'Places: home, work and more · they stay on your phone';

  @override
  String get favsPlaces => 'Places';

  @override
  String get favsMorning => 'Morning: home stop first';

  @override
  String get favsAfternoon => 'Afternoon: work stop first';

  @override
  String get favsEmpty => 'No saved stops yet. Tap “Add stop”.';

  @override
  String get favsStops => 'Stops';

  @override
  String get favsLines => 'Lines';

  @override
  String get favsLinesEmpty =>
      'No lines yet. Tap the star on a line to see it here.';

  @override
  String favsLastHome(String line) {
    return 'The last $line home';
  }

  @override
  String favsLastHomeBody(
    String departs,
    String from,
    String time,
    String stop,
  ) {
    return 'Leaves $from at $departs and passes $stop at ~$time. Timetable, not live.';
  }

  @override
  String get favsWillNotify => 'We’ll notify you';

  @override
  String get favsNoGpsBus => 'no buses with GPS right now';

  @override
  String favsOnRoad(int n) {
    return '$n on the road';
  }

  @override
  String get favsAllOnTime => 'all on time';

  @override
  String favsLate(int n) {
    return '$n late';
  }

  @override
  String get favsOptions => 'Options';

  @override
  String get favsIsHome => 'This is home';

  @override
  String get favsIsWork => 'This is work';

  @override
  String get favsNeither => 'Neither home nor work';

  @override
  String get favsRemove => 'Remove';

  @override
  String favsQuiet(String lines) {
    return 'No bus with GPS right now: $lines';
  }

  @override
  String favsAllLines(int n) {
    return 'All lines here ($n) ›';
  }

  @override
  String get addStopTitle => 'Which stop do you want to keep?';

  @override
  String get addStopSub =>
      'You’ll find it in your favourites, with the lines you pick.';

  @override
  String get addStopSearchHint => 'Type the stop’s name';

  @override
  String get addStopSearchHintOr => 'Or type the stop’s name';

  @override
  String get addStopNone => 'No stop found. Type its name.';

  @override
  String addStopMeters(int m) {
    return '$m m';
  }

  @override
  String get addStopWhichLines => 'Which lines do you care about here?';

  @override
  String addStopMaxLines(int n) {
    return 'Up to $n lines in total.';
  }

  @override
  String get addStopPickStop => 'Pick a stop';

  @override
  String get addStopPickLine => 'Pick at least one line';

  @override
  String linesPickerMax(int n) {
    return 'Up to $n lines across the app.';
  }

  @override
  String stopReturn(String place) {
    return '$place (return)';
  }

  @override
  String stopBellOn(String line) {
    return 'Alert for the $line: on';
  }

  @override
  String stopBellOff(String line) {
    return 'Notify me about the $line';
  }

  @override
  String stopAcross(int m) {
    return 'Opposite direction · $m m';
  }

  @override
  String get stopSave => 'Save stop';

  @override
  String get stopSaved => 'Saved stop';

  @override
  String get stopNoBus => 'No bus with GPS is coming right now.';

  @override
  String get stopYourLines => 'Your lines';

  @override
  String get stopAlsoHere => 'Also stopping here';

  @override
  String stopAllLines(int n) {
    return 'All lines · +$n ›';
  }

  @override
  String get stopMissed =>
      'Didn’t start · no bus was seen leaving the first stop';

  @override
  String stopMissedRun(String headsign, String time) {
    return '→ $headsign · the $time run';
  }

  @override
  String get stopOtherOption => 'Alternatives';

  @override
  String get stopPlanned => 'Not started yet · from the timetable';

  @override
  String get stopPlannedTimetable => 'From the timetable';

  @override
  String get stopPlannedNote =>
      'Departure time from the first stop + the ride to here at average speed. Not live.';

  @override
  String stopEstimatedFrom(String time) {
    return 'Estimated from $time · times may have changed';
  }

  @override
  String get stopBoardLive => 'Live';

  @override
  String get stopBoardEstimate => 'Estimate';

  @override
  String get stopBoardTimetable => 'Timetable';

  @override
  String get stopBoardOffline => 'Offline';

  @override
  String get stopBoardFailed => 'Not refreshed';

  @override
  String get stopBoardLoading => 'Still loading';

  @override
  String get stopBoardEmpty => 'Updated';

  @override
  String stopBoardFrom(String time) {
    return 'data from $time';
  }

  @override
  String stopFixAge(String ago) {
    return 'Position $ago ago';
  }

  @override
  String stopPlannedMore(int n) {
    return 'More (+$n)';
  }

  @override
  String stopPlannedBell(String line) {
    return 'Remind me of the $line (timetable)';
  }

  @override
  String stopPlannedNoteTitle(String line, String to) {
    return '$line → $to · from the timetable';
  }

  @override
  String stopPlannedNoteBody(String stop, int min, String time) {
    return '$stop: due in ~$min′ ($time) per the timetable · no GPS';
  }

  @override
  String stopPlannedNoteSet(String at, String line, String time) {
    return 'We’ll remind you at $at: the $line is due ~$time (timetable).';
  }

  @override
  String stopPlannedNoteNow(String line) {
    return 'The $line is due now, per the timetable.';
  }

  @override
  String stopQuiet(String lines) {
    return 'No bus nearby right now: $lines';
  }

  @override
  String get stopFixSent => 'You sent a location fix for this stop. Thank you!';

  @override
  String get stopWrongPlace => 'Wrong location?';

  @override
  String get vehicleOffline =>
      'Can’t load the bus: no connection. Trying again shortly.';

  @override
  String vehicleGone(String id) {
    return 'Bus #$id isn’t sending its position right now: it has probably finished its run.';
  }

  @override
  String vehicleSeeLine(String line) {
    return 'See the $line buses';
  }

  @override
  String vehicleAtYourStop(String stop) {
    return 'at your stop · $stop';
  }

  @override
  String vehicleAtNextStop(String stop) {
    return 'at the next stop · $stop';
  }

  @override
  String get vehicleLeaveWhen => 'Tell me when to leave';

  @override
  String get vehiclePickAlight => 'Where do you get off?';

  @override
  String get vehicleChangeAlight => 'Change stop';

  @override
  String get vehicleImIn => 'I am on it';

  @override
  String get vehicleLeaveShort => 'When to leave';

  @override
  String vehicleHereNow(String stop) {
    return 'here now · passed $stop';
  }

  @override
  String get vehicleHereStart => 'here now · at the start';

  @override
  String get vehicleOnBoard => 'You are on board';

  @override
  String get vehicleGetOff => 'You get off at';

  @override
  String vehicleStopsAt(int n, String clock) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n stops',
      one: '1 stop',
    );
    return '$_temp0 · $clock';
  }

  @override
  String vehicleSpeed(int speed) {
    return '$speed km/h';
  }

  @override
  String get vehicleLineSpeeds => 'line speeds';

  @override
  String vehicleUsually(int usual) {
    return 'usually $usual';
  }

  @override
  String vehicleFixAge(String ago) {
    return 'position $ago ago';
  }

  @override
  String vehicleEstimate(String clock) {
    return '~ estimate · last position $clock';
  }

  @override
  String vehicleId(String id) {
    return 'vehicle $id';
  }

  @override
  String vehicleTrip(String trip) {
    return 'Trip $trip';
  }

  @override
  String vehicleTripGuess(String trip) {
    return 'Probable trip $trip';
  }

  @override
  String get vehicleNextStops => 'Next stops';

  @override
  String vehicleAllNext(int n) {
    return 'All next stops ($n)';
  }

  @override
  String get vehicleUnknownTrip =>
      'We don’t know yet which trip this bus is running.';

  @override
  String vehicleYourStop(String stop) {
    return '$stop · your stop';
  }

  @override
  String get vehicleWhichStop => 'Which stop?';

  @override
  String get vehicleWhichStopSub =>
      'We’ll notify you before the bus gets there.';

  @override
  String get goHomeKickerHome => 'HEADING HOME';

  @override
  String get goHomeKickerWork => 'OFF TO WORK';

  @override
  String goHomeKickerFrom(String stop) {
    return 'FROM $stop';
  }

  @override
  String get goHomeAskHomeSub => 'An area is enough. It stays on your phone.';

  @override
  String goHomeNoneComing(String lines) {
    return 'None of $lines coming right now';
  }

  @override
  String goHomeNext(String line, String toward) {
    return 'The $line → $toward';
  }

  @override
  String goHomeWith(String line, String stop) {
    return 'Take the $line from $stop';
  }

  @override
  String get goHomeNoDirect => 'No direct bus';

  @override
  String get goHomeMyLocation => 'My location';

  @override
  String goHomePassesIn(String mins) {
    return 'comes in $mins';
  }

  @override
  String get goHomeTapForRoute => 'Tap for a route with a change or the metro.';

  @override
  String get goHomeLeaveIn => 'leave in';

  @override
  String goHomeLast(int n, String runs) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'last');
    return '$_temp0: $runs';
  }

  @override
  String goHomeRunAt(String line, String time) {
    return '$line at $time';
  }

  @override
  String get stopfixThanks => 'Thanks, we got it!';

  @override
  String get stopfixNotImmediate =>
      'The stop doesn’t move right away: every suggestion is checked against the buses\' GPS.';

  @override
  String get stopfixTapMap => 'Tap the map where the stop pole is';

  @override
  String stopfixTooFar(int m) {
    return 'More than $m m from the stop. Bring it closer.';
  }

  @override
  String get stopfixFailed => 'Not sent. Check your connection and try again.';

  @override
  String get stopfixKnown => 'The small dot is where we have it now.';

  @override
  String stopfixMoved(int m) {
    return 'Moved $m m';
  }

  @override
  String get stopfixSending => 'Sending…';

  @override
  String get stopfixSend => 'Send';

  @override
  String get stopfixStreetView => 'See the spot in Street View ›';

  @override
  String get stopfixPrivacy =>
      'The pin’s position, the stop and a random device code are sent.';

  @override
  String get menuCity => 'City';

  @override
  String get menuPlanner => 'Directions';

  @override
  String get menuLines => 'Lines';

  @override
  String get menuUpdates => 'Service updates';

  @override
  String get menuAlerts => 'Alerts';

  @override
  String get menuPlaces => 'Places';

  @override
  String get menuWidgets => 'Widgets';

  @override
  String get menuStats => 'Statistics';

  @override
  String get menuSettings => 'Settings';

  @override
  String get menuAbout => 'About';

  @override
  String get menuHowItWorks => 'How it works';

  @override
  String get menuCityBuses => 'buses';

  @override
  String get menuLinesError => 'Couldn’t load. Try again';

  @override
  String get menuLinesHint => 'Line number or name';

  @override
  String menuNotYet(String inName) {
    return 'not yet $inName';
  }

  @override
  String menuMissingTitle(String inName) {
    return 'Not yet $inName';
  }

  @override
  String get menuMissingPlanner =>
      'Directions need the city\'s timetables on our server. We do not have them for this city yet.';

  @override
  String get menuMissingUpdates =>
      'Here you will see the operator\'s announcements: strikes, line changes. We do not get them for any city yet.';

  @override
  String get menuMissingLive =>
      'The buses here send no position, so we do not know when they arrive. Alerts, widgets and statistics need that.';

  @override
  String get menuMissingMeanwhile =>
      'Meanwhile, stops and lines show the timetable.';

  @override
  String get menuChangeCity => 'Change city';

  @override
  String get menuPlaceAdd => 'Add an address or area';

  @override
  String get menuPlaceApprox => 'approximate';

  @override
  String get menuOtherPlace => 'Another place';

  @override
  String get menuPlacesNote =>
      'An area is enough. We keep no data: your places stay on your phone. With “Home” you see how to get back; with “Work”, how to get there in the morning.';

  @override
  String get menuNewPlace => 'New place';

  @override
  String get menuNewPlaceHint => 'Name, e.g. School';

  @override
  String get menuWidgetStop => '“My stop”';

  @override
  String get menuWidgetStopBody => 'The next arrivals at your favourite stop.';

  @override
  String get menuWidgetHome => '“Going home”';

  @override
  String get menuWidgetHomeBody =>
      'Today’s last buses home. It fills in when you open the app away from home.';

  @override
  String get menuLinkWrongStop => 'Stop in the wrong place? Tell us';

  @override
  String get menuLinkAbout => 'About · data · open API';

  @override
  String get menuLinkWeb => 'The map on the web';

  @override
  String get menuUnofficialNote =>
      'Unofficial app. It is not affiliated with OASA, OASTH, STASY or Hellenic Train, and does not represent any of them.';

  @override
  String menuVersion(String version) {
    return 'Version $version';
  }

  @override
  String get menuTerms => 'Terms of use';

  @override
  String get menuPrivacy => 'Privacy policy';

  @override
  String get menuLicenses => 'Open-source licences';

  @override
  String get menuDataSources =>
      'Data sources: OASA (GTFS, CC BY-NC licence, and public telematics data) · OASTH (public data, data.gov.gr) · STASY (GTFS) · Hellenic Train (railway.gov.gr). Map: OpenFreeMap, © OpenStreetMap contributors. Address search: Tachyon, © OpenStreetMap contributors. Address declarations: Hellenic Cadastre, CC BY 4.0, via OpenAddresses.';

  @override
  String get aboutFeedbackTitle => 'Feedback or a problem?';

  @override
  String get aboutFeedbackBody =>
      'What didn’t work, what did you like, what would you want it to have?';

  @override
  String get aboutFeedbackHint =>
      'e.g. at the Piraeus stop the 040 showed 3′ but came in 10′';

  @override
  String get aboutFeedbackLabel => 'Your feedback';

  @override
  String get aboutFeedbackAttach => 'Add a screenshot';

  @override
  String get aboutFeedbackImage => 'Image attached';

  @override
  String get aboutFeedbackImageRemove => 'Remove the image';

  @override
  String get aboutFeedbackImageError =>
      'The image could not be read. Try another one.';

  @override
  String get aboutFeedbackImageTooBig =>
      'The image is too large. Try another one.';

  @override
  String get aboutFeedbackSend => 'Send';

  @override
  String get aboutFeedbackSending => 'Sending…';

  @override
  String get aboutFeedbackFailed =>
      'Not sent. Check the connection and try again in a moment.';

  @override
  String get aboutFeedbackBusy =>
      'Too many messages right now. Try again in a minute.';

  @override
  String get aboutFeedbackBadImage =>
      'The image was not accepted. Remove it or try another one.';

  @override
  String get aboutFeedbackPrivacy =>
      'No name or email is sent. The city and screen, the version, the device and the app’s last requests and errors go with it, so we can find the problem. And the image, if you add one.';

  @override
  String get aboutFeedbackWhatIsSent => 'What is sent';

  @override
  String get aboutFeedbackThanks => 'Thank you, we got it!';

  @override
  String get aboutFeedbackFollowAsk => 'Want to hear the app’s news?';

  @override
  String get aboutFeedbackFollow => 'Follow @twiceuponatimes';

  @override
  String get aboutFeedbackAgain => 'Send another';

  @override
  String aboutExpiredTitle(String agency, String date) {
    return 'The $agency timetable expired on $date.';
  }

  @override
  String aboutExpiredBody(String agencyThe) {
    return '$agencyThe has not published a new GTFS timetable yet, so the app uses the latest one. Vehicle positions are live; delays and trips come from the old timetable, so they are approximate. When a new one is published, the app picks it up automatically.';
  }

  @override
  String aboutExpiredLink(String host) {
    return 'The file on $host';
  }

  @override
  String get aboutWhatsNew => 'What’s new';

  @override
  String get aboutWhatsNewLoading => 'Loading…';

  @override
  String get aboutWhatsNewFailed => 'They did not load.';

  @override
  String get aboutWhatsNewOnGitHub => 'See them on GitHub ›';

  @override
  String get aboutWhatsNewEmpty => 'No releases yet.';

  @override
  String get aboutWhatsNewAll => 'All releases ›';

  @override
  String get updateTitle => 'New version available';

  @override
  String updateVersions(String installed, String available) {
    return 'Version $installed → $available';
  }

  @override
  String get updateFallback =>
      'Fixes and improvements. See everything that changed in the store.';

  @override
  String get updateNow => 'Update';

  @override
  String get updateLater => 'Later';

  @override
  String get updateFailed =>
      'The update did not start. Open the store to try again.';

  @override
  String get updateFlexibleReady => 'The update is downloaded. Restarting…';

  @override
  String get updateCompleteFailed =>
      'The installation did not finish. Try again.';

  @override
  String aboutDate(int day, String month) {
    return '$day $month';
  }

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsWalk => 'Walk to your home stop';

  @override
  String get settingsWalkNote => 'For the “when to leave” alert.';

  @override
  String get settingsPlanView => 'Trip view';

  @override
  String get settingsPlanViewNote =>
      'The timeline puts every trip on one time axis. The button above the trips switches it too.';

  @override
  String get settingsLiveCard => 'Live on the lock screen';

  @override
  String get settingsLiveCardBody =>
      'For new alerts and trips. You can change this for each one.';

  @override
  String get settingsLineDisruptions => 'Favourite line disruptions';

  @override
  String get noticeOpenOasa => 'Read the OASA notice';

  @override
  String get noticeOpenFailed => 'Could not open the notice. Try again.';

  @override
  String get settingsLineDisruptionsBody =>
      'For OASA notices, we send your starred Athens bus and trolley line IDs and your iPhone push token to push.staseis.gr.';

  @override
  String get settingsLineDisruptionsNoLines =>
      'Star an Athens bus or trolley line to receive its notices.';

  @override
  String settingsLineDisruptionsLimited(int limit) {
    return 'Notices cover only the first $limit starred Athens bus and trolley lines, sorted by line code.';
  }

  @override
  String get settingsLineDisruptionsPending =>
      'Subscription pending. We’ll retry when you reconnect or reopen the app.';

  @override
  String get settingsLineDisruptionsRejected =>
      'Couldn’t update your notices. Any previous subscription may still be active. Change your starred lines to retry.';

  @override
  String get settingsLineDisruptionsPermission =>
      'Allow notifications in iPhone Settings to subscribe.';

  @override
  String get settingsLineDisruptionsRemoving =>
      'Unsubscribe pending. We’ll retry when you reconnect or reopen the app.';

  @override
  String get settingsLastBus => 'Last bus home';

  @override
  String get settingsLastBusBody =>
      'Every evening at 21:00 you get a reminder with the last bus from your “Home” stop.';

  @override
  String get settingsMapHelp => 'How to read the map';

  @override
  String get settingsMapHelpBody =>
      'Colours, symbols, where the times come from';

  @override
  String get settingsDeleteAll => 'Delete all data';

  @override
  String get settingsDeleteAllBody =>
      'Favourites, places, alerts, settings. The app starts over.';

  @override
  String get settingsDeleteAllTitle => 'Delete all data?';

  @override
  String get settingsDeleteAllWarning =>
      'Your favourites, places, alerts and settings will be deleted from this phone. This can’t be undone.';

  @override
  String get welcomeHomeTitle => 'Welcome to Staseis';

  @override
  String get welcomeHomeBody =>
      'Every bus, metro and tram live on the map. Tap a stop for arrivals and save your favourites.';

  @override
  String get welcomeStopTitle => 'Stops and favourites';

  @override
  String get welcomeStopBody =>
      'Tap a stop to see what’s coming and in how many minutes. Tap the star to keep it in your favourites.';

  @override
  String get welcomeAlertTitle => 'Tell me when to leave';

  @override
  String get welcomeAlertBody =>
      'Tap the bell next to a bus and we’ll notify you just before it arrives. Or set up an alert for every morning.';

  @override
  String get welcomePlanTitle => 'Routes & alerts';

  @override
  String get welcomePlanBody =>
      'Plan trips with live times and tap the bell on a stop to know when to leave.';

  @override
  String get welcomeSkip => 'Skip';

  @override
  String get welcomeNotNow => 'Not now';

  @override
  String get welcomeStart => 'Get started';

  @override
  String get welcomePermissionsTitle => 'Two permissions';

  @override
  String get welcomePermissionsBody =>
      'Both are optional. You can change them any time in your phone’s settings.';

  @override
  String get welcomePrivacyTitle => 'No account, ads or tracking';

  @override
  String get welcomePrivacyBody =>
      'Your location, home and work stay on your phone.';

  @override
  String get welcomeLocationTitle => 'Location';

  @override
  String get welcomeLocationBody =>
      'For the stops near you and walking times. Your location stays on your phone.';

  @override
  String get welcomeNotificationsTitle => 'Notifications';

  @override
  String get welcomeNotificationsBody =>
      'So we can tell you when to leave and when your bus is coming. If you enable OASA notices on iPhone, we send your favourite line IDs to the push server.';

  @override
  String get welcomeGranted => 'Allowed';

  @override
  String get welcomeDenied => 'Not allowed · try again';

  @override
  String get welcomeAllow => 'Allow';

  @override
  String statsDayName(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'mon': 'Monday',
      'tue': 'Tuesday',
      'wed': 'Wednesday',
      'thu': 'Thursday',
      'fri': 'Friday',
      'sat': 'Saturday',
      'other': 'Sunday',
    });
    return '$_temp0';
  }

  @override
  String statsMonthName(String month) {
    String _temp0 = intl.Intl.selectLogic(month, {
      'jan': 'January',
      'feb': 'February',
      'mar': 'March',
      'apr': 'April',
      'may': 'May',
      'jun': 'June',
      'jul': 'July',
      'aug': 'August',
      'sep': 'September',
      'oct': 'October',
      'nov': 'November',
      'other': 'December',
    });
    return '$_temp0';
  }

  @override
  String statsDate(String weekday, int day, String month) {
    return '$weekday $day $month';
  }

  @override
  String get statsTitle => 'Network statistics';

  @override
  String get statsTabYesterday => 'Yesterday';

  @override
  String get statsTabTrends => 'Trends';

  @override
  String get statsLongError => 'Couldn’t load the previous days.';

  @override
  String get statsNeedDays => 'At least 2 full days are needed.';

  @override
  String statsLastDays(int count) {
    return 'The last $count full days';
  }

  @override
  String get statsSpeedByHour => 'Average speed by hour';

  @override
  String get statsSpeedNote =>
      'The bar: from the slowest to the fastest day. The dot: all days together.';

  @override
  String get statsWeekdaysWeekends => 'Weekdays and weekends';

  @override
  String statsKmhWeekdays(int count) {
    return 'km/h weekdays ($count)';
  }

  @override
  String statsKmhWeekends(int count) {
    return 'km/h weekends ($count)';
  }

  @override
  String get statsBusesByHour => 'Buses by hour';

  @override
  String get statsLegendWeekday => 'weekday';

  @override
  String get statsLegendWeekend => 'weekend';

  @override
  String statsChanged(String date) {
    return 'Lines that changed ($date)';
  }

  @override
  String statsComparedWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Compared with the $count previous weekdays.',
      one: 'Compared with the previous weekday.',
    );
    return '$_temp0';
  }

  @override
  String statsComparedWeekends(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Compared with the $count previous weekend days.',
      one: 'Compared with the previous weekend day.',
    );
    return '$_temp0';
  }

  @override
  String get statsLongSource =>
      'Full days only (no gaps in the records). Source: bus positions recorded by our server.';

  @override
  String get statsAccuracyTitle => 'Arrival time accuracy';

  @override
  String statsAccuracyRead(String from, String to, int measured, int stops) {
    final intl.NumberFormat measuredNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String measuredString = measuredNumberFormat.format(measured);

    return '$from–$to: $measuredString predictions at $stops stops, with the bus up to 20′ away.';
  }

  @override
  String get statsAccuracyColIn => 'Due in';

  @override
  String get statsAccuracyColUsually => 'Typically';

  @override
  String get statsAccuracyColWithin => 'Within 2′';

  @override
  String get statsAccuracyUpTo5 => 'up to 5′';

  @override
  String statsAccuracySaid(String range, String error, int pct) {
    return 'Bus due in $range: we are typically off by $error, $pct% within 2 minutes';
  }

  @override
  String statsAccuracyNote(int pct) {
    return 'The arrival time the map shows, against the time the bus passed the stop (GPS). “Typically”: half of the predictions are off by less. Beyond 20′ the prediction is rougher, because the bus often has not started yet. In $pct% of predictions we did not see the bus pass (usually a GPS gap), and those are not counted. Updated every week.';
  }

  @override
  String get statsWorst => 'Worst lines';

  @override
  String statsDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get statsMissedTitle => 'Trips that didn’t run';

  @override
  String get statsNoLines => 'No line with enough trips.';

  @override
  String statsMissedOf(int missed, int measured) {
    return '$missed of $measured didn’t run';
  }

  @override
  String statsExpiredDays(int expired, int count) {
    return '$expired of the $count days were measured against an old timetable: some “missed” trips may no longer exist.';
  }

  @override
  String get statsSlowest => 'Slowest';

  @override
  String statsKmh(String speed) {
    return '$speed km/h';
  }

  @override
  String statsHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String get statsNoDelayNote =>
      'Delays per trip aren’t recorded yet, so this counts missed trips and speed.';

  @override
  String get statsStartDelayTitle => 'Start delay';

  @override
  String statsStartDelayRow(String mean, int p90) {
    return 'mean $mean′ · 9 in 10 under $p90′';
  }

  @override
  String statsStartDelayRuns(int count) {
    return '$count runs';
  }

  @override
  String get statsStartDelayNone => 'No line has enough measured runs yet.';

  @override
  String statsStartDelayNote(int min) {
    return 'Minutes the bus left its first stop after the time in the daily schedule (minus: earlier). Only runs we saw start count, and only lines with at least $min runs.';
  }

  @override
  String statsTrend(String speed, String usual) {
    return '$speed km/h (usually $usual)';
  }

  @override
  String get statsDayError => 'Couldn’t load the statistics.';

  @override
  String get statsBuses => 'buses';

  @override
  String get statsLines => 'lines';

  @override
  String get statsAvgKmh => 'avg km/h';

  @override
  String get statsSlowLines => 'Slowest lines';

  @override
  String get statsFastLines => 'Fastest lines';

  @override
  String get statsDaySource =>
      'Source: bus positions recorded by our server. Updated once a day.';

  @override
  String get statsTrips => 'Trips';

  @override
  String statsTripsShare(int percent) {
    return '$percent% of trips ran';
  }

  @override
  String statsRunOf(int run, int measured) {
    return '$run of $measured';
  }

  @override
  String statsExpired(String date) {
    return 'Compared with the timetable of $date, because no newer one has been published. Some missing trips may no longer exist.';
  }

  @override
  String statsPlanDaily(String agencyOf) {
    return 'Compared with the daily timetable $agencyOf.';
  }

  @override
  String get statsCitybusPlan =>
      'Trips count against the citybus.gr timetable. A bus without a run code matches a run about 3 times in 4, so some runs that happened count as unseen.';

  @override
  String statsExpiredMixed(int count, String gtfs) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'For $_temp0 without a daily timetable, the comparison uses the expired official timetable (GTFS), from version $gtfs.';
  }

  @override
  String statsUnseen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines with no trips',
      one: '1 line with no trips',
    );
    return '$_temp0';
  }

  @override
  String statsKmHours(int km, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$km km · $_temp0';
  }

  @override
  String widgetsLive(String time) {
    return 'live: $time';
  }

  @override
  String widgetsLate(int minutes) {
    return '$minutes′ late';
  }

  @override
  String widgetsEarly(int minutes) {
    return '$minutes′ early';
  }

  @override
  String get widgetsFromTimetable => 'scheduled';

  @override
  String get widgetsEstimate => 'estimate';

  @override
  String widgetsStopsAway(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops away',
      one: '1 stop away',
    );
    return '$_temp0';
  }

  @override
  String widgetsThen(String times) {
    return 'then $times';
  }

  @override
  String widgetsReturn(String headsign) {
    return '$headsign (return)';
  }

  @override
  String get widgetsOffline => 'Offline';

  @override
  String widgetsLastData(String when) {
    return 'data from $when';
  }

  @override
  String get widgetsLiveNote => 'Live';

  @override
  String widgetsUpdatedAt(String time) {
    return 'Last updated $time';
  }

  @override
  String widgetsLineTooltip(String line) {
    return 'Line $line';
  }

  @override
  String get lineRemoveMine => 'Remove from my lines';

  @override
  String get lineAddMine => 'Add to my lines';

  @override
  String get lineMaxMine => 'Up to 5 lines. Remove one of your lines first.';

  @override
  String get lineNow => 'Now';

  @override
  String get lineTimetable => 'Timetable';

  @override
  String get lineAll => 'All';

  @override
  String get lineStopsLink => 'stops';

  @override
  String get lineStopsTitle => 'Stops';

  @override
  String get lineScheduleError => 'Couldn’t load the timetable.';

  @override
  String get lineScheduleMissing => 'The timetable isn’t available yet.';

  @override
  String get lineNoRunsToday => 'No trips today.';

  @override
  String lineExpired(String agency) {
    return '$agency’s timetable has expired: these are the old one’s times for the same day of the week.';
  }

  @override
  String lineRunsToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trips today',
      one: '1 trip today',
    );
    return '$_temp0';
  }

  @override
  String lineRanSoFar(int seen, int known) {
    return '$seen of $known ran so far';
  }

  @override
  String lineSourceDaily(String agency) {
    return '$agency’s timetable for today, departure times from the first stop.';
  }

  @override
  String lineSource(String agency) {
    return '$agency timetable, departure times from the first stop. Struck through: no bus was seen.';
  }

  @override
  String get lineNoGps => 'No buses with GPS right now.';

  @override
  String get lineEnRoute => 'en route';

  @override
  String lineNextStop(String stop) {
    return 'next: $stop';
  }

  @override
  String get lineStopsAndBuses => 'Stops and buses now';

  @override
  String lineFirstStop(String stop) {
    return '$stop · start';
  }

  @override
  String lineLastStop(String stop) {
    return '$stop · end';
  }

  @override
  String lineYourStop(String stop) {
    return '$stop · your stop';
  }

  @override
  String lineNearYou(String stop) {
    return '$stop · near you';
  }

  @override
  String lineBehind(int n) {
    return '$n′ behind the next';
  }

  @override
  String lineGapBig(int n) {
    return '$n′ gap to the next';
  }

  @override
  String get lineBunchedNext => 'almost with the next';

  @override
  String get lineFoldOpen => 'open';

  @override
  String lineStarts(int n) {
    return '$n starts · tap one for its route';
  }

  @override
  String lineFromRoute(String name) {
    return 'From $name';
  }

  @override
  String lineRouteStops(int n) {
    return '$n stops';
  }

  @override
  String linePickRoute(int n) {
    return 'Pick a route ($n)';
  }

  @override
  String get lineAllRoutes => 'All routes';

  @override
  String lineVia(String name, String via) {
    return '$name · via $via';
  }

  @override
  String get lineOtherStart => 'On another branch of the line';

  @override
  String get lineLoading => 'Loading…';

  @override
  String get lineNoneOnWay => 'None on the way now';

  @override
  String lineAlertTooltip(String line, String stop) {
    return 'Alert for $line at $stop';
  }

  @override
  String get lineWalkDirections => 'Walking directions to the stop';

  @override
  String get serviceHitChannelName => 'Bus approaching';

  @override
  String get serviceHitChannelDescription =>
      'A notification when your bus nears your stop';

  @override
  String get serviceLiveChannelName => 'Live bus progress';

  @override
  String get serviceLiveChannelDescription => 'Your bus’s progress to the stop';

  @override
  String get serviceExactAlarmTitle => 'Start exactly on time?';

  @override
  String get serviceExactAlarmBody =>
      'Android needs the “Alarms & reminders” permission for this. Settings will open: turn the switch on and come back. Without it, the rule still starts, but maybe a few minutes late.';

  @override
  String get serviceExactAlarmLater => 'Not now';

  @override
  String get serviceExactAlarmOpenSettings => 'Open settings';

  @override
  String get serviceRunningTitle => 'Staseis · live';

  @override
  String get serviceRunningText => 'Your alerts are on';

  @override
  String get serviceRuleStartsTitle => 'Your rule is starting';

  @override
  String get serviceRuleStartsBody => 'Open the app for live alerts.';

  @override
  String get serviceNudgeTitleFriday => 'Friday night · the last one home';

  @override
  String get serviceNudgeTitleSaturday => 'Saturday night · the last one home';

  @override
  String serviceNudgeBody(String line, String stop) {
    return 'See when the last $line to $stop leaves and set an alert.';
  }

  @override
  String serviceNudgeLastRun(String line, String time, String from) {
    return 'The last $line leaves $from at $time. Want an alert?';
  }

  @override
  String serviceBoardedTitle(String line) {
    return 'You’re on the $line';
  }

  @override
  String serviceOneStopBefore(String stop) {
    return 'We’ll notify you one stop before $stop.';
  }

  @override
  String serviceTripTitle(String line) {
    return 'Trip on the $line';
  }

  @override
  String serviceTripText(String stop) {
    return 'Once you board, we’ll notify you one stop before $stop.';
  }

  @override
  String get serviceIdleText => 'We’ll notify you when the bus gets close.';

  @override
  String get serviceNoBusYet => 'No bus with GPS in sight yet.';

  @override
  String serviceArrivingNow(String line, String stop) {
    return '$line now · $stop';
  }

  @override
  String serviceArrivingIn(String line, String stop, String eta) {
    return '$line in $eta · $stop';
  }

  @override
  String serviceArrivesAt(String time) {
    return 'arrives $time';
  }

  @override
  String get serviceNextStop => 'next stop';

  @override
  String get serviceOfflineEstimate => 'no signal, estimate';

  @override
  String get serviceOffline => 'no signal';

  @override
  String get serviceLiveStale => 'Not updating · open Staseis';

  @override
  String get serviceStop => 'Stop alert';

  @override
  String get homeWidgetMyStop => 'My stop';

  @override
  String homeWidgetNoBus(String place) {
    return '$place · no buses with GPS';
  }

  @override
  String ruleHitDelay(int min) {
    return '$min min late';
  }

  @override
  String ruleHitIn(int min) {
    return 'in ~$min min';
  }

  @override
  String ruleHitNextStop(String line, String stop, String late) {
    return 'The $line is coming: next stop $stop$late.';
  }

  @override
  String ruleHitArrives(String line, String stop, String late, String eta) {
    return 'The $line reaches $stop$late$eta.';
  }

  @override
  String ruleHitStopsAway(
    String line,
    String stops,
    String stop,
    String late,
    String eta,
  ) {
    return 'The $line is $stops away from $stop$late$eta.';
  }

  @override
  String ruleHitLateTitle(String line, int min) {
    return '$line is running $min min late';
  }

  @override
  String ruleHitLateBody(String stop, String eta, String stops) {
    return 'For $stop$eta$stops.';
  }

  @override
  String ruleHitLateEta(int min) {
    return 'arrives in ~$min min';
  }

  @override
  String ruleHitLeaveTitle(String line) {
    return 'Leave now for the $line';
  }

  @override
  String ruleHitLeaveBody(String stop, String eta) {
    return 'To be at $stop before it arrives$eta.';
  }

  @override
  String get ruleHitRideTitle => 'Get off at the next stop';

  @override
  String ruleHitRideBody(String stop) {
    return 'Next stop: $stop.';
  }

  @override
  String get cityAthensName => 'Athens';

  @override
  String get cityAthensAgency => 'OASA';

  @override
  String get cityAthensAgencyOf => 'of OASA';

  @override
  String get cityAthensAgencyThe => 'OASA';

  @override
  String get cityAthensIn => 'in Athens';

  @override
  String get cityThessalonikiName => 'Thessaloniki';

  @override
  String get cityThessalonikiAgency => 'OSETH';

  @override
  String get cityThessalonikiAgencyOf => 'of OSETH';

  @override
  String get cityThessalonikiAgencyThe => 'OSETH';

  @override
  String get cityThessalonikiIn => 'in Thessaloniki';

  @override
  String get cityCitybusAgency => 'KTEL';

  @override
  String get cityCitybusAgencyOf => 'of KTEL';

  @override
  String get cityCitybusAgencyThe => 'KTEL';

  @override
  String cityCitybusIn(String name) {
    return 'in $name';
  }

  @override
  String get serviceTagPartial => 'few live';

  @override
  String get serviceTagTimetable => 'timetable only';

  @override
  String get serviceTagGaps => 'incomplete timetable';

  @override
  String serviceNoteTimetable(String inName) {
    return '$inName the buses send no position. You see only the timetable\'s times.';
  }

  @override
  String serviceNotePartial(String inName) {
    return '$inName only some buses send their position. The other times are from the timetable.';
  }

  @override
  String serviceNoteGaps(String inName) {
    return '$inName citybus.gr\'s timetable is incomplete. Some trips may be missing.';
  }

  @override
  String get menuCityFind => 'Find a city…';

  @override
  String get menuCityNone => 'No city.';

  @override
  String get menuCityOthers => 'Other cities (city buses)';

  @override
  String mapInCityGo(String name) {
    return 'Your location is $name.';
  }

  @override
  String get mapInCityOpen => 'Open';

  @override
  String get coreKindBusStop => 'bus stop';

  @override
  String get coreKindMetro => 'metro station';

  @override
  String get coreKindTram => 'tram stop';

  @override
  String get coreKindRail => 'suburban rail station';

  @override
  String get coreLastRunOnMonday => 'on Monday';

  @override
  String get coreLastRunOnTuesday => 'on Tuesday';

  @override
  String get coreLastRunOnWednesday => 'on Wednesday';

  @override
  String get coreLastRunOnThursday => 'on Thursday';

  @override
  String get coreLastRunOnFriday => 'on Friday';

  @override
  String get coreLastRunOnSaturday => 'on Saturday';

  @override
  String get coreLastRunOnSunday => 'on Sunday';

  @override
  String get coreNearestMetro => 'Nearest metro station';

  @override
  String coreToward(String names) {
    return 'to $names';
  }

  @override
  String coreDistanceM(int m) {
    return '$m m';
  }

  @override
  String coreDistanceKm(String km) {
    return '$km km';
  }

  @override
  String get compassN => 'N';

  @override
  String get compassNE => 'NE';

  @override
  String get compassE => 'E';

  @override
  String get compassSE => 'SE';

  @override
  String get compassS => 'S';

  @override
  String get compassSW => 'SW';

  @override
  String get compassW => 'W';

  @override
  String get compassNW => 'NW';

  @override
  String mapStopTowards(String dest) {
    return 'towards $dest';
  }

  @override
  String get mapNorthUp => 'North up';

  @override
  String get mapCompassOn => 'Turn the map with the compass';

  @override
  String get mapCompassOff => 'Stop the compass';

  @override
  String get mapAutoFrameOn => 'Auto-zoom: on — tap to turn off';

  @override
  String get mapAutoFrameOff => 'Auto-zoom: off — tap to turn on';

  @override
  String lineStopsCount(int n) {
    return 'Stops · $n';
  }

  @override
  String get lineStopsAll => 'Show all';

  @override
  String get lineStopsFewer => 'Fewer';

  @override
  String lineStopsFolded(int n) {
    return '$n stops';
  }

  @override
  String lineBusesOn(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n buses',
      one: '1 bus',
    );
    return '$_temp0';
  }

  @override
  String get lineStats => 'Statistics';

  @override
  String get qualitySectionTitle => 'Line quality';

  @override
  String get qualityYesterday => 'Yesterday';

  @override
  String get qualityDayBefore => 'Day before';

  @override
  String get qualityWait => 'wait';

  @override
  String qualityUsual(String min) {
    return '(usually $min)';
  }

  @override
  String qualityOnTime(String n) {
    return '$n in 10 runs on time';
  }

  @override
  String get plannerTimed => 'Next trips';

  @override
  String get plannerNoTimes => 'Lines nearby, no times';

  @override
  String get plannerTimedLoading => 'Finding timed trips…';

  @override
  String get plannerTimedBusy => 'The planner is busy, trying again…';

  @override
  String get plannerLeaveNow => 'Leave now';

  @override
  String plannerLeaveIn(int min) {
    return 'Leave in $min′';
  }

  @override
  String plannerFromStop(String stop) {
    return 'from $stop';
  }

  @override
  String get plannerChangeEasy => 'easy change';

  @override
  String get plannerChangeTight => 'tight change';

  @override
  String get plannerTight => 'Tight';

  @override
  String get plannerTightMissed => 'Tight: you may miss the connection';

  @override
  String get plannerOnTime => 'You can make it';

  @override
  String plannerOnTimeChange(int min) {
    return 'You can make it · $min′ before the change';
  }

  @override
  String plannerAlternative(String depart, String arrive, int mins) {
    return 'More comfortable option: $depart → $arrive · $mins′';
  }

  @override
  String get plannerAlternativeSame => 'same duration';

  @override
  String get plannerSeeAlternative => 'See it';

  @override
  String get plannerTightLeaveNow => 'Tight: leave now';

  @override
  String plannerTightLeaveIn(int min) {
    return 'Tight: $min′ to leave';
  }

  @override
  String get plannerTightChangeNow => 'Tight: change with no wait';

  @override
  String plannerTightChangeIn(int min) {
    return 'Tight: change with $min′ wait';
  }

  @override
  String plannerChangeEasyAt(String stop) {
    return 'change at $stop, easy';
  }

  @override
  String plannerChangeTightAt(String stop) {
    return 'change at $stop, tight';
  }

  @override
  String get plannerScheduled => 'timetable';

  @override
  String get plannerLiveDeparture => 'live';

  @override
  String get plannerLikelyMissed => 'Likely missed';

  @override
  String get plannerMissedDeparture => 'likely missed · estimated time';

  @override
  String get plannerAsTimeline => 'Timeline';

  @override
  String get plannerAsList => 'List';

  @override
  String get plannerTapBar => 'Tap a bar to pick it.';

  @override
  String plannerGoAt(String clock) {
    return 'Leave $clock';
  }

  @override
  String get plannerSteps => 'Steps';

  @override
  String plannerChanges(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String plannerWalkM(int m) {
    return '$m m on foot';
  }

  @override
  String get routeTimedNote => 'Times from the timetable, not live.';

  @override
  String get routeShowOnMap => 'Show the trip on the map';

  @override
  String get routeStepOnMap => 'Open on map';

  @override
  String get routeShareTelegram => 'Send it to Telegram';

  @override
  String get routeTelegramNote => 'The route and its departure time.';

  @override
  String routeTelegramOpened(String time) {
    return 'Telegram opened · Start at $time';
  }

  @override
  String get routeStartReminder => 'Tell me when to start';

  @override
  String get routeStartReminderNote => 'A reminder when it is time.';

  @override
  String routeStartReminderArmed(String time) {
    return 'I\'ll tell you at $time.';
  }

  @override
  String routeStartReminderSoon(String time, int mins) {
    return 'I\'ll tell you at $time (in $mins′).';
  }

  @override
  String get routeStartReminderFailed => 'Couldn’t set the start reminder.';

  @override
  String get routeTelegramFailed => 'Couldn’t open Telegram.';

  @override
  String get routeStartReminderNow => 'Time to start!';

  @override
  String routeStartReminderBody(String from, String to, String time) {
    return '$from → $to · Start at $time';
  }

  @override
  String get stopNextArrivals => 'Next arrivals';

  @override
  String get stopCardLink => 'Stop card ›';

  @override
  String get stopPollNote => 'Updates every 30 s';

  @override
  String routeShareHeader(String from, String to) {
    return 'Route: $from → $to';
  }

  @override
  String routeShareRide(String line, String toward, String from, String to) {
    return '$line toward $toward: $from → $to';
  }

  @override
  String routeStopWait(int wait) {
    return 'Wait at the stop ~$wait′';
  }

  @override
  String get netDown => 'No network · updates when it is back';

  @override
  String netDownData(String when) {
    return 'Offline · data $when';
  }

  @override
  String netDownAgo(String ago) {
    return '$ago ago';
  }

  @override
  String netYesterday(String clock) {
    return 'yesterday $clock';
  }

  @override
  String get netBack => 'Connected · updating…';

  @override
  String get settingsOfflineMap => 'Map without a network';

  @override
  String settingsOfflineMapSize(int mb) {
    return '$mb MB on the phone · updated on Wi-Fi only';
  }

  @override
  String get settingsOfflineMapWait =>
      'Downloads the next time you are on Wi-Fi (about 40 MB)';

  @override
  String widgetsLastUpdate(String time) {
    return 'last update: $time';
  }

  @override
  String get qualityDetailLabel => 'Quality details';

  @override
  String get qualityLevelNormal => 'normal';

  @override
  String get qualityLevelWorse => 'a little worse than usual';

  @override
  String get qualityLevelMuchWorse => 'much worse than usual';

  @override
  String get qualityLoading => 'Loading…';

  @override
  String get qualityNoData => 'no data';

  @override
  String get qualityWeekdays => 'Su|Mo|Tu|We|Th|Fr|Sa';

  @override
  String get qualityWaitTitle => 'Average wait at the stop, last 7 days';

  @override
  String get qualityWaitNote =>
      'Dashed: the wait if the buses came evenly spaced (half the headway).';

  @override
  String qualityWaitPasses(
    String word,
    String n,
    String window,
    String mean,
    String off,
  ) {
    return '$word: $n passes$window, every ~$mean′ on average$off.';
  }

  @override
  String qualityOffHeadway(String k) {
    return '· $k in 10 came with another or after a long gap';
  }

  @override
  String qualityOtpHead(String word, String measured) {
    return '$word, departure from the start ($measured runs)';
  }

  @override
  String qualityKeyEarly(String n) {
    return 'early $n';
  }

  @override
  String qualityKeyOnTime(String n) {
    return 'on time $n';
  }

  @override
  String qualityKeyLate(String n) {
    return 'late $n';
  }

  @override
  String get qualityOtpTitle => 'On time, last 7 days';

  @override
  String qualityOtpNote(String window) {
    return '“On time”: $window against the timetable. A run that leaves earlier counts as off, because a rider who comes on time misses it. Dashed: 80%.';
  }

  @override
  String qualityWindowEarly(String early, String late) {
    return 'from $early′ early to $late′ late';
  }

  @override
  String qualityWindowOnTime(String late) {
    return 'from on time to $late′ late';
  }

  @override
  String get helpLevelBus =>
      'A vehicle of the line you opened or of one of your lines: it has the line’s colour. The ring round it compares it with the usual service at this hour: green is normal, yellow a little worse, red much worse, grey unknown. On a frequent line it shows the gap to the vehicle ahead; on a sparse one, the delay.';

  @override
  String get levelLegendTitle => 'Compared with the usual';

  @override
  String get levelLegendNormal => 'normal';

  @override
  String get levelLegendWorse => 'a little worse';

  @override
  String get levelLegendMuchWorse => 'much worse';

  @override
  String get levelLegendUnknown => 'unknown';

  @override
  String get helpSlowRoute =>
      'Yellow glow on the route: traffic slower than usual; red: much slower. Tap it to see the speeds.';

  @override
  String levelGap(int min) {
    return '$min′ after';
  }

  @override
  String get levelBunched => 'bunched';

  @override
  String get levelOnTime => 'on time';

  @override
  String levelLate(int min) {
    return '+$min′';
  }

  @override
  String levelEarly(int min) {
    return '$min′ early';
  }

  @override
  String get levelSlower => 'slower';

  @override
  String get levelMuchSlower => 'much slower';

  @override
  String levelSegmentSpeed(String how, int speed, int usual) {
    return '$how: $speed km/h, usually $usual';
  }

  @override
  String levelSegmentSpeedNoUsual(String how, int speed) {
    return '$how: $speed km/h';
  }

  @override
  String levelHeldNote(String age) {
    return 'Updating · levels from $age ago';
  }

  @override
  String get routeFollowTrip => 'Follow the trip';

  @override
  String get routeFollowTripNote => 'Step by step on the map · also offline';

  @override
  String get routeWalkMaps => 'Google Maps';

  @override
  String get routeWalkMapsTip => 'Walking directions in Google Maps';

  @override
  String routeWalkDist(int m) {
    return '~$m m';
  }

  @override
  String tripStepOf(int n, int total) {
    return 'Step $n of $total';
  }

  @override
  String tripSuburbanLine(String name) {
    return 'suburban rail $name';
  }

  @override
  String tripWaitFor(String line) {
    return 'Wait for the $line';
  }

  @override
  String tripRideOn(String line) {
    return 'On the $line';
  }

  @override
  String get tripReplan => 'Find a new route';

  @override
  String get tripReroute => 'New route from here';

  @override
  String get tripRerouteSearching => 'Off route · searching for a new route…';

  @override
  String get tripRerouteReady => 'New route from your location';

  @override
  String get tripRerouteUndo => 'Undo';

  @override
  String get tripRerouteFailed => 'Could not find a new route';

  @override
  String get tripRerouteOffline =>
      'Rerouting needs a connection and a location';

  @override
  String get tripRerouteFromHere => 'My location';

  @override
  String tripMissed(String line) {
    return 'Missed it · wait for the next $line';
  }

  @override
  String get tripArrived => 'You\'re there!';

  @override
  String tripFrom(String stop, String clock) {
    return 'from $stop · $clock';
  }

  @override
  String tripThenLine(String line, String clock) {
    return 'then the $line at $clock';
  }

  @override
  String tripOffAt(String clock) {
    return 'off at $clock';
  }

  @override
  String tripNext(String what) {
    return 'Next: $what';
  }

  @override
  String get tripNow => 'now';

  @override
  String get tripAllSteps => 'All steps';

  @override
  String get tripMore => 'More';

  @override
  String get tripStopBtn => 'Stop';

  @override
  String get tripStopped => 'Trip stopped';

  @override
  String get tripWalkMaps => 'Directions in Google Maps';

  @override
  String get tripFitTrip => 'Whole trip on the map';

  @override
  String get stationExits => 'Station exits';

  @override
  String stationExitsAll(int n) {
    return 'Show all ($n)';
  }

  @override
  String get stationExitsFewer => 'Show fewer';

  @override
  String get stationExitElevator => 'Elevator';

  @override
  String routeExitVia(String name) {
    return 'Exit: $name';
  }

  @override
  String routeEntryVia(String name) {
    return 'Entrance: $name';
  }

  @override
  String get tripCardWalkStop => 'Walk to the stop';

  @override
  String get tripCardEntry => 'Down to the platform';

  @override
  String get tripCardExit => 'Out of the station';

  @override
  String tripCardChange(String line) {
    return 'Change to $line';
  }

  @override
  String tripCardBusIn(String line, String min) {
    return 'the $line in $min';
  }

  @override
  String tripCardRide(String line, String to) {
    return 'On the $line → $to';
  }

  @override
  String tripCardGetOff(String stop) {
    return 'Get off at $stop';
  }

  @override
  String tripCardToward(String to) {
    return 'to $to';
  }

  @override
  String tripCardMissedNext(String line, String min) {
    return 'Missed it · next $line in $min';
  }

  @override
  String tripCardMissed(String line) {
    return 'Missed the $line';
  }

  @override
  String get tripMomentLeave => 'Leave now';

  @override
  String tripMomentBus(String line) {
    return 'The $line is coming';
  }

  @override
  String get tripMomentOff => 'Get off at the next stop';

  @override
  String get tripMomentTransfer => 'Change';

  @override
  String get tripMomentMissed => 'You missed it';

  @override
  String get tripServiceTitle => 'Following your trip';

  @override
  String get plannerEstShort => 'est.';

  @override
  String plannerRailWalk(int walk) {
    return '$walk′ walk in total · a train every 15–60′ (timetable, not live)';
  }

  @override
  String plannerRailWait(int wait) {
    return 'Suburban rail estimated, ~$wait′ wait; live trains at the station.';
  }

  @override
  String get routeSearchingTrain => 'Looking for the train…';

  @override
  String routeTrainLive(String eta, String clock) {
    return 'Your train in $eta ($clock)';
  }

  @override
  String get routeTrainTooEarly =>
      'The train leaves before you reach the platform';

  @override
  String routeTrainCancelled(String clock) {
    return 'The $clock train is cancelled';
  }

  @override
  String routeTrainNotOnBoard(String clock) {
    return 'Your planned train ($clock) is not on the board';
  }

  @override
  String routeStasyNext(String eta, String clock) {
    return 'Next one in ~$eta ($clock)';
  }

  @override
  String vehicleSeeStop(String stop) {
    return 'Open stop $stop';
  }

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System';

  @override
  String get settingsGroupLook => 'Appearance and language';

  @override
  String get settingsGroupTrips => 'Getting around';

  @override
  String get settingsGroupMap => 'Map';

  @override
  String get settingsGroupAlerts => 'Notifications';

  @override
  String get settingsGroupData => 'Data';

  @override
  String get languageGreek => 'Ελληνικά';

  @override
  String get languageEnglish => 'English';

  @override
  String get alertIosPushNote =>
      'On iPhone it comes as a notification and shows on the lock screen, also with the app closed.';

  @override
  String get stationTripTitle => 'For your trip';

  @override
  String stationTripLine(String line) {
    return 'For your trip: $line';
  }

  @override
  String stationTripLineToward(String line, String toward) {
    return 'For your trip: $line to $toward';
  }

  @override
  String stationTripGate(String name) {
    return 'Entrance/exit: $name';
  }

  @override
  String get stationTripShowAll => 'Show the whole station (exits & stops)';

  @override
  String get stationTripShowLess => 'Only what your trip needs';

  @override
  String get tripPrevStep => 'Preview previous';

  @override
  String get tripNextStep => 'Preview next';

  @override
  String get tripPreviewBack => 'Preview · Back to the current step';

  @override
  String get plannerLaterPassed => 'That time has passed. Choose a new time.';

  @override
  String get plannerOtherRoutes => 'Other routes';

  @override
  String tripLinkMissed(String line) {
    return 'You will miss the $line';
  }

  @override
  String tripLinkWhy(int min) {
    return 'the train is $min′ late';
  }

  @override
  String tripTrainCancelled(String line) {
    return 'Train $line is cancelled';
  }

  @override
  String get departureToday => 'Today';

  @override
  String get departureTomorrow => 'Tomorrow';

  @override
  String get placeSaveAction => 'Save place';

  @override
  String get placeSaveOther => 'Other name';

  @override
  String placeSavedAs(String name) {
    return 'Saved as $name';
  }

  @override
  String placeReplaceQuestion(String name) {
    return 'Replace “$name”?';
  }

  @override
  String get placeReplaceAction => 'Replace';

  @override
  String get placeSaveFailed => 'Could not save place';

  @override
  String get placeEmojiTitle => 'Place icon';

  @override
  String nearestMetroSuggestion(int metres) {
    return 'Nearest metro · $metres m';
  }

  @override
  String get mapTracks => 'Rail lines and trains';

  @override
  String get mapTracksHint =>
      'Metro and tram from timetables (~) · Suburban rail from GPS';

  @override
  String get stopArrivalsSchedule => 'Timetable';

  @override
  String get stopArrivalsLoading => 'Loading arrivals…';

  @override
  String get stopArrivalsUnknown => 'No arrival data';

  @override
  String get stopArrivalsEmpty => 'No upcoming arrivals';

  @override
  String get stopArrivalsStale => 'Stale data';

  @override
  String stopArrivalsCode(String code) {
    return 'Code $code';
  }

  @override
  String widgetStopPick(String name) {
    return 'Widget stop · $name';
  }

  @override
  String get widgetStopAdd => 'Add to home screen';

  @override
  String get widgetStopEmpty => 'Add a stop to Favourites';

  @override
  String get tripBoarded => 'I boarded';

  @override
  String get tripUndoBoarding => 'Undo boarding';

  @override
  String get tripAlighted => 'I got off';

  @override
  String get tripReached => 'I arrived';

  @override
  String get tripReachedPlatform => 'I’m at the platform';

  @override
  String get tripExitedStation => 'I left the station';

  @override
  String get tripAlightAlerts => 'Alighting alerts';

  @override
  String tripAlightNext(String stop) {
    return 'Next stop: $stop';
  }

  @override
  String tripAlightNow(String stop) {
    return 'Get off now: $stop';
  }

  @override
  String get tripAlightPrepare => 'Get ready to get off';

  @override
  String get tripAlightScheduled => 'Your stop is approaching';

  @override
  String tripAlightTimetable(String time) {
    return 'Timetable $time';
  }

  @override
  String get searchLocalOffline => 'Offline · Local results';

  @override
  String get eveningHomeTitle => 'Last trips home';

  @override
  String get eveningOptions => 'Trips home';

  @override
  String get eveningUnavailable => 'Departure times are unavailable.';

  @override
  String get eveningNoTrips => 'No more trips found for tonight.';

  @override
  String get eveningTimetable => 'timetable estimate';

  @override
  String eveningWalk(int min) {
    return 'Walk $min min · Google Maps';
  }

  @override
  String eveningPlanB(String lines, String time) {
    return 'If you miss it, take $lines · leave at $time';
  }

  @override
  String get eveningAlert => 'Set leave alert for the last trip';

  @override
  String get eveningCancelAlert => 'Cancel leave alert';

  @override
  String eveningAlertElsewhere(String time) {
    return 'Reminder from another location · $time';
  }

  @override
  String get eveningAlertFailed => 'Couldn’t set the leave alert.';

  @override
  String searchCityBar(String city) {
    return 'City: $city · Change city';
  }

  @override
  String get searchCityHint => 'City · tap to change city';

  @override
  String routeShareStart(String time) {
    return 'Start at $time';
  }

  @override
  String routeStartAtFollow(String time) {
    return 'Start at $time · Follow';
  }

  @override
  String routeToward(String toward) {
    return 'toward $toward';
  }

  @override
  String get routeLiveShort => 'Live';

  @override
  String get routeScheduledShort => 'Sched.';

  @override
  String get plannerBestChoice => 'Best choice';

  @override
  String get plannerFirstToArrive => 'first to arrive';

  @override
  String get saveAsHome => 'Save as home';

  @override
  String get savedHomeCurrent => 'Saved as home';

  @override
  String savedAsHome(String place) {
    return 'Saved as home: $place';
  }

  @override
  String get routeTelegramBotOpened => 'Opened @oasa_bus_bot';

  @override
  String ruleLeaveInRange(int low, int high) {
    return 'Leave in $low–$high′';
  }

  @override
  String ruleLeaveDelayedTitle(String line, int min) {
    return '$line: delayed +$min′';
  }

  @override
  String ruleLeaveDelayedBody(String stop, String eta) {
    return 'Now reaching $stop in $eta.';
  }

  @override
  String get vehicleDetails => 'Vehicle details';

  @override
  String etaEstimateSemantics(String time) {
    return 'estimate: $time';
  }

  @override
  String etaScheduledSemantics(String time) {
    return 'scheduled: $time';
  }

  @override
  String get menuUpdatesToday => 'Service updates today';

  @override
  String get alertsYourLines => 'For your lines & stops';

  @override
  String get alertsAll => 'All updates';

  @override
  String get alertsEmpty => 'No active service updates today.';

  @override
  String get alertsError => 'Couldn’t load service updates.';

  @override
  String get alertsOpenNotice => 'Open notice';

  @override
  String get alertsImpactStrike => 'Strike';

  @override
  String get alertsImpactStopSkipped => 'Stop skipped';

  @override
  String get alertsImpactDiversion => 'Diversion';

  @override
  String get alertsImpactGeneral => 'Notice';

  @override
  String get alertsDiversionNote =>
      'The map shows the normal route: OASA does not provide diversion geometry.';

  @override
  String alertsPeriod(String from, String until) {
    return '$from – $until';
  }

  @override
  String get cityCapLiveGps => 'Live GPS';

  @override
  String get cityCapRoutes => 'Routes';

  @override
  String get cityCapTimetableOnly => 'Timetable only';

  @override
  String get favsRoutines => 'Routines';

  @override
  String get favsSetPlace => 'Set address';

  @override
  String get favsLiveBadge => 'Live';

  @override
  String get favsTimetableBadge => 'Timetable';

  @override
  String get favsTimetableOnlyBadge => 'Timetable only';

  @override
  String get favsPlanTo => 'Route';

  @override
  String get lineLoadError => 'Couldn’t load line details.';

  @override
  String lineOftenMissed(String times) {
    return 'Often doesn\'t run: $times';
  }

  @override
  String lineOftenMissedMore(int count) {
    return 'and $count more';
  }

  @override
  String get lineOftenMissedDetail =>
      'We saw no bus on at least 4 of the last 5 measured weekdays. It may only have been missing GPS.';

  @override
  String get stopLoadError => 'Couldn’t load arrivals.';

  @override
  String get welcomeLanguageLabel => 'English';

  @override
  String get welcomePermissionsHeader => 'Permissions';

  @override
  String get welcomePermissionsSubtitle =>
      'Both are optional. You can change them any time in your phone’s settings.';

  @override
  String get lineReliabilityLabel => 'Not seen';

  @override
  String get lineReliabilityWeekdays => 'weekdays';

  @override
  String get lineReliabilityWeekend => 'weekends';

  @override
  String lineReliabilityNote(String from, String to, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count full days',
      one: '1 full day',
    );
    return '$from–$to · $_temp0. It may only have been missing GPS.';
  }

  @override
  String get lineReliabilityUnavailable =>
      'Reliability is unavailable right now.';

  @override
  String get widgetsAtStart => 'at the start';

  @override
  String etaRangeSpoken(int low, int high) {
    return 'in $low to $high minutes';
  }

  @override
  String etaAboutSpoken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'about $count minutes',
      one: 'about 1 minute',
    );
    return '$_temp0';
  }

  @override
  String get helpEtaRangeText =>
      '3–7′ means the bus usually comes within those minutes: about 8 times in 10, from December measurements in Athens.';

  @override
  String get muniReportLink => 'Something wrong?';

  @override
  String get muniReportThanks =>
      'Thank you. We’ll check the timetable against the municipality’s source.';

  @override
  String get muniReportMunicipality => 'Municipality';

  @override
  String get muniReportLine => 'Line';

  @override
  String get muniReportStop => 'Stop';

  @override
  String get muniReportShown => 'Showed';

  @override
  String get muniReportNoneShown => 'no more today';

  @override
  String get muniReportWhat => 'What’s wrong?';

  @override
  String get muniReportNoShow => 'It didn’t come';

  @override
  String get muniReportOtherTime => 'It came at another time';

  @override
  String get muniReportWrongRoute => 'Different route or stop';

  @override
  String get muniReportDiscontinued => 'No longer running';

  @override
  String get muniReportOther => 'Something else';

  @override
  String get muniReportDetails => 'Details';

  @override
  String get muniReportDetailsOptional => 'Details (optional)';

  @override
  String get muniReportHint =>
      'e.g. I waited from 14:00, it came at 14:25. Or: the stop shows a different timetable.';

  @override
  String muniReportNote(String time) {
    return 'We send the above and the time now ($time). Not your location.';
  }

  @override
  String get muniReportFailed => 'Not sent. Try again.';

  @override
  String get chartShowTable => 'Show data table';

  @override
  String get chartHideTable => 'Hide data table';

  @override
  String get chartColHour => 'Hour';

  @override
  String get chartColSpeed => 'Speed';

  @override
  String get chartColRange => 'Range';

  @override
  String get chartColSegment => 'Segment';

  @override
  String get chartColDate => 'Date';

  @override
  String get chartColDayType => 'Day type';

  @override
  String get chartColDay => 'Day';

  @override
  String get chartColValue => 'Value';

  @override
  String get chartColLevel => 'Level';

  @override
  String chartSummarySpeedByHour(String min, String max, int hours) {
    return 'Hourly speed: $min to $max km/h across $hours measured hours.';
  }

  @override
  String chartSummaryBusesByHour(int weekdayPeak, int weekendPeak) {
    return 'Buses by hour: peak $weekdayPeak on weekdays and $weekendPeak on weekends.';
  }

  @override
  String chartSummaryNext2km(int now, int min, int max) {
    return 'Next 2 km: current speed $now km/h, typical speed $min–$max km/h.';
  }

  @override
  String chartSummaryDailyHistory(int days, String min, String max) {
    return '$days-day speed history: $min to $max km/h.';
  }

  @override
  String chartSummaryQuality7d(
    String title,
    int count,
    String latest,
    String ref,
  ) {
    return '$title: last $count days, latest $latest, reference $ref.';
  }

  @override
  String get plannerServiceUnconfirmed => 'unconfirmed';

  @override
  String get plannerServiceNotice => 'Open the official notice';
}
