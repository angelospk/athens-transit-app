// Alerts with the app closed. While a rule is active, an Android foreground service polls the rule's
// lines as the contract allows (~30 s), fires a notification per trip (RuleWatcher) and keeps an ongoing
// "live" notification with the bus's progress to the stop, recounted every 10 s so it agrees with the
// app. "Σταμάτα" on that card stops the rule for today (a one-off rule for good). Tapping either
// notification opens the app on the bus, with the stop behind it. A weekly rule's next start is an exact alarm that starts the
// service. No push server is needed on Android: the phone does the watching (the bot's web push stays for the site).
// iOS has no foreground service: a stop alert goes to the push server (ios_push.dart, #37), and the task runs
// there only for a ride or a followed trip, which background location keeps running (#57, #60).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:live_card/live_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide NotificationVisibility;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'disruption_push.dart';
import 'ios_push.dart';
import 'live_pick.dart';
import 'trip_bg.dart';
import 'trip_location.dart';
import '../core/athens_time.dart';
import '../core/board.dart';
import '../core/geo.dart';
import '../core/rail_live.dart' show readTrain;
import '../core/last_bus.dart';
import '../core/eta.dart';
import '../core/city.dart';
import '../core/models.dart';
import '../core/rider_progress.dart';
import '../core/route_steps.dart' show StepKind, cancelledSteps;
import '../core/rules.dart';
import '../core/trip_bus.dart' show TripBusWatch, freshTripSample;
import '../core/trip_run.dart';
import '../data/api.dart' hide Place;
import '../data/live.dart' show stopIdsNear;
import '../data/offline_pack.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import '../ui/map_sel.dart' show activeTrip, showFavs, stopTripFocus;
import '../ui/trip_focus.dart' show walkTarget;
import '../ui/widgets.dart' show mins, titleCase;

export 'live_pick.dart' show LiveKind, LiveShown;

const _watcherKey = 'watcher_v1';
const _alarmId = 4242;
const _nudgeAlarmId =
    4343; // Friday and Saturday evening: «το τελευταίο προς το σπίτι»
const _noteAlarmBase =
    5000; // notifications at a time (not a bus): alarm ids from here
const _notePrefix = 'timenote_v1.'; // + alarm id → {"title", "body", "payload"}
const _noteNextKey =
    'timenote_next_v1'; // the next alarm id after _noteAlarmBase
const _favsPayload = 'tab:favs'; // a tap opens Αγαπημένα
const _tickNow = 'tick'; // app → service: run a tick now
// iOS runs no code at an alarm: ready notifications, set ahead and renewed each time the app opens.
// Ids above the Android note alarms (_noteAlarmBase + up to 100000).
const _iosStartBase = 200000,
    _iosStarts = 40; // weekly rule starts of the next two weeks
const _homeLeaveNote = 200110;
const _homeLeaveKey = 'home_leave_note_v1';
const _homeLeaveFromKey = 'home_leave_from_v1'; // the trip's origin and destination, on the store's grid
const _startNote =
    200120; // «Πες μου πότε να ξεκινήσω»: a reminder at a trip's departure
const _startKey = 'start_note_v1';
const _iosNudgeBase = 200100, _iosNudges = 4; // two Fridays and two Saturdays
const _tickMs = 10000; // the card is recounted this often; each line is polled when its data is due
const _serviceId = 7; // also the id of the service's notification, which the live card replaces
const _boardedPrefix = 'boarded_v1.'; // + rule id → the vehicle a followed trip («Πες μου πότε να κατέβω») rides
const _locationKey =
    'service_location_v1'; // the running service may read the location
const _liveKey = 'live_shown_v1'; // the id the service's one card follows now (a rule's, or 'trip:<id>'); none: no card
const _liveMsg = 'live'; // service → app: the card changed (AlertService.live)
const _stoppedPrefix = 'stopped_v1.'; // + rule id → until (Unix s): stopped from the card ("Σταμάτα"). One key
// per rule, so the app (resume) and the service (stop) never overwrite each other's entries.
final _notes = FlutterLocalNotificationsPlugin();
final _rng = Random();

// The channel's name and description are read when a notification is shown: in the device's language then.
AndroidNotificationDetails get _hitChannel => AndroidNotificationDetails(
  'hits',
  l10n.serviceHitChannelName,
  channelDescription: l10n.serviceHitChannelDescription,
  importance: Importance.high,
  priority: Priority.high,
  category: AndroidNotificationCategory.reminder,
  icon: 'ic_stat_bus',
);

AndroidNotificationDetails get _quietChannel => AndroidNotificationDetails(
  'hits_quiet',
  l10n.serviceHitChannelName,
  channelDescription: l10n.serviceHitChannelDescription,
  importance: Importance.low,
  priority: Priority.low,
  playSound: false,
  enableVibration: false,
  onlyAlertOnce: true,
  category: AndroidNotificationCategory.reminder,
  icon: 'ic_stat_bus',
);

Future<void> _initNotes({void Function(String payload)? onOpen}) =>
    _notes.initialize(
      // iOS: no permission question at launch; ensurePermissions asks when an alert is first set.
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: onOpen == null
          ? null
          : (r) => r.payload == null ? null : onOpen(r.payload!),
    );

typedef HomeLeave = ({String trip, int at});
typedef StartReminder = ({String key, int at});

// What a tapped notification opens: the bus on its way to the rule's stop.
// The bus's place and variant then: the map centres on it even outside the tiles it has loaded.
typedef OpenBus = ({
  String line,
  String vehicleId,
  String stop,
  double lat,
  double lon,
  double? busLat,
  double? busLon,
  String? variant,
  String city,
  String? stopId,
});

String _openPayload(Rule r, String vehicleId, StopInfo? at, LineLive? live) {
  final v = live?.vehicles.where((x) => x.id == vehicleId).firstOrNull;
  return jsonEncode({
    'line': r.line,
    'vehicle': vehicleId,
    'stop': r.stopName,
    'lat': at?.lat ?? 0,
    'lon': at?.lon ?? 0,
    'busLat': v?.lat,
    'busLon': v?.lon,
    'variant': v?.variant ?? r.variant,
    'city': r.city,
    'stopId': r.stopId,
  });
}

OpenBus? parseOpen(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final j = jsonDecode(payload) as Map<String, dynamic>;
    return (
      line: j['line'] as String,
      vehicleId: j['vehicle'] as String,
      stop: j['stop'] as String,
      lat: (j['lat'] as num).toDouble(),
      lon: (j['lon'] as num).toDouble(),
      busLat: (j['busLat'] as num?)?.toDouble(),
      busLon: (j['busLon'] as num?)?.toDouble(),
      variant: j['variant'] as String?,
      city: j['city'] as String? ?? 'athens',
      stopId: j['stopId'] as String?,
    );
  } catch (_) {
    return null;
  }
}

/// Whether the service watches [r]: on Android every rule; on iOS only a ride or a followed trip, which
/// background location keeps running. An iPhone's stop alert is the push server's (#37): a task there would
/// only show a notification that never changes once iOS suspends the app.
bool serviceWatches(Rule r, {required bool ios}) => !ios || ridesAlong([r]);

/// Whether the service should run: a rule it watches is active, or a trip is followed (#60).
bool wantsService(
  Iterable<Rule> active, {
  required bool trip,
  required bool ios,
}) => trip || active.any((r) => serviceWatches(r, ios: ios));

Set<String> _stopped(SharedPreferences p, int nowS) => stoppedIds([
  for (final k in p.getKeys())
    if (k.startsWith(_stoppedPrefix))
      '${k.substring(_stoppedPrefix.length)}|${p.getInt(k)}',
], nowS);

List<Rule> _rulesFrom(SharedPreferences p) {
  final raw = p.getString(stateKey);
  if (raw == null) return [];
  try {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return [
      for (final r in j['rules'] as List? ?? const [])
        Rule.fromJson(r as Map<String, dynamic>),
    ];
  } catch (_) {
    return [];
  }
}

