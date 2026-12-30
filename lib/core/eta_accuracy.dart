// «Ακρίβεια των αφίξεων» (app #121), as the web's src/lib/eta-accuracy.ts: how close the arrival times came to the
// real passes last week. The web repo publishes the file each week on its `eta` branch.

const etaAccuracyUrl =
    'https://raw.githubusercontent.com/angelospk/staseis-map/eta/v1/latest.json';

// Fewer predictions than this in a bucket say nothing a user can rely on.
const _minN = 500;

typedef EtaBucket = ({String label, num n, num medianS, num within120});

class EtaAccuracy {
  const EtaAccuracy({
    required this.from,
    required this.to,
    required this.stops,
    required this.buckets,
    required this.phantomShare,
  });

  final String from, to;
  final num stops, phantomShare;
  final List<EtaBucket> buckets;

  // The percentages are over the predictions whose pass we saw; the rest are shown as their own share.
  int get measured => buckets.fold<num>(0, (s, b) => s + b.n).round();
  int get unseenPct => (100 * phantomShare).round();
}

final _date = RegExp(r'^\d{4}-\d\d-\d\d$');
bool _num(Object? x) => x is num && x.isFinite;

/// Null for anything but a version 1 file with at least one bucket worth showing.
EtaAccuracy? parseAccuracy(Object? x) {
  if (x is! Map) return null;
  final from = x['from'], to = x['to'], raw = x['buckets'];
  if (x['v'] != 1 ||
      from is! String ||
      !_date.hasMatch(from) ||
      to is! String ||
      !_date.hasMatch(to) ||
      !_num(x['stops']) ||
      !_num(x['preds']) ||
      !_num(x['phantom_share']) ||
      raw is! List) {
    return null;
  }
  final buckets = <EtaBucket>[];
  for (final b in raw) {
    if (b is! Map ||
        b['label'] is! String ||
        !_num(b['n']) ||
        !_num(b['median_s']) ||
        !_num(b['within_120'])) {
      return null;
    }
    if ((b['n'] as num) >= _minN) {
      buckets.add((
        label: b['label'] as String,
        n: b['n'] as num,
        medianS: b['median_s'] as num,
        within120: b['within_120'] as num,
      ));
    }
  }
  if (buckets.isEmpty) return null;
  return EtaAccuracy(
    from: from,
    to: to,
    stops: x['stops'] as num,
    buckets: buckets,
    phantomShare: x['phantom_share'] as num,
  );
}

/// 37 → «37″», 103 → «1,7′» (English: "1.7′").
String fmtErr(num s, String localeName) {
  final r = s.round();
  if (r < 90) return '$r″';
  final min = (s / 60).toStringAsFixed(1);
  return '${localeName == 'el' ? min.replaceAll('.', ',') : min}′';
}
