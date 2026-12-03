// Alerts with the app closed. While a rule is active, an Android foreground service polls the rule's
// lines as the contract allows (~30 s), fires a notification per trip (RuleWatcher) and keeps an ongoing
// "live" notification with the bus's progress to the stop, recounted every 10 s so it agrees with the
// app. "Σταμάτα" on that card stops the rule for today (a one-off rule for good). Tapping either
// notification opens the app on the bus, with the stop behind it. A weekly rule's next start is an exact alarm that starts the
// service. No push server is needed: the phone does the watching (the bot's web push stays for the site).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:live_card/live_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide NotificationVisibility;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'trip_location.dart';
import '../core/athens_time.dart';
import '../core/board.dart';
import '../core/geo.dart';
import '../core/last_bus.dart';
import '../core/eta.dart';
import '../core/city.dart';
import '../core/models.dart';
import '../core/rules.dart';
import '../data/api.dart' hide Place;
import '../data/live.dart' show stopIdsNear;
import '../data/store.dart';
import '../l10n/l10n.dart';
import '../ui/map_sel.dart' show showFavs;
import '../ui/widgets.dart' show mins, titleCase;

const _watcherKey = 'watcher_v1';
const _alarmId = 4242;
const _nudgeAlarmId = 4343; // Friday and Saturday evening: «το τελευταίο προς το σπίτι»
const _noteAlarmBase = 5000; // notifications at a time (not a bus): alarm ids from here
const _notePrefix = 'timenote_v1.'; // + alarm id → {"title", "body", "payload"}
const _noteNextKey = 'timenote_next_v1'; // the next alarm id after _noteAlarmBase
const _favsPayload = 'tab:favs'; // a tap opens Αγαπημένα
const _tickNow = 'tick'; // app → service: run a tick now
// iOS runs no code at an alarm: ready notifications, set ahead and renewed each time the app opens.
// Ids above the Android note alarms (_noteAlarmBase + up to 100000).
const _iosStartBase = 200000, _iosStarts = 40; // weekly rule starts of the next two weeks
const _iosNudgeBase = 200100, _iosNudges = 4; // two Fridays and two Saturdays
const _tickMs = 10000; // the card is recounted this often; each line is polled when its data is due
const _serviceId = 7; // also the id of the service's notification, which the live card replaces
const _boardedPrefix = 'boarded_v1.'; // + rule id → the vehicle a followed trip («Πες μου πότε να κατέβω») rides
const _locationKey = 'service_location_v1'; // the running service may read the location
const _stoppedPrefix = 'stopped_v1.'; // + rule id → until (Unix s): stopped from the card ("Σταμάτα"). One key
// per rule, so the app (resume) and the service (stop) never overwrite each other's entries.
final _notes = FlutterLocalNotificationsPlugin();

// The channel's name and description are read when a notification is shown: in the device's language then.
AndroidNotificationDetails get _hitChannel => AndroidNotificationDetails('hits', l10n.serviceHitChannelName,
    channelDescription: l10n.serviceHitChannelDescription,
    importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.reminder, icon: 'ic_stat_bus');

Future<void> _initNotes({void Function(String payload)? onOpen}) => _notes.initialize(
      // iOS: no permission question at launch; ensurePermissions asks when an alert is first set.
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestSoundPermission: false, requestBadgePermission: false),
      ),
      onDidReceiveNotificationResponse: onOpen == null ? null : (r) => r.payload == null ? null : onOpen(r.payload!),
    );

// What a tapped notification opens: the bus on its way to the rule's stop.
// The bus's place and variant then: the map centres on it even outside the tiles it has loaded.
typedef OpenBus = ({String line, String vehicleId, String stop, double lat, double lon, double? busLat, double? busLon, String? variant, String city});

String _openPayload(Rule r, String vehicleId, StopInfo? at, LineLive? live) {
  final v = live?.vehicles.where((x) => x.id == vehicleId).firstOrNull;
  return jsonEncode({
    'line': r.line, 'vehicle': vehicleId, 'stop': r.stopName, 'lat': at?.lat ?? 0, 'lon': at?.lon ?? 0,
    'busLat': v?.lat, 'busLon': v?.lon, 'variant': v?.variant ?? r.variant, 'city': r.city,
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
    );
  } catch (_) {
    return null;
  }
}