class AlertService {
  /// [onOpen] gets a tapped notification's bus: from the live card, from an alert, or the one that
  /// launched the app. [onRule] gets the rule of a card that knows no bus yet (`rule:<id>`, live_pick.dart): its
  /// stop, or its bus for a ride.
  static Future<void> init(
    AppStore store, {
    required void Function(OpenBus) onOpen,
    void Function(Rule)? onRule,
    void Function(DisruptionLink)? onDisruption,
  }) async {
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'live',
        channelName: l10n.serviceLiveChannelName,
        channelDescription: l10n.serviceLiveChannelDescription,
        onlyAlertOnce: true,
        visibility: NotificationVisibility.VISIBILITY_PUBLIC,
      ),
      // iOS has no foreground service: the task runs only while the app is open, so a notification that
      // says alerts are on would stay on screen unchanged after iOS suspends the app (#37).
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(_tickMs),
        allowWakeLock: true,
      ),
    );
    void open(String? payload) {
      if (payload == _favsPayload) showFavs();
      if (payload != null && payload.startsWith(tripPayloadPrefix))
        TripBg.open(payload);
      if (ruleOfPayload(payload) case final id?) {
        if (store.rules.where((r) => r.id == id).firstOrNull case final r?)
          onRule?.call(r);
      }
      if (disruptionLink(payload) case final link?) onDisruption?.call(link);
      if (parseOpen(payload) case final o?) onOpen(o);
    }

    _route = open;
    await _initNotes(onOpen: open);
    LiveCard.onOpen(open); // a card or an iOS push notification
    if (Platform.isIOS) {
      LiveCard.onPushToken((ruleId, token) async {
        await _push(await SharedPreferences.getInstance())
            .laRotated(ruleId, token);
        await sync(store);
      });
    }
    if (Platform.isAndroid) await AndroidAlarmManager.initialize();
    FlutterForegroundTask.addTaskDataCallback((d) {
      if (d == _liveMsg) unawaited(refreshLive(store));
    });
    // #60: trip focus mode also follows the trip in the background; a trip saved when the app last ran opens.
    TripBg.attach(_TripOps(store), city: () => store.city.id);
    final launch = await _notes.getNotificationAppLaunchDetails();
    final note = launch?.didNotificationLaunchApp == true
        ? launch?.notificationResponse?.payload
        : null;
    final target = await LiveCard.takeOpen() ?? note;
    if (target != null) {
      open(target);
    } else {
      unawaited(TripBg.open());
    }
    await sync(store);
    await syncNudge(store);
    // The setting turned on or off, or a home stop added or removed later, moves the evening alarm too.
    store.addListener(nudgeListener(store, () => syncNudge(store)));
  }

  /// A store listener that calls [rearm] each time the evening alarm becomes wanted or not wanted, or
  /// its home stop or line changes (iOS sets the text ahead).
  static VoidCallback nudgeListener(AppStore store, void Function() rearm) {
    var key = _nudgeKey(store);
    return () {
      final k = _nudgeKey(store);
      if (k == key) return;
      key = k;
      rearm();
    };
  }

  static String? _nudgeKey(AppStore store) => _wantsNudge(store)
      ? '${_home(store)!.key}|${_home(store)!.lines.first}'
      : null;

  static bool _wantsNudge(AppStore store) =>
      store.lastBusNudge && _hasHome(store);

  static bool _hasHome(AppStore store) => _home(store) != null;

  static FavStop? _home(AppStore store) => store.athensFavs
      .where((f) => f.place == Place.home && f.lines.isNotEmpty)
      .firstOrNull;

  static void Function(String?)? _route; // init's handler of a tapped payload

  static Future<void> resumeOpen() async {
    final target = await LiveCard.takeOpen();
    if (target == null) {
      await TripBg.resumed();
    } else {
      _route?.call(target);
    }
  }

  /// The one live card shown now (Android's live card, the iPhone's Live Activity): the trip, a ride, or the stop
  /// alert whose bus comes soonest (live_pick.dart); null: none. Kept current after each [sync], when the service
  /// changes its card, and by [refreshLive].
  static final live = ValueNotifier<LiveShown?>(null);

  /// Reads which card is shown now into [live] (the preferences only, no network).
  static Future<LiveShown?> refreshLive(AppStore store) async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final now = DateTime.now().toUtc();
    final stopped = _stopped(p, now.millisecondsSinceEpoch ~/ 1000);
    final active = store.rules
        .where((r) => r.live && r.activeAt(now) && !stopped.contains(r.id))
        .toList();
    // Saving a trip does not imply a card was started. Use the actual push or service holder.
    String? shown = Platform.isIOS ? _pushAlerts?.laHolder : null;
    if (shown == null) {
      try {
        if (await FlutterForegroundTask.isRunningService)
          shown = p.getString(_liveKey);
      } catch (_) {
        /* no service here (a test) */
      }
    }
    if (shown != null &&
        shown.startsWith(tripPayloadPrefix) &&
        loadTrip(p)?.ruleId != shown)
      shown = null;
    final v = shown == null ? null : liveShownOf(shown, active);
    live.value = v;
    return v;
  }

  /// «Σταμάτα» from the app on the card shown now ([id] as [live] gives it), as the card's own button does: a rule
  /// stops until later today (a one-off for good; [resume] undoes it, iOS deletes it on the push server and ends
  /// its Live Activity), the trip ends with trip focus mode. The next card in line (live_pick.dart) takes over;
  /// every other alert keeps running.
  static Future<void> stopLive(AppStore store, String id) async {
    final p = await SharedPreferences.getInstance();
    if (id.startsWith(tripPayloadPrefix)) {
      final t = activeTrip.value;
      if (t != null && '$tripPayloadPrefix${t.id}' == id) {
        stopTripFocus(); // TripBg ends the background trip, its card, and syncs
        await TripBg.pending;
      } else {
        if (await endSavedTrip(id.substring(tripPayloadPrefix.length))) {
          await LiveCard.end();
        }
        await sync(store);
      }
    } else {
      final r = store.rules.where((r) => r.id == id).firstOrNull;
      if (r == null) return;
      await p.setInt(
        '$_stoppedPrefix$id',
        stopUntilS(r, DateTime.now().toUtc()),
      );
      await sync(store);
    }
    try {
      if (await FlutterForegroundTask.isRunningService)
        FlutterForegroundTask.sendDataToTask(_tickNow); // the next card now
    } catch (_) {
      /* no service here */
    }
    await refreshLive(store);
  }

  // Notifications (Android 13+), and exact alarms when a weekly rule needs them. false when
  // notifications are refused.
  static Future<bool> ensurePermissions(
    BuildContext context, {
    bool weekly = false,
    bool rail = false,
  }) async {
    final p = await askNotifications();
    final android = _notes
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    // Exact alarms open a settings page, not a question: say why first, and let the user skip it (the
    // rule still starts, maybe some minutes late).
    if (p &&
        (weekly || rail) &&
        android != null &&
        await android.canScheduleExactNotifications() == false &&
        context.mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            rail ? c.l10n.railExactTitle : c.l10n.serviceExactAlarmTitle,
          ),
          content: Text(
            rail ? c.l10n.railExactBody : c.l10n.serviceExactAlarmBody,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(c.l10n.serviceExactAlarmLater),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(c.l10n.serviceExactAlarmOpenSettings),
            ),
          ],
        ),
      );
      if (go == true) await android.requestExactAlarmsPermission();
    }
    return p;
  }

  // Notifications only (Android 13+, iOS): the system question when not allowed yet. true: allowed.
  static Future<bool> askNotifications() async {
    var p = await FlutterForegroundTask.checkNotificationPermission();
    if (p != NotificationPermission.granted)
      p = await FlutterForegroundTask.requestNotificationPermission();
    return p == NotificationPermission.granted;
  }

  // Exact alarms (Android 12+ special access; off by default for new installs on Android 14). Without
  // them a weekly rule still starts, through an inexact alarm that Android may delay by some minutes.
  static Future<bool> exactAllowed() async {
    if (!Platform.isAndroid) return true;
    final android = _notes
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  static Future<void> askExact() async => _notes
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.requestExactAlarmsPermission();

  static PushAlerts? _pushAlerts;
  static final _pushApis = <String, Api>{};
  static Api _pushApi(String city) =>
      _pushApis[city] ??= Api(city: City.byId(city));

  // iOS: the stop alerts on the push server (#37).
  static PushAlerts _push(SharedPreferences p) => _pushAlerts ??= PushAlerts(
    prefs: p,
    device: IosPushDevice(),
    index: (city) => _pushApi(city).trips(),
    refreshIndex: (city) => _pushApi(city).freshTrips(),
    offsets: (r) async =>
        (await _pushApi(r.city).lineStatic(r.line)).offsetsFor(r.variant),
    nextBus: (r) async {
      final api = _pushApi(r.city);
      final st = await api.lineStatic(r.line), l = await api.live(r.line);
      final nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return arrivalsAt(
        r.stopId,
        {r.line: st},
        {r.line: l},
        nowS,
      ).where((a) => a.variant == r.variant && a.etaS >= 0).firstOrNull?.etaS;
    },
  );

  // Start or stop the service for the rules active now, and set the alarm for the next weekly start.
  // iOS: the stop alerts go to the push server, in the background (the network must not hold the caller).
  static Future<void> sync(AppStore store) async {
    final now = DateTime.now().toUtc();
    final p = await SharedPreferences.getInstance();
    await p.reload(); // the service may have stopped a rule
    final stopped = _stopped(p, now.millisecondsSinceEpoch ~/ 1000);
    final active = store.rules
        .where((r) => r.activeAt(now) && !stopped.contains(r.id))
        .toList();
    final trip =
        loadTrip(p) !=
        null; // #60: a trip followed in the background keeps the service too
    final needsLocation =
        trip ||
        ridesAlong(active) ||
        active.any((r) => r.kind == RuleKind.leave && r.dynamicWalk);
    final where = needsLocation && await _canLocate();
    // One Live Activity: a ride's or the trip's own card wins over every stop alert's push one.
    if (Platform.isIOS) {
      final local = usesLocalActivity(active, trip: trip, canLocate: where);
      if (!local) await LiveCard.end(); // dismiss any previous local activity before starting a push one
      unawaited(
        _push(p)
            .sync(
              store.rules,
              now: now,
              stopped: stopped,
              lang: deviceLocale.languageCode,
              busy: local,
            )
            .then((_) => refreshLive(store)),
      );
      // Dismiss on the phone before starting the local card. The server queue may still be offline.
      if (local) await LiveCard.endPush();
    }
    final want = wantsService(active, trip: trip, ios: Platform.isIOS);
    var running = await FlutterForegroundTask.isRunningService;
    // A followed trip reads the location in the service: Android lets a service of the location type
    // start only from the app in front, with the permission granted.
    if (running && where && !(p.getBool(_locationKey) ?? false)) {
      await FlutterForegroundTask.stopService();
      running = false;
    }
    if (want && !running) {
      await _start(location: where);
    } else if (!want && running) {
      await FlutterForegroundTask.stopService();
    } else if (running && (trip || (Platform.isIOS && ridesAlong(active)))) {
      FlutterForegroundTask.sendDataToTask(
        _tickNow,
      ); // a new ride: its stream starts while the app is in front
    }
    await _scheduleNext(store.rules, now);
    await refreshLive(store);
  }

  /// iOS: where the push server stands on [ruleId] once the syncs in flight are done (4 s at most); null on Android.
  static Future<PushStatus?> pushStatus(String ruleId) async {
    if (!Platform.isIOS) return null;
    return _push(await SharedPreferences.getInstance()).statusAfterSync(ruleId);
  }

  /// iOS, before «Διαγραφή όλων» clears the preferences: every stop alert off the push server, and its Live
  /// Activity ended. Returns what could not be deleted (no network), for [keepPush] after the clearing.
  static Future<List<String>> forgetPush() async => Platform.isIOS
      ? _push(await SharedPreferences.getInstance()).clearAll()
      : const [];

  /// After «Διαγραφή όλων»: the push alerts not deleted yet are deleted on the next sync.
  static Future<void> keepPush(List<String> left) async {
    if (Platform.isIOS)
      await _push(await SharedPreferences.getInstance()).keep(left);
  }

  /// After «Διαγραφή όλων»: no rule runs or waits, and no notification of ours stays on screen.
  static Future<void> forgetAll(AppStore store) async {
    await sync(store); // no rules: stops the service and its next start
    await syncNudge(store);
    await cancelHomeLeave();
    await cancelStartReminder();
    await _notes.cancelAll();
  }

  /// Rule ids stopped from the live card until later today (the rules screen says so).
  static Future<Set<String>> stoppedNow() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return _stopped(p, DateTime.now().millisecondsSinceEpoch ~/ 1000);
  }

  /// Undo "Σταμάτα": the rule runs again today.
  static Future<void> resume(AppStore store, String ruleId) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('$_stoppedPrefix$ruleId');
    await sync(store);
  }

  static Future<bool> _canLocate() async {
    if (Platform.isIOS && !await Geolocator.isLocationServiceEnabled())
      return false;
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }

  static Future<ServiceRequestResult> _start({bool location = false}) async {
    unawaited(
      (await SharedPreferences.getInstance()).setBool(_locationKey, location),
    );
    return FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: [
        ForegroundServiceTypes.dataSync,
        if (location) ForegroundServiceTypes.location,
      ],
      notificationTitle: l10n.serviceRunningTitle,
      notificationText: l10n.serviceRunningText,
      callback: startCallback,
    );
  }

  /// A notification at [utc] (a time, not a bus): «σε 30′ φεύγει το τελευταίο». Kept by the alarm
  /// across a reboot; the text waits in the preferences.
  static Future<void> noteAt(
    DateTime utc,
    String title,
    String body, {
    String? payload,
  }) async {
    final p = await SharedPreferences.getInstance();
    final n =
        p.getInt(_noteNextKey) ?? 0; // two notes for one minute are two alarms
    await p.setInt(_noteNextKey, (n + 1) % 100000);
    final id = _noteAlarmBase + n;
    await _noteAt(id, utc, title, body, payload: payload);
  }

  // Keyed by station, direction and scheduled departure. Keep the original estimate
  // when the board refreshes so a delayed train can still be cancelled.
  static const _railPrefix = 'railNote.v1.';
  static int? railNote(SharedPreferences prefs, String key, DateTime now) {
    final entry = prefs.get('$_railPrefix$key');
    if (entry is! List ||
        entry.length != 2 ||
        entry.first is! String ||
        entry.last is! String)
      return null;
    final id = int.tryParse(entry.first as String);
    final expires = int.tryParse(entry.last as String);
    if (id == null ||
        id < _noteAlarmBase ||
        id >= _noteAlarmBase + 100000 ||
        expires == null ||
        expires <= now.millisecondsSinceEpoch)
      return null;
    return id;
  }

  static Future<void> armRail(
    String key,
    DateTime at,
    String title,
    String body,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith(_railPrefix))) {
      if (railNote(prefs, k.substring(_railPrefix.length), DateTime.now()) ==
          null)
        await prefs.remove(k);
    }
    if (railNote(prefs, key, DateTime.now()) != null) return;
    final n = prefs.getInt(_noteNextKey) ?? 0;
    await prefs.setInt(_noteNextKey, (n + 1) % 100000);
    final id = _noteAlarmBase + n;
    if (!at.isAfter(DateTime.now()) || !await _noteAt(id, at, title, body)) {
      throw StateError('Rail reminder unavailable');
    }
    if (!await prefs.setStringList('$_railPrefix$key', [
      '$id',
      '${at.millisecondsSinceEpoch}',
    ])) {
      await cancelRail(key, id);
      throw StateError('Rail reminder not saved');
    }
  }

  static Future<void> cancelRail(String key, int id) async {
    final prefs = await SharedPreferences.getInstance();
    await clearRail(
      prefs,
      key,
      id,
      Platform.isAndroid ? AndroidAlarmManager.cancel : null,
    );
  }

  @visibleForTesting
  static Future<void> clearRail(
    SharedPreferences prefs,
    String key,
    int id,
    Future<bool> Function(int)? cancelAlarm,
  ) async {
    // AlarmService returns success even for a missing PendingIntent. A false
    // acknowledgement is an error, but removing the payload disarms noteFired.
    try {
      if (cancelAlarm != null && !await cancelAlarm(id)) {
        throw StateError('Could not confirm rail alarm cancellation');
      }
    } finally {
      if (cancelAlarm != null) await prefs.remove('$_notePrefix$id');
      try {
        await _notes.cancel(id: id);
      } finally {
        if (cancelAlarm != null) await prefs.remove('$_railPrefix$key');
      }
      if (cancelAlarm == null) await prefs.remove('$_railPrefix$key');
    }
  }

  static Future<bool> _noteAt(
    int id,
    DateTime utc,
    String title,
    String body, {
    String? payload,
  }) async {
    if (!Platform.isAndroid) {
      await _iosAt(id, utc, title, body, payload: payload);
      return true;
    }
    final exact = await exactAllowed();
    return scheduleAndroidNote(
      id,
      title,
      body,
      payload,
      () => AndroidAlarmManager.oneShotAt(
        utc.toLocal(),
        id,
        noteFired,
        exact: exact,
        wakeup: true,
        allowWhileIdle: true,
        rescheduleOnReboot: true,
      ),
    );
  }

  @visibleForTesting
  static Future<bool> scheduleAndroidNote(
    int id,
    String title,
    String body,
    String? payload,
    Future<bool> Function() schedule,
  ) async {
    final p = await SharedPreferences.getInstance();
    final key = '$_notePrefix$id';
    final previous = p.getString(key);
    var scheduled = false;
    try {
      if (!await p.setString(
        key,
        jsonEncode({'title': title, 'body': body, 'payload': payload}),
      )) {
        throw StateError('Could not save notification payload');
      }
      scheduled = await schedule();
      return scheduled;
    } finally {
      if (!scheduled) {
        if (previous == null) {
          await p.remove(key);
        } else {
          await p.setString(key, previous);
        }
      }
    }
  }

  static Future<HomeLeave?> homeLeave() async {
    final p = await SharedPreferences.getInstance();
    final data = p.getStringList(_homeLeaveKey);
    if (data == null || data.length != 2) return null;
    final at = int.tryParse(data.last);
    return at == null ? null : (trip: data.first, at: at);
  }

  /// The origin and destination a leave reminder was armed for (the store's grid, never an exact
  /// position). Null: a reminder from before this was recorded, or none.
  static Future<String?> homeLeaveFrom() async =>
      (await SharedPreferences.getInstance()).getString(_homeLeaveFromKey);

  static Future<void>? _homeLeaveWrite;

  // The card and its details share one notification. Check a poll's snapshot
  // inside the write queue so it can't overwrite a newer explicit choice.
  static Future<void> _writeHomeLeave(
    Future<void> Function() write,
    bool Function(HomeLeave?)? ifCurrent,
  ) async {
    final previous = _homeLeaveWrite;
    final done = Completer<void>();
    _homeLeaveWrite = done.future;
    try {
      if (previous != null) await previous;
      if (ifCurrent != null && !ifCurrent(await homeLeave())) return;
      await write();
    } finally {
      if (identical(_homeLeaveWrite, done.future)) _homeLeaveWrite = null;
      done.complete();
    }
  }

  /// Update the one explicitly enabled leave reminder. Only a run identity, time and the grid cell of
  /// its ends stay on disk.
  static Future<void> setHomeLeave(
    String trip,
    int at,
    String title,
    String body, {
    String? from,
    bool Function(HomeLeave?)? ifCurrent,
  }) => _writeHomeLeave(() async {
    final p = await SharedPreferences.getInstance();
    final utc = DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true);
    if (utc.isAfter(DateTime.now())) {
      if (!await _noteAt(_homeLeaveNote, utc, title, body))
        throw StateError('Could not schedule notification');
    } else {
      await _cancelHomeLeave();
      await _notes.show(
        id: _homeLeaveNote,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: _hitChannel),
      );
    }
    await p.setStringList(_homeLeaveKey, [trip, '$at']);
    if (from == null) {
      await p.remove(_homeLeaveFromKey);
    } else {
      await p.setString(_homeLeaveFromKey, from);
    }
  }, ifCurrent);

  static Future<void> cancelHomeLeave({bool Function(HomeLeave?)? ifCurrent}) =>
      _writeHomeLeave(_cancelHomeLeave, ifCurrent);

  static Future<void> _cancelHomeLeave() async {
    final p = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      if (!await AndroidAlarmManager.cancel(_homeLeaveNote)) {
        throw StateError('Could not cancel notification');
      }
      await p.remove('$_notePrefix$_homeLeaveNote');
      await p.remove(_homeLeaveKey);
      await p.remove(_homeLeaveFromKey);
    }
    await _notes.cancel(id: _homeLeaveNote);
    if (!Platform.isAndroid) {
      await p.remove(_homeLeaveKey);
      await p.remove(_homeLeaveFromKey);
    }
  }

  /// «Πες μου πότε να ξεκινήσω»: the one start reminder the rider armed, a trip identity and its time.
  static Future<StartReminder?> startReminder() async {
    final p = await SharedPreferences.getInstance();
    final data = p.getStringList(_startKey);
    if (data == null || data.length != 2) return null;
    final at = int.tryParse(data.last);
    return at == null ? null : (key: data.first, at: at);
  }

  static Future<void>? _startWrite;

  static Future<void> _writeStart(Future<void> Function() write) async {
    final previous = _startWrite;
    final done = Completer<void>();
    _startWrite = done.future;
    try {
      if (previous != null) await previous;
      await write();
    } finally {
      if (identical(_startWrite, done.future)) _startWrite = null;
      done.complete();
    }
  }

  /// Arm, move or cancel the start reminder. The same notification id is reused, so arming again
  /// replaces the previous one instead of stacking alarms.
  static Future<void> setStartReminder(
    String key,
    int at,
    String title,
    String body,
  ) => _writeStart(() async {
    final p = await SharedPreferences.getInstance();
    final utc = DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true);
    if (utc.isAfter(DateTime.now())) {
      if (!await _noteAt(_startNote, utc, title, body))
        throw StateError('Could not schedule notification');
    } else {
      await _cancelStart();
      await _notes.show(
        id: _startNote,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: _hitChannel),
      );
    }
    await p.setStringList(_startKey, [key, '$at']);
  });

  static Future<void> cancelStartReminder() => _writeStart(_cancelStart);

  static Future<void> _cancelStart() async {
    final p = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      if (!await AndroidAlarmManager.cancel(_startNote)) {
        throw StateError('Could not cancel notification');
      }
      await p.remove('$_notePrefix$_startNote');
      await p.remove(_startKey);
    }
    await _notes.cancel(id: _startNote);
    if (!Platform.isAndroid) await p.remove(_startKey);
  }

  /// The evening suggestion: an alarm at the next Friday or Saturday 21:00 while there is a home stop
  /// and the setting is on.
  static Future<void> syncNudge(AppStore store) async {
    if (!Platform.isAndroid) {
      for (var i = 0; i < _iosNudges; i++) {
        await _notes.cancel(id: _iosNudgeBase + i);
      }
      final home = _home(store);
      if (!_wantsNudge(store) || home == null) return;
      // No timetable at that hour: the general text.
      final at = nextNudgesUtc(DateTime.now().toUtc(), _iosNudges);
      for (var i = 0; i < at.length; i++) {
        await _iosAt(
          _iosNudgeBase + i,
          at[i],
          _nudgeTitle(at[i]),
          _nudgeBody(home),
          payload: _favsPayload,
        );
      }
      return;
    }
    await AndroidAlarmManager.cancel(_nudgeAlarmId);
    if (!_wantsNudge(store)) return;
    await AndroidAlarmManager.oneShotAt(
      nextNudgeUtc(DateTime.now().toUtc()).toLocal(),
      _nudgeAlarmId,
      nudgeFired,
      exact: false,
      wakeup: false,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
  }

  static Future<void> _scheduleNext(List<Rule> rules, DateTime now) async {
    if (!Platform.isAndroid) {
      // The app cannot start the service from the background: the notification asks to open it.
      for (var i = 0; i < _iosStarts; i++) {
        await _notes.cancel(id: _iosStartBase + i);
      }
      final at = startsWithin(rules, now, max: _iosStarts);
      for (var i = 0; i < at.length; i++) {
        await _iosAt(
          _iosStartBase + i,
          at[i],
          l10n.serviceRuleStartsTitle,
          l10n.serviceRuleStartsBody,
        );
      }
      return;
    }
    await AndroidAlarmManager.cancel(_alarmId);
    DateTime? next;
    for (final r in rules) {
      final s = nextStartUtc(r, now);
      if (s != null && (next == null || s.isBefore(next))) next = s;
    }
    if (next == null) return;
    // Without the exact-alarm permission the plugin would skip an exact alarm silently: a late start
    // beats none.
    await AndroidAlarmManager.oneShotAt(
      next.toLocal(),
      _alarmId,
      alarmFired,
      exact: await exactAllowed(),
      wakeup: true,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
  }
}

// #60: what the background trip asks of the platform (TripBg in trip_bg.dart).
class _TripOps implements TripBgOps {
  _TripOps(this.store);
  final AppStore store;

  @override
  Future<void> askPermissions() async {
    try {
      await AlertService.askNotifications();
    } catch (_) {
      /* refused or no such question here: the trip still runs in the app */
    }
    try {
      if (await Geolocator.checkPermission() == LocationPermission.denied)
        await Geolocator.requestPermission();
    } catch (_) {
      /* no location: the timetable leads */
    }
  }

  @override
  Future<void> ensureRunning() async {
    try {
      await AlertService.sync(store);
    } catch (_) {
      /* no service on this platform (a test): trip focus mode still runs in the app */
    }
  }

  @override
  Future<void> nudge() async {
    try {
      if (await FlutterForegroundTask.isRunningService)
        FlutterForegroundTask.sendDataToTask(_tickNow);
    } catch (_) {}
  }

  @override
  Future<void> ended() async {
    try {
      await LiveCard.end();
      await AlertService.sync(
        store,
      ); // stops the service unless an alert still runs
    } catch (_) {}
  }

  @override
  Future<void> prefetch(Set<String> lines, String city) async {
    if (lines.isEmpty) return;
    final c = City.byId(city);
    await prefetchOffline(Api(city: c), {
      if (store.city == c) ...offlineLines(store),
      ...lines,
    }, cityId: city);
  }
}

// A weekly rule starts: bring up the service. If Android refuses to start it from the background, a
// plain notification asks the user to open the app, which starts it.
@pragma('vm:entry-point')
Future<void> alarmFired() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  useSavedLocale(prefs);
  final now = DateTime.now().toUtc();
  final rules = _rulesFrom(prefs);
  // The alarm is one-shot: set the next start now, so the rule keeps running with the app closed.
  await AndroidAlarmManager.initialize();
  await AlertService._scheduleNext(
    rules,
    now,
  ); // strictly after now: never this same start again
  if (!rules.any((r) => r.activeAt(now.add(const Duration(minutes: 1)))))
    return;
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'live',
      channelName: l10n.serviceLiveChannelName,
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.repeat(_tickMs),
      allowWakeLock: true,
    ),
  );
  final r = await AlertService._start();
  if (r is ServiceRequestFailure) {
    await _initNotes();
    await _notes.show(
      id: 1,
      title: l10n.serviceRuleStartsTitle,
      body: l10n.serviceRuleStartsBody,
      notificationDetails: NotificationDetails(android: _hitChannel),
    );
  }
}

