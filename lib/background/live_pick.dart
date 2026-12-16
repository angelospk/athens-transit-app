// #37, #60: one live card at a time (Android's live card, the iPhone's Live Activity). The trip followed in the
// background first, then a ride («Πού κατεβαίνω;», «Πες μου πότε να κατέβω»), then the stop alert whose bus comes
// soonest. The rule service (service.dart) picks the Android card and the iPhone's local one with this; on an
// iPhone the push alerts (ios_push.dart) give the one push Live Activity to the alert it picks.
//
// A tap on the card opens what it follows: its bus (service.dart parseOpen), the trip ('trip:<id>', trip_bg.dart),
// or the rule ('rule:<id>') when no bus is known yet; an iPhone push Live Activity (its card text comes from the
// push server) opens its rule.

import '../core/rules.dart';
import 'trip_bg.dart' show tripPayloadPrefix;

/// A tap on a card that follows a rule with no bus known yet: its stop (its bus, for a ride).
const rulePayloadPrefix = 'rule:';

String rulePayload(String ruleId) => '$rulePayloadPrefix$ruleId';

/// The rule id of a `rule:<id>` payload; null for any other payload.
String? ruleOfPayload(String? payload) =>
    payload != null && payload.startsWith(rulePayloadPrefix) && payload.length > rulePayloadPrefix.length
        ? payload.substring(rulePayloadPrefix.length)
        : null;

/// What the one card follows: the trip, a ride (or a followed trip looking for its bus), or a stop alert.
enum LiveKind { trip, ride, alert }

/// The card shown now: [id] is a rule id, or the trip's (`trip:<id>`, SavedTrip.ruleId).
typedef LiveShown = ({String id, LiveKind kind});

/// [id] as the card's: the trip's, else its rule's kind; null when [rules] has no such rule.
LiveShown? liveShownOf(String id, List<Rule> rules) {
  if (id.startsWith(tripPayloadPrefix)) return (id: id, kind: LiveKind.trip);
  final r = rules.where((r) => r.id == id).firstOrNull;
  if (r == null) return null;
  return (id: id, kind: rideKind(r) ? LiveKind.ride : LiveKind.alert);
}

bool rideKind(Rule r) => r.kind == RuleKind.ride || r.kind == RuleKind.board;

/// A planned trip can show its saved stage and let ActivityKit expire its estimate
/// without location. A live ride card still needs the location stream.
bool usesLocalActivity(Iterable<Rule> active, {required bool trip, required bool canLocate}) =>
    trip || (canLocate && active.any((r) => r.live && rideKind(r)));

/// One rule that may have the card: [ride] ranks it first; [etaS] is its next useful bus at its stop (seconds,
/// null when no bus is known).
typedef LiveCandidate = ({String id, bool ride, int? etaS});

/// Keep the current ride while eligible, else take the first ride. Among stop alerts prefer the soonest bus,
/// keeping [current] when it comes less than [hysteresisS] later to avoid swapping at each update.
String? pickLive(List<LiveCandidate> cs, {String? current, int hysteresisS = 60}) {
  if (cs.isEmpty) return null;
  final rides = cs.where((c) => c.ride).toList();
  final pool = rides.isNotEmpty ? rides : cs;
  final cur = pool.where((c) => c.id == current).firstOrNull;
  if (rides.isNotEmpty) return (cur ?? rides.first).id;
  LiveCandidate? best;
  for (final c in pool) {
    final e = c.etaS;
    if (e == null || e < 0) continue;
    if (best == null || e < best.etaS!) best = c;
  }
  if (best == null) return (cur ?? pool.first).id; // no bus known for any: the card stays where it is
  final ce = cur?.etaS;
  if (cur != null && ce != null && ce >= 0 && ce - best.etaS! < hysteresisS) return cur.id;
  return best.id;
}