Set<String> _stopped(SharedPreferences p, int nowS) => stoppedIds([
      for (final k in p.getKeys())
        if (k.startsWith(_stoppedPrefix)) '${k.substring(_stoppedPrefix.length)}|${p.getInt(k)}',
    ], nowS);

List<Rule> _rulesFrom(SharedPreferences p) {
  final raw = p.getString(stateKey);
  if (raw == null) return [];
  try {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return [for (final r in j['rules'] as List? ?? const []) Rule.fromJson(r as Map<String, dynamic>)];
  } catch (_) {
    return [];
  }
}

class AlertService {
  /// [onOpen] gets a tapped notification's bus: from the live card, from an alert, or the one that
  /// launched the app.
  static Future<void> init(AppStore store, {required void Function(OpenBus) onOpen}) async {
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
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(eventAction: ForegroundTaskEventAction.repeat(_tickMs), allowWakeLock: true),
    );
    void open(String? payload) {
      if (payload == _favsPayload) showFavs();
      if (parseOpen(payload) case final o?) onOpen(o);
    }

    await _initNotes(onOpen: open);
    LiveCard.onOpen(open); // a tap on the card while the app is in front
    if (Platform.isAndroid) await AndroidAlarmManager.initialize();
    final launch = await _notes.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) open(launch!.notificationResponse?.payload);
    await takeOpen(onOpen);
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

  static String? _nudgeKey(AppStore store) =>
      _wantsNudge(store) ? '${_home(store)!.key}|${_home(store)!.lines.first}' : null;

  static bool _wantsNudge(AppStore store) => store.lastBusNudge && _hasHome(store);

  static bool _hasHome(AppStore store) => _home(store) != null;

  static FavStop? _home(AppStore store) => store.athensFavs.where((f) => f.place == Place.home && f.lines.isNotEmpty).firstOrNull;

  /// The live card's bus, when a tap on the card opened the app.
  static Future<void> takeOpen(void Function(OpenBus) onOpen) async {
    if (parseOpen(await LiveCard.takeOpen()) case final o?) onOpen(o);
  }

  // Notifications (Android 13+), and exact alarms when a weekly rule needs them. false when
  // notifications are refused.
  static Future<bool> ensurePermissions(BuildContext context, {bool weekly = false}) async {
    final p = await askNotifications();
    final android = _notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    // Exact alarms open a settings page, not a question: say why first, and let the user skip it (the
    // rule still starts, maybe some minutes late).
    if (weekly && android != null && await android.canScheduleExactNotifications() == false && context.mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.serviceExactAlarmTitle),
          content: Text(c.l10n.serviceExactAlarmBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.serviceExactAlarmLater)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.serviceExactAlarmOpenSettings)),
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
    if (p != NotificationPermission.granted) p = await FlutterForegroundTask.requestNotificationPermission();
    return p == NotificationPermission.granted;
  }

  // Exact alarms (Android 12+ special access; off by default for new installs on Android 14). Without
  // them a weekly rule still starts, through an inexact alarm that Android may delay by some minutes.
  static Future<bool> exactAllowed() async {
    if (!Platform.isAndroid) return true;
    final android = _notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  static Future<void> askExact() async =>
      _notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestExactAlarmsPermission();

  // Start or stop the service for the rules active now, and set the alarm for the next weekly start.
  static Future<void> sync(AppStore store) async {
    final now = DateTime.now().toUtc();
    final p = await SharedPreferences.getInstance();
    await p.reload(); // the service may have stopped a rule
    final stopped = _stopped(p, now.millisecondsSinceEpoch ~/ 1000);
    final active = store.rules.where((r) => r.activeAt(now) && !stopped.contains(r.id)).toList();
    var running = await FlutterForegroundTask.isRunningService;
    // A followed trip reads the location in the service: Android lets a service of the location type
    // start only from the app in front, with the permission granted.
    final where = active.any((r) => r.kind == RuleKind.board) && await _canLocate();
    if (running && where && !(p.getBool(_locationKey) ?? false)) {
      await FlutterForegroundTask.stopService();
      running = false;
    }
    if (active.isNotEmpty && !running) {
      await _start(location: where);
    } else if (active.isEmpty && running) {
      await FlutterForegroundTask.stopService();
    } else if (Platform.isIOS && running && ridesAlong(active)) {
      FlutterForegroundTask.sendDataToTask(_tickNow); // a new ride: its stream starts while the app is in front
    }
    // iOS: a Live Activity left by a service that did not stop cleanly (the app was killed).
    if (Platform.isIOS && !ridesAlong(active)) await LiveCard.end();
    await _scheduleNext(store.rules, now);
  }

  /// After «Διαγραφή όλων»: no rule runs or waits, and no notification of ours stays on screen.
  static Future<void> forgetAll(AppStore store) async {
    await sync(store); // no rules: stops the service and its next start
    await syncNudge(store);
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
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }

  static Future<ServiceRequestResult> _start({bool location = false}) async {
    (await SharedPreferences.getInstance()).setBool(_locationKey, location);
    return FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: [ForegroundServiceTypes.dataSync, if (location) ForegroundServiceTypes.location],
      notificationTitle: l10n.serviceRunningTitle,
      notificationText: l10n.serviceRunningText,
      callback: startCallback,
    );
  }

  /// A notification at [utc] (a time, not a bus): «σε 30′ φεύγει το τελευταίο». Kept by the alarm
  /// across a reboot; the text waits in the preferences.
  static Future<void> noteAt(DateTime utc, String title, String body, {String? payload}) async {
    final p = await SharedPreferences.getInstance();
    final n = p.getInt(_noteNextKey) ?? 0; // two notes for one minute are two alarms
    await p.setInt(_noteNextKey, (n + 1) % 100000);
    final id = _noteAlarmBase + n;
    if (!Platform.isAndroid) return _iosAt(id, utc, title, body, payload: payload);
    await p.setString('$_notePrefix$id', jsonEncode({'title': title, 'body': body, 'payload': payload}));
    await AndroidAlarmManager.oneShotAt(utc.toLocal(), id, noteFired,
        exact: await exactAllowed(), wakeup: true, allowWhileIdle: true, rescheduleOnReboot: true);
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
        await _iosAt(_iosNudgeBase + i, at[i], _nudgeTitle(at[i]), _nudgeBody(home), payload: _favsPayload);
      }
      return;
    }
    await AndroidAlarmManager.cancel(_nudgeAlarmId);
    if (!_wantsNudge(store)) return;
    await AndroidAlarmManager.oneShotAt(nextNudgeUtc(DateTime.now().toUtc()).toLocal(), _nudgeAlarmId, nudgeFired,
        exact: false, wakeup: false, allowWhileIdle: true, rescheduleOnReboot: true);
  }

  static Future<void> _scheduleNext(List<Rule> rules, DateTime now) async {
    if (!Platform.isAndroid) {
      // The app cannot start the service from the background: the notification asks to open it.
      for (var i = 0; i < _iosStarts; i++) {
        await _notes.cancel(id: _iosStartBase + i);
      }
      final at = startsWithin(rules, now, max: _iosStarts);
      for (var i = 0; i < at.length; i++) {
        await _iosAt(_iosStartBase + i, at[i], l10n.serviceRuleStartsTitle, l10n.serviceRuleStartsBody);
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
    await AndroidAlarmManager.oneShotAt(next.toLocal(), _alarmId, alarmFired,
        exact: await exactAllowed(), wakeup: true, allowWhileIdle: true, rescheduleOnReboot: true);
  }
}

// A weekly rule starts: bring up the service. If Android refuses to start it from the background, a
// plain notification asks the user to open the app, which starts it.
@pragma('vm:entry-point')
Future<void> alarmFired() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final now = DateTime.now().toUtc();
  final rules = _rulesFrom(prefs);
  // The alarm is one-shot: set the next start now, so the rule keeps running with the app closed.
  await AndroidAlarmManager.initialize();
  await AlertService._scheduleNext(rules, now); // strictly after now: never this same start again
  if (!rules.any((r) => r.activeAt(now.add(const Duration(minutes: 1))))) return;
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(channelId: 'live', channelName: l10n.serviceLiveChannelName, onlyAlertOnce: true),
    iosNotificationOptions: const IOSNotificationOptions(),
    foregroundTaskOptions: ForegroundTaskOptions(eventAction: ForegroundTaskEventAction.repeat(_tickMs), allowWakeLock: true),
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
    final h = sched == null ? null : homeLast(sched, st, stopIdsNear(st, home.name, home.lat, home.lon));
    if (h != null) body = l10n.serviceNudgeLastRun(line, gtfsClock(h.t), titleCase(h.from));
  } catch (_) {/* the general text */}
  await _initNotes();
  await _notes.show(
    id: _nudgeAlarmId,
    title: _nudgeTitle(DateTime.now().toUtc()),
    body: body,
    notificationDetails: NotificationDetails(android: _hitChannel),
    payload: _favsPayload,
  );
}