@pragma('vm:entry-point')
Future<void> noteFired(int id) async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  await p.reload(); // the alarm isolate may live on with an old copy
  final raw = p.getString('$_notePrefix$id');
  if (raw == null) return;
  await p.remove('$_notePrefix$id');
  final j = jsonDecode(raw) as Map<String, dynamic>;
  await _initNotes();
  await _notes.show(
    id: id,
    title: j['title'] as String?,
    body: j['body'] as String?,
    notificationDetails: NotificationDetails(android: _hitChannel),
    payload: j['payload'] as String?,
  );
}

// Friday or Saturday 21:00: when the last bus home leaves, from today's timetable when the network
// answers, and the next evening's alarm.
@pragma('vm:entry-point')
Future<void> nudgeFired() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AndroidAlarmManager.initialize();
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // the alarm isolate may live on with an old copy
  final store = AppStore(prefs);
  await AlertService.syncNudge(store);
  final home = AlertService._home(store);
  if (!store.lastBusNudge || home == null) return;
  var body = _nudgeBody(home);
  try {
    final api = Api();
    final line = home.lines.first;
    final st = await api.lineStatic(line);
    final sched = await api.lineSchedule(line);
    final h = sched == null
        ? null
        : homeLast(
            sched,
            st,
            stopIdsNear(st, home.name, home.lat, home.lon, stopId: home.stopId),
          );
    if (h != null)
      body = l10n.serviceNudgeLastRun(line, gtfsClock(h.t), titleCase(h.from));
  } catch (_) {
    /* the general text */
  }
  await _initNotes();
  await _notes.show(
    id: _nudgeAlarmId,
    title: _nudgeTitle(DateTime.now().toUtc()),
    body: body,
    notificationDetails: NotificationDetails(android: _hitChannel),
    payload: _favsPayload,
  );
}

