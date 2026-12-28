// /v1/status (the contract's service status): server health, GTFS version and the day the
// published timetable expires. Same expiry meaning as the web's gtfsEnded.

import 'athens_time.dart';

class ServerStatus {
  const ServerStatus({
    required this.ok,
    this.gtfsVersion,
    this.gtfsExpires,
    this.updatedAt = 0,
  });

  factory ServerStatus.fromJson(Map<String, dynamic> j) => ServerStatus(
    ok: j['ok'] == true,
    gtfsVersion: _str(j['gtfs_version']),
    gtfsExpires: _str(j['gtfs_expires']),
    updatedAt: (j['updated_at'] as num?)?.toInt() ?? 0,
  );

  final bool ok;
  final String? gtfsVersion, gtfsExpires;
  final int updatedAt;

  static String? _str(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;
}

final _dayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// True when [expires] (YYYY-MM-DD) is before today's Athens date: the end day still counts.
bool gtfsExpired(String? expires, DateTime utcNow) =>
    expires != null &&
    _dayRe.hasMatch(expires) &&
    expires.compareTo(athensDay(utcNow)) < 0;

/// "2026-10-06" -> "6/10", as the web's dayMonth.
String expiryDayMonth(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  final m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  return m == null || d == null ? ymd : '$d/$m';
}