String _nudgeTitle(DateTime utc) =>
    athensWall(utc).weekday == DateTime.friday ? l10n.serviceNudgeTitleFriday : l10n.serviceNudgeTitleSaturday;

String _nudgeBody(FavStop home) => l10n.serviceNudgeBody(home.lines.first, titleCase(home.name));

// iOS: a notification at [utc], kept by the system; no code runs then.
Future<void> _iosAt(int id, DateTime utc, String title, String body, {String? payload}) => _notes.zonedSchedule(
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
  final _apis = <City, Api>{}; // one per city with a rule; a line is kept under Rule.lineKey
  Api _apiOf(String city) => _apis[City.byId(city)] ??= Api(city: City.byId(city));
  final _statics = <String, LineStatic>{};
  final _lives = <String, LineLive>{};
  final _due = <String, int>{}; // Unix s: when a line's next data is out (next_update_at + 2 s)
  final _offline = <String>{};
  RuleWatcher _watcher = RuleWatcher();
  final _startLeft = <String, int>{}; // stops left when the live card first showed a bus: the bar's 0 %
  final _boarding = <String, BoardWatch>{}; // followed trips still looking for their bus
  SharedPreferences? _prefs;
  bool _busy = false;
  StreamSubscription<Position>? _trip; // iOS, while the user rides: keeps the app running when the phone locks
  Position? _fix; // the trip stream's last fix
  bool _ended = false; // onDestroy ran
  bool _again = false; // the app asked for a tick while one ran

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _prefs = await SharedPreferences.getInstance();
    await _initNotes();
    final saved = _prefs!.getString(_watcherKey);
    if (saved != null) _watcher = RuleWatcher.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    await _tick();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => _tick();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _ended = true; // a tick still running must not show the card again
    await _holdLocation(false);
    if (Platform.isIOS) await LiveCard.end(); // the Live Activity goes with the service
  }

  // The task's data from the app: "tick" when a ride was set while the service already ran, so the trip
  // stream starts while the app is still in front (iOS will not start it after the lock).
  @override
  Future<void> onReceiveData(Object data) async {
    final p = _prefs;
    if (data != _tickNow || p == null) return; // before onStart: its own first tick comes anyway
    if (Platform.isIOS) {
      // The stream first, outside the polling (a tick may wait on the network while the user locks).
      await p.reload();
      final now = DateTime.now().toUtc();
      final stopped = _stopped(p, now.millisecondsSinceEpoch ~/ 1000);
      await _ensureTrip(_rulesFrom(p).where((r) => r.activeAt(now) && !stopped.contains(r.id)).toList());
    }
    if (_busy) {
      _again = true; // the running tick may have read the rules before the new ride
    } else {
      _tick();
    }
  }

  // iOS: the trip stream while a ride is active. When it starts the app is in front, so the card shows at
  // once, before the polling, which may outlast a lock (iOS starts a Live Activity only from the front).
  Future<void> _ensureTrip(List<Rule> active) async {
    if (!await _holdLocation(ridesAlong(active) && await AlertService._canLocate())) return;
    final r = active.firstWhere((r) => ridesAlong([r]));
    await LiveCard.show(
        id: _serviceId, title: l10n.serviceTripTitle(r.line), text: l10n.serviceTripText(titleCase(r.stopName)),
        stale: l10n.serviceLiveStale, ruleId: r.id);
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
      sub = _trip = Geolocator.getPositionStream(locationSettings: tripLocationSettings())
          .listen((p) => _fix = p, onError: drop, onDone: drop, cancelOnError: false);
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
      final now = DateTime.now().toUtc();
      final nowS = now.millisecondsSinceEpoch ~/ 1000;
      // "Σταμάτα" pressed on the card since the last tick: that rule stops until later today.
      final rules = _rulesFrom(p);
      final ended = await LiveCard.takeEnded();
      if (ended.isNotEmpty) {
        for (final r in rules) {
          if (ended.contains(r.id)) await p.setInt('$_stoppedPrefix${r.id}', stopUntilS(r, now));
        }
      }
      final stopped = _stopped(p, nowS);
      final all = rules.where((r) => r.activeAt(now) && !stopped.contains(r.id)).toList();
      if (all.isEmpty) {
        await FlutterForegroundTask.stopService();
        return;
      }
      // Followed trips: the bus each rides, once found; the keys of ended rules go.
      final ids = {for (final r in rules) r.id};
      for (final k in p.getKeys().where((k) => k.startsWith(_boardedPrefix)).toList()) {
        if (!ids.contains(k.substring(_boardedPrefix.length))) await p.remove(k);
      }
      final boarded = {
        for (final r in all) r.id: ?p.getString('$_boardedPrefix${r.id}'),
      };
      final looking = lookingRules(all, boarded);
      _boarding.removeWhere((id, _) => !looking.any((r) => r.id == id));
      final active = watchedRules(all, boarded);
      if (Platform.isIOS) await _ensureTrip(all);
      final byKey = {for (final r in all) r.lineKey: r};
      final lines = byKey.keys.take(maxLines).toSet();
      _lives.removeWhere((l, _) => !lines.contains(l));
      for (final line in lines) {
        final api = _apiOf(byKey[line]!.city), id = byKey[line]!.line;
        if (nowS < (_due[line] ?? 0)) continue; // the backend has nothing newer yet
        try {
          _statics[line] ??= await api.lineStatic(id);
          final l = _lives[line] = await api.live(id);
          _offline.remove(line);
          final done = DateTime.now().millisecondsSinceEpoch ~/ 1000; // a slow answer must not shorten the gap
          _due[line] = max(l.nextUpdateAt + 2, done + 5);
        } catch (_) {
          _offline.add(line);
          _due[line] = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20;
          if (!_lives.containsKey(line)) {
            final saved = await api.savedLive(id);
            if (saved != null) _lives[line] = saved;
          }
        }
      }
      final lives = {for (final l in lines) l: ?_lives[l]};
      final offline = lines.any(_offline.contains);
      await _look(p, looking, lives, nowS);
      final found = _watcher.check(active, _statics, lives, nowS);
      final hits = firstHits(found, active);
      for (final h in found) {
        if (!hits.contains(h)) _watcher.unfire(h);
      }
      for (final h in hits) {
        final r = active.firstWhere((x) => x.id == h.ruleId);
        // "Είμαι μέσα" is one ride: done once it fired, or the bus's next run would fire it again.
        if (r.kind == RuleKind.ride) await p.setInt('$_stoppedPrefix${r.id}', r.untilS ?? nowS + 3 * 3600);
        final (title, body) = ruleHitText(r, h, r.stopName);
        await _notes.show(
          id: '${r.city}|${h.late ? 'late|${h.vehicleId}' : h.vehicleId}'.hashCode & 0x7fffffff, // the delay alert must not replace the arrival; two cities may share a bus id
          title: title,
          body: body,
          notificationDetails: NotificationDetails(android: _hitChannel),
          payload: _openPayload(r, h.vehicleId, _statics[r.lineKey]?.stops[r.stopId], lives[r.lineKey]),
        );
        // A stop alert without «Για κάθε λεωφορείο»: the first bus only, then it stops as «Σταμάτα» does
        // (after the notification is out, so a failed one is not lost with the rule).
        if (endsRule(r, h)) await p.setInt('$_stoppedPrefix${r.id}', stopUntilS(r, now));
      }
      await p.setString(_watcherKey, jsonEncode(_watcher.toJson()));
      // iOS: the card is the trip's (a ride first); a stop alert's card would freeze after the lock.
      final cards = active.where((r) => r.live && (!Platform.isIOS || ridesAlong([r]))).toList();
      await _updateLive(cards, lives, nowS, offline, looking: looking);
    } finally {
      _busy = false;
      if (_again && !_ended) {
        _again = false;
        _tick();
      }
    }
  }

  // Followed trips: the phone now, and the buses of each trip's direction moved on to now. A bus the
  // phone rides becomes the trip's bus: the ride alert of that bus from the next tick.
  Future<void> _look(SharedPreferences p, List<Rule> looking, Map<String, LineLive> lives, int nowS) async {
    if (looking.isEmpty) return;
    Pt? me = freshFix(_fix, DateTime.now().toUtc());
    if (me == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)));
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

  // The live card: the nearest bus of the first live rule — "040 · Πανεπιστήμιο σε 3′", "φτάνει 8:56 ·
  // 2 στάσεις · στην ώρα του", and a bar from where it was when the card first showed it. The minutes
  // round as in the app (`mins`).
  Future<void> _updateLive(List<Rule> rules, Map<String, LineLive> lives, int nowS, bool offline, {List<Rule> looking = const []}) async {
    // iOS: a Live Activity only while the trip stream keeps the app running; otherwise it would freeze
    // on the lock screen once iOS suspends the app (#37).
    if (_ended) return;
    if (Platform.isIOS && _trip == null) return LiveCard.end();
    if (rules.isEmpty && looking.isNotEmpty) {
      final r = looking.first;
      if (Platform.isIOS) {
        return LiveCard.show(
            id: _serviceId, title: l10n.serviceTripTitle(r.line), text: l10n.serviceTripText(titleCase(r.stopName)),
            stale: l10n.serviceLiveStale, ruleId: r.id);
      }
      await FlutterForegroundTask.updateService(
          notificationTitle: l10n.serviceTripTitle(r.line), notificationText: l10n.serviceTripText(titleCase(r.stopName)));
      return;
    }
    if (rules.isEmpty) {
      if (Platform.isIOS) return LiveCard.end();
      await FlutterForegroundTask.updateService(notificationTitle: l10n.appName, notificationText: l10n.serviceIdleText);
      return;
    }
    String title = '${rules.first.line} · ${titleCase(rules.first.stopName)}', text = l10n.serviceNoBusYet;
    var progress = -1;
    String? chip, open;
    var ruleId = rules.first.id;
    for (final r in rules) {
      final st = _statics[r.lineKey], live = lives[r.lineKey];
      if (st == null || live == null) continue;
      final arr = arrivalsAt(r.stopId, {r.line: st}, {r.line: live}, nowS)
          .where((a) => a.variant == r.variant && (r.vehicle == null || a.vehicleId == r.vehicle))
          .toList();
      if (arr.isEmpty) continue;
      final a = arr.first;
      final left = a.stopsLeft;
      final late = (a.delayS ?? 0) >= 90 ? '+${(a.delayS! / 60).round()}′' : l10n.commonOnTime;
      final stop = titleCase(r.stopName);
      final at = athensWall(DateTime.fromMillisecondsSinceEpoch((nowS + a.etaS) * 1000, isUtc: true));
      final tilde = offline ? '~' : '';
      title = a.etaS < 45 ? l10n.serviceArrivingNow(r.line, stop) : l10n.serviceArrivingIn(r.line, stop, '$tilde${mins(a.etaS)}');
      text = [
        if (a.etaS >= 45) l10n.serviceArrivesAt('$tilde${at.hour}:${at.minute.toString().padLeft(2, '0')}'),
        if (left != null) left == 1 ? l10n.serviceNextStop : l10n.stopsCount(left),
        if (offline) l10n.serviceOfflineEstimate else late,
      ].join(' · ');
      chip = mins(a.etaS);
      ruleId = r.id;
      open = _openPayload(r, a.vehicleId, st.stops[r.stopId], live);
      if (left != null) {
        final start = _startLeft[a.vehicleId] ??= left + 1;
        progress = (100 * (start - left) / start).round();
      }
      break;
    }
    await LiveCard.show(
        id: _serviceId, title: title, text: text, sub: offline ? l10n.serviceOffline : 'live', progress: progress, chip: chip, endLabel: l10n.serviceStop, stale: l10n.serviceLiveStale, ruleId: ruleId, open: open);
  }
}