String _nudgeTitle(DateTime utc) => athensWall(utc).weekday == DateTime.friday
    ? l10n.serviceNudgeTitleFriday
    : l10n.serviceNudgeTitleSaturday;

String _nudgeBody(FavStop home) =>
    l10n.serviceNudgeBody(home.lines.first, titleCase(home.name));

// iOS: a notification at [utc], kept by the system; no code runs then.
Future<void> _iosAt(
  int id,
  DateTime utc,
  String title,
  String body, {
  String? payload,
}) => _notes.zonedSchedule(
  id: id,
  scheduledDate: tz.TZDateTime.from(utc, tz.UTC),
  notificationDetails: NotificationDetails(android: _hitChannel),
  androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  title: title,
  body: body,
  payload: payload,
);

@pragma('vm:entry-point')
void startCallback() => FlutterForegroundTask.setTaskHandler(RuleTask());

class RuleTask extends TaskHandler {
  final _apis =
      <
        City,
        Api
      >{}; // one per city with a rule; a line is kept under Rule.lineKey
  Api _apiOf(String city) =>
      _apis[City.byId(city)] ??= Api(city: City.byId(city));
  final _statics = <String, LineStatic>{};
  final _lives = <String, LineLive>{};
  final _due =
      <
        String,
        int
      >{}; // Unix s: when a line's next data is out (next_update_at + 2 s)
  final _offline = <String>{};
  RuleWatcher _watcher = RuleWatcher();
  final _startLeft =
      <
        String,
        int
      >{}; // stops left when the live card first showed a bus: the bar's 0 %
  final _boarding =
      <String, BoardWatch>{}; // followed trips still looking for their bus
  SharedPreferences? _prefs;
  bool _busy = false;
  String? _lastWatcherJson;
  String? _lastLiveCardKey;
  String?
  _shownId; // what the card follows, as the app last heard it (_liveKey)
  bool _shownSaid = false;
  StreamSubscription<Position>? _trip; // iOS, while the user rides: keeps the app running when the phone locks
  Position? _fix; // the trip stream's last fix
  bool _ended = false; // onDestroy ran
  bool _again = false; // the app asked for a tick while one ran
  // #60, the trip followed in the background: its line's data (apart from the rules', which drop what no rule
  // watches) and the boarding watch of its leg.
  final _tripLive = <String, LineLive>{};
  final _tripDue = <String, int>{};
  final _tripOffline = <String>{};
  TripBusWatch? _tripWatch;
  (String, int)? _tripWait;
  final _riderAlong = <String, double>{};
  final _leaveSent =
      <String, ({String vehicleId, int etaS, int atS, bool delayedNotified})>{};

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _prefs = await SharedPreferences.getInstance();
    await _initNotes();
    final saved = _prefs!.getString(_watcherKey);
    if (saved != null)
      _watcher = RuleWatcher.fromJson(
        jsonDecode(saved) as Map<String, dynamic>,
      );
    await _tick();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => _tick();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _ended = true; // a tick still running must not show the card again
    try {
      await _shown(null);
    } finally {
      await _holdLocation(false);
      if (Platform.isIOS) await LiveCard.end();
    }
  }

  // The task's data from the app: "tick" when a ride was set while the service already ran, so the trip
  // stream starts while the app is still in front (iOS will not start it after the lock).
  @override
  Future<void> onReceiveData(Object data) async {
    final p = _prefs;
    if (data != _tickNow || p == null)
      return; // before onStart: its own first tick comes anyway
    if (Platform.isIOS) {
      // The stream first, outside the polling (a tick may wait on the network while the user locks).
      await p.reload();
      final now = DateTime.now().toUtc();
      final stopped = _stopped(p, now.millisecondsSinceEpoch ~/ 1000);
      await _ensureTrip(
        _rulesFrom(p)
            .where((r) => r.activeAt(now) && !stopped.contains(r.id))
            .toList(),
        trip: loadTrip(p) != null,
      );
    }
    if (_busy) {
      _again =
          true; // the running tick may have read the rules before the new ride
    } else {
      unawaited(_tick());
    }
  }

  // iOS: the trip stream while a ride is active. When it starts the app is in front, so the card shows at
  // once, before the polling, which may outlast a lock (iOS starts a Live Activity only from the front).
  // A trip followed in the background ([trip], #60) holds the stream too; its own tick shows its card.
  Future<void> _ensureTrip(List<Rule> active, {bool trip = false}) async {
    if (!await _holdLocation(
      (trip || ridesAlong(active)) && await AlertService._canLocate(),
    ))
      return;
    if (trip) return;
    final r = active.where((r) => r.live && rideKind(r)).firstOrNull;
    if (r == null) return;
    final shown = await LiveCard.show(
      id: _serviceId,
      title: l10n.serviceTripTitle(r.line),
      text: l10n.serviceTripText(titleCase(r.stopName)),
      stale: l10n.serviceLiveStale,
      ruleId: r.id,
      open: rulePayload(r.id),
    );
    await _shown(shown ? r.id : null);
  }

  // The app hears what the one card follows (AlertService.live): saved for when it opens, and told now if it runs.
  Future<void> _shown(String? id, {String? key}) async {
    if (!_shownSaid || id != _shownId) {
      final p = _prefs;
      if (p == null) return;
      final saved = await (id == null
          ? p.remove(_liveKey)
          : p.setString(_liveKey, id));
      if (!saved) return; // the next tick retries the same card
      _shownSaid = true;
      _shownId = id;
      FlutterForegroundTask.sendDataToMain(_liveMsg);
    }
    _lastLiveCardKey = id == null ? null : key;
  }

  // iOS: start or stop the trip stream (trip_location.dart). Its fixes also serve the followed trip.
  // true when it started now.
  Future<bool> _holdLocation(bool want) async {
    if (want && _trip == null && !_ended) {
      // An error (location services off, permission taken back) ends it: the next tick starts it again.
      late final StreamSubscription<Position> sub;
      void drop([Object? _]) {
        if (_trip != sub) return;
        sub.cancel();
        _trip = null;
      }

      sub = _trip =
          Geolocator.getPositionStream(locationSettings: tripLocationSettings())
              .listen(
                (p) => _fix = p,
                onError: drop,
                onDone: drop,
                cancelOnError: false,
              );
      return true;
    } else if (!want && _trip != null) {
      await _trip!.cancel();
      _trip = null;
      _fix = null;
    }
    return false;
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      final p = _prefs!;
      await p.reload(); // the app may have changed the rules
      useSavedLocale(p); // or the language
      final now = DateTime.now().toUtc();
      final nowS = now.millisecondsSinceEpoch ~/ 1000;
      // "Σταμάτα" pressed on the card since the last tick: that rule stops until later today.
      final rules = _rulesFrom(p);
      final ended = await LiveCard.takeEnded();
      if (ended.isNotEmpty) {
        for (final r in rules) {
          if (ended.contains(r.id))
            await p.setInt('$_stoppedPrefix${r.id}', stopUntilS(r, now));
        }
      }
      final stopped = _stopped(p, nowS);
      final all = rules
          .where(
            (r) =>
                r.activeAt(now) &&
                !stopped.contains(r.id) &&
                serviceWatches(r, ios: Platform.isIOS),
          )
          .toList();
      // #60: the trip followed in the background; «Σταμάτα» on its card ends it, and so does a trip left over
      // from an app that was killed long ago.
      var trip = await readSavedTrip();
      if (trip != null &&
          (ended.contains(trip.ruleId) || tripLeftOver(trip, nowS))) {
        final cleared = ended.contains(trip.ruleId)
            ? await endSavedTrip(trip.id)
            : await commitTripTick(trip, null);
        trip = await readSavedTrip();
        if (cleared && trip == null && Platform.isIOS) await LiveCard.end();
      }
      if (all.isEmpty && trip == null) {
        await _shown(null);
        await FlutterForegroundTask.stopService();
        return;
      }
      // Followed trips: the bus each rides, once found; the keys of ended rules go.
      final ids = {for (final r in rules) r.id};
      for (final k
          in p.getKeys().where((k) => k.startsWith(_boardedPrefix)).toList()) {
        if (!ids.contains(k.substring(_boardedPrefix.length)))
          await p.remove(k);
      }
      final boarded = {
        for (final r in all) r.id: ?p.getString('$_boardedPrefix${r.id}'),
      };
      final looking = lookingRules(all, boarded);
      _boarding.removeWhere((id, _) => !looking.any((r) => r.id == id));
      final active = watchedRules(all, boarded);
      final activeIds = {for (final r in active) r.id};
      _riderAlong.removeWhere(
        (k, _) => k.startsWith('trip:')
            ? trip == null || k != 'trip:${trip.id}'
            : !activeIds.contains(k),
      );
      _leaveSent.removeWhere((id, _) => !activeIds.contains(id));
      final needsDynamicLeave = active.any(
        (r) => r.kind == RuleKind.leave && r.dynamicWalk,
      );
      await _holdLocation(
        (ridesAlong(active) || trip != null || needsDynamicLeave) &&
            await AlertService._canLocate(),
      );
      if (Platform.isIOS) await _ensureTrip(all, trip: trip != null);
      final byKey = {for (final r in all) r.lineKey: r};
      final lines = byKey.keys.take(maxLines).toSet();
      _lives.removeWhere((l, _) => !lines.contains(l));
      final dueLines = [
        for (final line in lines)
          if (nowS >= (_due[line] ?? 0)) line,
      ];
      if (dueLines.isNotEmpty) {
        await Future.wait(
          dueLines.map((line) async {
            final api = _apiOf(byKey[line]!.city), id = byKey[line]!.line;
            try {
              _statics[line] ??= await api.lineStatic(id);
              final l = _lives[line] = await api.live(id);
              _offline.remove(line);
              final done = api.nowS; // a slow answer must not shorten the gap
              _due[line] = max(l.nextUpdateAt + 1 + _rng.nextInt(3), done + 5);
            } catch (_) {
              _offline.add(line);
              _due[line] = api.nowS + 20;
              if (!_lives.containsKey(line)) {
                final saved = await api.savedLive(id);
                if (saved != null) _lives[line] = saved;
              }
            }
          }),
        );
      }
      final lives = {for (final l in lines) l: ?_lives[l]};
      final devicePos = (ridesAlong(active) || needsDynamicLeave)
          ? await _devicePosition()
          : null;
      final mePt =
          devicePos != null &&
              freshFix(devicePos, DateTime.now().toUtc()) != null
          ? (devicePos.latitude, devicePos.longitude)
          : null;
      final deviceProgress = _deviceProgressFromPos(active, devicePos);
      // Dynamic leave estimates: recompute walk from live GPS, stop once within 50 m of the stop.
      final leaveEstimates = <String, DynamicLeaveEstimate>{};
      for (final r in active.toList()) {
        if (r.kind != RuleKind.leave) continue;
        final st = _statics[r.lineKey];
        final stopInfo = st?.stops[r.stopId];
        final stopPt = stopInfo == null ? null : (stopInfo.lat, stopInfo.lon);
        final lineLive = lives[r.lineKey];
        Vehicle? bestV;
        int? bestEta;
        if (st != null && lineLive != null && r.stopIndex >= 0) {
          for (final v in lineLive.vehicles) {
            if (v.variant != r.variant) continue;
            if (r.vehicle != null && v.id != r.vehicle) continue;
            final age = nowS - v.positionAt;
            if (age < 0 || age > maxProjectedGpsAgeS) continue;
            final e = etaSeconds(st, v, r.stopIndex, nowS);
            if (e == null) continue;
            if (bestEta == null || e < bestEta) {
              bestEta = e;
              bestV = v;
            }
          }
        }
        int? timetableEta;
        if (bestEta == null && st != null && r.stopIndex >= 0) {
          try {
            final sched = await _apiOf(r.city).cachedSchedule(r.line);
            final variant = st.variants[r.variant];
            final deps = sched == null || variant == null
                ? null
                : departuresFor(sched, variant);
            if (deps != null) {
              final w = athensWall(now);
              final wallS = w.hour * 3600 + w.minute * 60 + w.second;
              timetableEta = plannedEtas(
                deps,
                st,
                r.variant,
                r.stopIndex,
                wallS,
                byStop: true,
              ).firstOrNull;
            }
          } catch (_) {
            /* no cached schedule */
          }
        }
        final est = evaluateDynamicLeave(
          rule: r,
          nowS: nowS,
          me: mePt,
          stopPt: stopPt,
          vehicleEtaS: bestEta,
          vehiclePositionAt: bestV?.positionAt,
          timetableEtaS: timetableEta,
          observedDelayS: bestV?.delayS,
        );
        if (est == null) continue;
        if (r.dynamicWalk && est.atStop) {
          await p.setInt('$_stoppedPrefix${r.id}', stopUntilS(r, now));
          all.removeWhere((x) => x.id == r.id);
          active.removeWhere((x) => x.id == r.id);
          _leaveSent.remove(r.id);
          continue;
        }
        leaveEstimates[r.id] = est;
      }
      await _look(p, looking, lives, nowS);
      // A rule that alerted once and follows its bus: past the stop, lost for 3′ or 20′ after the alert, it
      // stops as «Σταμάτα» does (the card goes with it).
      for (final MapEntry(key: id, value: lock)
          in _watcher.follow(active, _statics, lives, nowS).entries) {
        final until = lockStopUntilS(
          active.firstWhere((x) => x.id == id),
          lock,
        );
        if (until <= nowS)
          continue; // left over from a past day: today's run is not stopped
        await p.setInt('$_stoppedPrefix$id', until);
        all.removeWhere((x) => x.id == id);
        active.removeWhere((x) => x.id == id);
        _leaveSent.remove(id);
        leaveEstimates.remove(id);
      }
      final found = _watcher.check(
        active,
        _statics,
        lives,
        nowS,
        deviceProgress: deviceProgress,
      );
      final hits = firstHits(found, active);
      for (final h in found) {
        if (!hits.contains(h)) _watcher.unfire(h);
      }
      for (final h in hits) {
        final r = active.firstWhere((x) => x.id == h.ruleId);
        // "Είμαι μέσα" is one ride: done once it fired, or the bus's next run would fire it again.
        if (r.kind == RuleKind.ride)
          await p.setInt('$_stoppedPrefix${r.id}', r.untilS ?? nowS + 3 * 3600);
        if (r.kind == RuleKind.leave && !h.late && h.etaS != null) {
          _leaveSent[r.id] = (
            vehicleId: h.vehicleId,
            etaS: h.etaS!,
            atS: nowS,
            delayedNotified: false,
          );
        }
        final (title, body) = ruleHitText(r, h, r.stopName);
        final lineEst = _offline.contains(r.lineKey);
        await _notes.show(
          id:
              '${r.city}|${h.late ? 'late|${h.vehicleId}' : h.vehicleId}'
                  .hashCode &
              0x7fffffff, // the delay alert must not replace the arrival; two cities may share a bus id
          title: title,
          body: lineEst ? '$body · ${l10n.serviceOfflineEstimate}' : body,
          notificationDetails: NotificationDetails(android: _hitChannel),
          payload: _openPayload(
            r,
            h.vehicleId,
            _statics[r.lineKey]?.stops[r.stopId],
            lives[r.lineKey],
          ),
        );
        // A stop alert without «Για κάθε λεωφορείο»: the first bus only (after the notification is out, so a
        // failed one is not lost with the rule). Without a card it stops now as «Σταμάτα» does; with one, the card
        // follows that bus to the stop first (follow above ends it).
        switch (afterHit(r, h)) {
          case AfterHit.stop:
            await p.setInt('$_stoppedPrefix${r.id}', stopUntilS(r, now));
          case AfterHit.lock:
            _watcher.lock(h, nowS);
          case AfterHit.keep:
            break;
        }
      }
      // Single quiet update if the bus delays by >= 3′ after leaveNow fired.
      for (final r in active) {
        final sent = _leaveSent[r.id];
        if (sent == null || sent.delayedNotified || r.kind != RuleKind.leave)
          continue;
        final st = _statics[r.lineKey];
        final v = lives[r.lineKey]?.vehicles
            .where((x) => x.id == sent.vehicleId)
            .firstOrNull;
        if (st == null || v == null || nowS - v.positionAt > maxFixAgeS)
          continue;
        final curEta = etaSeconds(st, v, r.stopIndex, nowS);
        if (curEta == null) continue;
        final slip = leaveDelaySlipS(
          initialEtaS: sent.etaS,
          initialAtS: sent.atS,
          currentEtaS: curEta,
          nowS: nowS,
          alreadyNotified: sent.delayedNotified,
        );
        if (slip == null) continue;
        _leaveSent[r.id] = (
          vehicleId: sent.vehicleId,
          etaS: sent.etaS,
          atS: sent.atS,
          delayedNotified: true,
        );
        await _notes.show(
          id: 'leave_delay|${r.id}|${sent.vehicleId}'.hashCode & 0x7fffffff,
          title: l10n.ruleLeaveDelayedTitle(r.line, (slip / 60).round()),
          body: l10n.ruleLeaveDelayedBody(titleCase(r.stopName), mins(curEta)),
          notificationDetails: NotificationDetails(android: _quietChannel),
          payload: _openPayload(
            r,
            sent.vehicleId,
            st.stops[r.stopId],
            lives[r.lineKey],
          ),
        );
      }
      final watcherJson = jsonEncode(_watcher.toJson());
      if (watcherJson != _lastWatcherJson) {
        _lastWatcherJson = watcherJson;
        await p.setString(_watcherKey, watcherJson);
      }
      // A followed trip's card wins over an alert's (one card, the service's notification).
      if (trip != null && await _tripTick(trip, nowS)) return;
      if (all.isEmpty) {
        await _shown(null);
        await FlutterForegroundTask.stopService(); // the trip ended, and no alert runs
        return;
      }
      // iOS: the card is the trip's (a ride first); a stop alert's card would freeze after the lock.
      final cards = active
          .where((r) => r.live && (!Platform.isIOS || ridesAlong([r])))
          .toList();
      await _updateLive(
        cards,
        lives,
        nowS,
        looking: looking,
        locks: _watcher.locks,
        deviceProgress: deviceProgress,
        leaveEstimates: leaveEstimates,
      );
    } finally {
      _busy = false;
      if (_again && !_ended) {
        _again = false;
        unawaited(_tick());
      }
    }
  }

  // #60: one tick of the trip followed in the background. The phone's fix, whether it rides the bus of this
  // leg (BoardWatch, as for «Πες μου πότε να κατέβω»), the next bus at the stop (live, else the stored timetable)
  // and the stops left; then the stage moves on (tripStep) if its snapshot is still current, the moments
  // vibrate once each, and the card shows the stage now. false: the trip is over (stopped, or arrived a while ago).
  Future<bool> _tripTick(SavedTrip trip, int nowS) async {
    if (_ended) return false;
    final base = trip;
    final run = trip.run;
    // The Προαστιακός train the trip waits for or walks to, as the live board has it now (late, cancelled).
    if (run.phase != TripPhase.arrived) {
      final api = _apiOf(trip.city);
      final s = await readTrain(
        trip.steps,
        run.leg,
        run.phase == TripPhase.ride,
        nowS: nowS,
        liveAt: trip.liveAt,
        suburban: api.suburban,
        board: api.railDepartures,
      );
      if (s != null) trip = trip.copyWith(steps: s, liveAt: nowS);
    }
    if (run.phase == TripPhase.arrived) {
      final at = trip.arrivedAt ?? nowS;
      if (nowS - at >= arrivedHoldS) {
        if (!await commitTripTick(base, null)) {
          return await readSavedTrip() != null;
        }
        if (Platform.isIOS) await LiveCard.end();
        return false;
      }
      final next = trip.arrivedAt == null ? trip.copyWith(arrivedAt: at) : trip;
      if (!await commitTripTick(base, next)) {
        return await readSavedTrip() != null;
      }
      await _showTrip(next, run, TripTick(now: nowS));
      return true;
    }
    final s = trip.steps[run.leg], leg = trip.plan.legs[run.leg];
    // No place to reach: GPS cannot say when it is reached, the timetable does (as the app).
    final pos =
        (s.kind == StepKind.walk ? walkTarget(s, trip.to) : s.toAt) == null
        ? null
        : await _devicePosition();
    final fix = pos == null ? null : tripLocationSample(pos);
    final walkRide = run.phase == TripPhase.walk
        ? trip.steps
              .skip(run.leg + 1)
              .where((x) => x.kind != StepKind.walk)
              .firstOrNull
        : null;
    final busStep = s.kind == StepKind.bus
        ? s
        : (walkRide != null && walkRide.kind == StepKind.bus ? walkRide : null);
    final d = busStep != null && busStep.line != null
        ? await _tripData(trip.city, busStep.line!, nowS)
        : null;
    nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final me = fix != null && freshTripSample(fix, nowS) ? fix.at : null;
    int? eta, left;
    RiderProgress? riderProgress;
    var onLine = false, busPassed = false, holdBusWait = false;
    var bus = trip.bus;
    final waiting = d != null && run.phase == TripPhase.wait;
    final key = waiting ? (trip.id, run.leg) : null;
    if (_tripWait != key) {
      _tripWait = key;
      _tripWatch = waiting ? TripBusWatch() : null;
    }
    if (d != null) {
      if (run.phase == TripPhase.walk && busStep != null) {
        eta = stepBusEta(
          busStep,
          nowS: nowS,
          st: d.st,
          live: d.live,
          schedule: d.sched,
        );
      } else if (waiting) {
        eta = stepBusEta(
          s,
          nowS: nowS,
          st: d.st,
          live: d.live,
          schedule: d.sched,
        );
        final observed = _tripWatch!.observe(
          s,
          leg,
          now: nowS,
          fix: fix,
          st: d.st,
          live: d.live,
        );
        onLine = observed.boarded;
        busPassed = observed.passed;
        holdBusWait = observed.holdWait;
        if (observed.vehicle case final id?) bus = '${run.leg}|$id';
      } else {
        final id = bus != null && bus.startsWith('${run.leg}|')
            ? bus.substring(bus.indexOf('|') + 1)
            : null;
        if (id != null) {
          left = stepStopsLeft(s, id, nowS: nowS, st: d.st, live: d.live);
          if (me != null) onLine = stillOnBus(id, me, d.live, nowS);
        }
        if (d.st != null && s.variant != null && me != null && pos != null) {
          riderProgress = RiderProgress.estimate(
            staticLine: d.st!,
            variantId: s.variant!,
            position: me,
            accuracyM: pos.accuracy,
            targetStopIdx: s.j,
            previousAlongM: _riderAlong['trip:${trip.id}'],
            speedMps: pos.speed,
          );
          if (riderProgress != null) {
            _riderAlong['trip:${trip.id}'] = riderProgress.alongM;
            left ??= riderProgress.stopsLeft;
          }
        }
      }
    }
    final tick = TripTick(
      now: nowS,
      me: me,
      onLine: onLine,
      busEtaS: eta,
      stopsLeft: left,
      riderProgress: riderProgress,
      busPassed: busPassed,
      holdBusWait: holdBusWait,
      cancelled: cancelledSteps(trip.steps),
    );
    final r = tripStep(trip.plan, run, tick);
    var next = trip;
    if (!identical(r.run, run) || bus != trip.bus) {
      next = trip.copyWith(run: r.run, bus: bus);
    }
    if (r.run.phase == TripPhase.arrived && next.arrivedAt == null) {
      next = next.copyWith(arrivedAt: nowS);
    }
    // GPS and network I/O run outside the store lock. Discard the whole
    // observation if the app changed any input while it was in flight.
    if (!await commitTripTick(base, next)) {
      _tripWait = null;
      _tripWatch = null;
      return await readSavedTrip() != null;
    }
    for (final k in r.run.fired.difference(run.fired)) {
      final m = TripMoment.values.asNameMap()[k.substring(k.indexOf(':') + 1)];
      if (m == null ||
          !tripMomentAudible(m, k, r.run, alightMuted: next.alightMuted)) {
        continue;
      }
      final sourceLeg = int.tryParse(k.substring(0, k.indexOf(':')));
      final t = tripMomentText(
        l10n,
        next,
        m,
        r.run,
        tick,
        sourceLeg: sourceLeg,
        estimated: d?.estimated ?? false,
      );
      await _notes.show(
        id: 'trip|${trip.id}|$k'.hashCode & 0x7fffffff,
        title: t.title,
        body: t.body,
        notificationDetails: NotificationDetails(android: _hitChannel),
        payload: next.payload,
      );
    }
    // Show the stage committed by this tick.
    await _showTrip(
      next,
      r.run,
      TripTick(
        now: nowS,
        me: me,
        busEtaS: r.run.sameStage(run) ? eta : null,
        cancelled: cancelledSteps(next.steps),
      ),
      estimated: d?.estimated ?? false,
    );
    return true;
  }

  Future<Position?> _devicePosition() async {
    final current = _fix;
    if (current != null && freshFix(current, DateTime.now().toUtc()) != null)
      return current;
    try {
      if (!await AlertService._canLocate()) return null;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      _fix = pos;
      return pos;
    } catch (_) {
      return null;
    }
  }

  Map<String, RiderProgress> _deviceProgressFromPos(
    List<Rule> rules,
    Position? p,
  ) {
    final rides = rules
        .where((r) => r.kind == RuleKind.ride && r.vehicle != null)
        .toList();
    if (rides.isEmpty ||
        p == null ||
        freshFix(p, DateTime.now().toUtc()) == null)
      return const {};
    final out = <String, RiderProgress>{};
    for (final r in rides) {
      final st = _statics[r.lineKey];
      if (st == null) continue;
      final progress = RiderProgress.estimate(
        staticLine: st,
        variantId: r.variant,
        position: (p.latitude, p.longitude),
        accuracyM: p.accuracy,
        targetStopId: r.stopId,
        targetStopIdx: r.stopIndex >= 0 ? r.stopIndex : null,
        previousAlongM: _riderAlong[r.id],
        speedMps: p.speed,
      );
      if (progress != null) {
        out[r.id] = progress;
        _riderAlong[r.id] = progress.alongM;
      }
    }
    return out;
  }

  // The trip's bus line: its stops (kept), its buses when their data is due, today's timetable (the offline pack
  // saved it, so it answers without a network). A failed live fetch keeps the last known/saved position marked
  // as estimated while the timetable leads.
  Future<
    ({
      LineStatic? st,
      LineLive? live,
      Map<String, dynamic>? sched,
      bool estimated,
    })
  >
  _tripData(String city, String line, int nowS) async {
    final api = _apiOf(city);
    final key = city == 'athens' ? line : '$city:$line';
    try {
      _statics[key] ??= await api.lineStatic(line);
    } catch (_) {
      /* not saved: no stop ids, the plan's times lead */
    }
    if (nowS >= (_tripDue[key] ?? 0)) {
      try {
        final l = _tripLive[key] = await api.live(line);
        _tripOffline.remove(key);
        _tripDue[key] = max(
          l.nextUpdateAt + 2,
          DateTime.now().millisecondsSinceEpoch ~/ 1000 + 5,
        );
      } catch (_) {
        _tripOffline.add(key);
        if (!_tripLive.containsKey(key)) {
          final saved = await api.savedLive(line).catchError((_) => null);
          if (saved != null) _tripLive[key] = saved;
        }
        _tripDue[key] = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20;
      }
    }
    final live = _tripLive[key];
    final lagging = live == null || (nowS - live.updatedAt > maxFixAgeS);
    final estimated = _tripOffline.contains(key) || lagging;
    final schedule = await api.cachedSchedule(line);
    return (
      st: _statics[key],
      live: live,
      sched: schedule,
      estimated: estimated,
    );
  }

  // The trip's card: the stage now (trip_bg.dart tripCardText). The same card again is not sent (iOS limits how
  // often a Live Activity updates). Without a location stream iOS may suspend the app;
  // ActivityKit marks the last stage stale until execution resumes.
  Future<void> _showTrip(
    SavedTrip t,
    TripRun run,
    TripTick tick, {
    bool estimated = false,
  }) async {
    if (_ended || _again) return;
    final c = tripCardText(l10n, t, run, tick, estimated: estimated);
    final key = '${t.id}|${c.title}|${c.text}|${c.chip}|$estimated';
    if (key == _lastLiveCardKey) return;
    final shown = await LiveCard.show(
      id: _serviceId,
      title: c.title,
      text: c.text,
      sub: estimated ? l10n.serviceOffline : null,
      chip: c.chip,
      endLabel: l10n.tripStopBtn,
      stale: l10n.serviceLiveStale,
      ruleId: t.ruleId,
      open: t.payload,
    );
    await _shown(shown ? t.ruleId : null, key: key);
  }

  // Followed trips: the phone now, and the buses of each trip's direction moved on to now. A bus the
  // phone rides becomes the trip's bus: the ride alert of that bus from the next tick.
  Future<void> _look(
    SharedPreferences p,
    List<Rule> looking,
    Map<String, LineLive> lives,
    int nowS,
  ) async {
    if (looking.isEmpty) return;
    Pt? me = freshFix(_fix, DateTime.now().toUtc());
    if (me == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        me = (pos.latitude, pos.longitude);
      } catch (_) {
        return; // no fix this tick: the watch keeps what it has (a long gap starts it again)
      }
    }
    for (final r in looking) {
      final buses = [
        for (final v in lives[r.lineKey]?.vehicles ?? const <Vehicle>[])
          if (v.variant == r.variant && nowS - v.positionAt <= 180) v,
      ];
      final id = (_boarding[r.id] ??= BoardWatch()).add(nowS, me, buses);
      if (id == null) continue;
      _boarding.remove(r.id);
      await p.setString('$_boardedPrefix${r.id}', id);
      await _notes.show(
        id: 'board|${r.id}'.hashCode & 0x7fffffff,
        title: l10n.serviceBoardedTitle(r.line),
        body: l10n.serviceOneStopBefore(titleCase(r.stopName)),
        notificationDetails: NotificationDetails(android: _hitChannel),
      );
    }
  }

  // The one live card (live_pick.dart): a ride first (a followed trip still looking for its bus is one), else the
  // stop alert whose bus comes soonest — "040 · Πανεπιστήμιο σε 3′", "φτάνει 8:56 · 2 στάσεις · στην ώρα του", and
  // a bar from where it was when the card first showed it. The minutes round as in the app (`mins`). A rule that
  // alerted once ([locks]) shows only the bus that fired it, and keeps the card while that bus is lost. A tap opens
  // that bus, or the rule ('rule:<id>') while no bus is known.
  Future<void> _updateLive(
    List<Rule> rules,
    Map<String, LineLive> lives,
    int nowS, {
    List<Rule> looking = const [],
    Map<String, HitLock> locks = const {},
    Map<String, RiderProgress> deviceProgress = const {},
    Map<String, DynamicLeaveEstimate> leaveEstimates = const {},
  }) async {
    // iOS: a Live Activity only while the trip stream keeps the app running; otherwise it would freeze
    // on the lock screen once iOS suspends the app (#37).
    if (_ended || _again) return; // a newer set of rules is already queued
    if (Platform.isIOS && _trip == null) {
      await _shown(null);
      return LiveCard.end();
    }
    final arrs = <String, List<Arrival>>{};
    for (final r in rules) {
      final st = _statics[r.lineKey], live = lives[r.lineKey];
      final lock = locks[r.id];
      final rider = deviceProgress[r.id];
      final deviceArrival = rider == null || r.vehicle == null
          ? null
          : Arrival(
              line: r.line,
              variant: r.variant,
              headsign: st?.variants[r.variant]?.headsign ?? '',
              vehicleId: r.vehicle!,
              etaS: rider.etaS,
              stopsLeft: rider.stopsLeft,
              delayS: null,
              positionAt: nowS,
              estimate: true,
            );
      arrs[r.id] = deviceArrival != null
          ? [deviceArrival]
          : st == null || live == null
          ? const <Arrival>[]
          : arrivalsAt(r.stopId, {r.line: st}, {r.line: live}, nowS)
                .where(
                  (a) =>
                      a.variant == r.variant &&
                      (r.vehicle == null || a.vehicleId == r.vehicle),
                )
                .where((a) => lock == null || a.vehicleId == lock.vehicleId)
                .toList();
    }
    final id = pickLive([
      for (final r in rules)
        // A locked rule whose bus is lost for now is at its stop: it keeps the card, never another bus's.
        (
          id: r.id,
          ride: rideKind(r),
          etaS:
              arrs[r.id]!.firstOrNull?.etaS ??
              (locks.containsKey(r.id) ? 0 : null),
        ),
      for (final r in looking)
        if (r.live) (id: r.id, ride: true, etaS: null),
    ], current: _shownId);
    if (id == null) {
      await _shown(null);
      if (Platform.isIOS) return LiveCard.end();
      await FlutterForegroundTask.updateService(
        notificationTitle: l10n.appName,
        notificationText: l10n.serviceIdleText,
      );
      return;
    }
    String title, text;
    String? sub, chip, open;
    var progress = -1;
    final endLabel = l10n.serviceStop;
    final r = rules.where((x) => x.id == id).firstOrNull;
    if (r == null) {
      final b = looking.firstWhere(
        (x) => x.id == id,
      ); // a followed trip looking for its bus
      title = l10n.serviceTripTitle(b.line);
      text = l10n.serviceTripText(titleCase(b.stopName));
      open = rulePayload(b.id);
    } else {
      final st = _statics[r.lineKey], live = lives[r.lineKey];
      final lock = locks[r.id], arr = arrs[r.id]!;
      final lineOffline = _offline.contains(r.lineKey);
      final est =
          lineOffline ||
          (arr.isNotEmpty &&
              (arr.first.estimate || nowS - arr.first.positionAt > maxFixAgeS));
      sub = est ? l10n.serviceOffline : 'live';
      title = '${r.line} · ${titleCase(r.stopName)}';
      if (arr.isEmpty && lock != null) {
        // The bus it alerted for is not listed now (a GPS gap, or at the stop): the card stays on that bus,
        // never another one and never «no bus yet». A card it shows already stays as it is; else line and stop.
        if (_shownId == r.id && _lastLiveCardKey != null) return;
        text = '';
        open = _openPayload(r, lock.vehicleId, st?.stops[r.stopId], live);
      } else if (arr.isEmpty) {
        text = l10n.serviceNoBusYet;
        open = rulePayload(r.id);
      } else {
        final a = arr.first;
        final left = a.stopsLeft;
        final d = a.delayS ?? 0;
        final late = d >= lateDelayThresholdS
            ? '+${(d / 60).round()}′'
            : d <= earlyDelayThresholdS
            ? '−${(-d / 60).round()}′'
            : l10n.commonOnTime;
        final stop = titleCase(r.stopName);
        final at = athensWall(
          DateTime.fromMillisecondsSinceEpoch(
            (nowS + a.etaS) * 1000,
            isUtc: true,
          ),
        );
        final tilde = est ? '~' : '';
        final leaveEst = r.kind == RuleKind.leave ? leaveEstimates[r.id] : null;
        if (leaveEst != null) {
          final isFresh = leaveEst.confidence == LeaveConfidence.live;
          sub = isFresh ? 'live' : l10n.serviceOffline;
          title = '${r.line} · ${leaveCountdownText(leaveEst, l10n)}';
          chip = leaveEst.leaveNow
              ? l10n.commonNow
              : isFresh
              ? '${max(1, (leaveEst.midS / 60).round())}′'
              : '${max(0, leaveEst.lowMin)}–${max(max(0, leaveEst.lowMin), leaveEst.highMin)}′';
        } else {
          title = a.etaS < 45
              ? l10n.serviceArrivingNow(r.line, stop)
              : l10n.serviceArrivingIn(r.line, stop, '$tilde${mins(a.etaS)}');
          chip = '$tilde${mins(a.etaS)}';
        }
        text = [
          if (a.etaS >= 45)
            l10n.serviceArrivesAt(
              '$tilde${at.hour}:${at.minute.toString().padLeft(2, '0')}',
            ),
          if (left != null)
            left == 1 ? l10n.serviceNextStop : l10n.stopsCount(left),
          if (est) l10n.serviceOfflineEstimate else late,
        ].join(' · ');
        open = _openPayload(r, a.vehicleId, st?.stops[r.stopId], live);
        if (left != null) {
          final start = _startLeft[a.vehicleId] ??= left + 1;
          progress = (100 * (start - left) / start).round();
        }
      }
    }
    final cardKey = '$title|$text|$sub|$progress|$chip|$id|$open';
    if (cardKey == _lastLiveCardKey) return;
    final shown = await LiveCard.show(
      id: _serviceId,
      title: title,
      text: text,
      sub: sub,
      progress: progress,
      chip: chip,
      endLabel: endLabel,
      stale: l10n.serviceLiveStale,
      ruleId: id,
      open: open,
    );
    await _shown(shown ? id : null, key: cardKey);
  }
}
