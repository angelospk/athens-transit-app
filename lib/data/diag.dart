// What the app did lately, sent with feedback (feedback.dart) so a report can be matched to the backend's
// data: the last requests (host + path, status, time) and the last errors. As the web's diag.ts. Kept in
// memory only; nothing leaves the phone without the feedback form.
//
// No personal data: a query string is never kept (a plan's from/to, a searched place), a vehicle tile keeps
// its zoom but not its x/y (they say where the map is), and a number that looks like a coordinate becomes «#».

import 'package:http/http.dart' as http;

class ReqLog {
  const ReqLog(this.at, this.url, this.status, this.ms, [this.error]);
  final int at; // ms since the epoch
  final String url; // host + path
  final int status; // 0: no answer
  final int ms;
  final String? error;
  Map<String, Object> toJson() => {'at': at, 'url': url, 'status': status, 'ms': ms, 'error': ?error};
}

class Diag {
  Diag({int Function()? now, this.skip = const []}) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  static const maxRequests = 20, maxErrors = 10, maxMessage = 300;

  final int Function() _now;

  /// Hosts not recorded (the feedback endpoint itself).
  final List<String> skip;
  final _requests = <ReqLog>[];
  final _errors = <({int at, String message})>[];

  bool skips(Uri u) => skip.any(u.host.contains);

  void request(Uri u, int status, int ms, [Object? error]) {
    if (skips(u)) return;
    _requests.add(ReqLog(_now(), diagWhere(u), status, ms, error == null ? null : scrubDiag('$error')));
    if (_requests.length > maxRequests) _requests.removeAt(0);
  }

  void error(Object e) {
    _errors.add((at: _now(), message: scrubDiag('$e')));
    if (_errors.length > maxErrors) _errors.removeAt(0);
  }

  void clear() {
    _requests.clear();
    _errors.clear();
  }

  Map<String, Object> snapshot() => {
        'requests': [for (final r in _requests) r.toJson()],
        'errors': [for (final e in _errors) {'at': e.at, 'message': e.message}],
      };
}

/// The app's one log (main.dart records its errors, Api its requests).
final diag = Diag(skip: const ['script.google.com', 'script.googleusercontent.com']);

final _tile = RegExp(r'/tiles/(\d+)/\d+/\d+');
final _coord = RegExp(r'-?\d{1,3}\.\d{3,}');
final _url = RegExp(r'''[a-z][a-z0-9+.-]*://[^\s"'<>`]*''', caseSensitive: false);
final _query = RegExp(r'''\?[^\s"'<>`?]*=[^\s"'<>`]*''');

String _path(String p) => p.replaceAllMapped(_tile, (m) => '/tiles/${m[1]}/x/y').replaceAll(_coord, '#');

/// Host + path of [u], without its query, fragment or credentials.
String diagWhere(Uri u) => '${u.host}${_path(u.path)}';

/// An error's text without what could say who or where the user is: URLs keep scheme, host and path only.
String scrubDiag(String msg) {
  var s = msg.replaceAllMapped(_url, (m) {
    final u = Uri.tryParse(m[0]!);
    return u == null || u.host.isEmpty ? '[url]' : '${u.scheme}://${diagWhere(u)}';
  });
  s = s.replaceAll(_query, '').replaceAll(_coord, '#');
  return s.length > Diag.maxMessage ? s.substring(0, Diag.maxMessage) : s;
}

/// A client that records each request in [log] and otherwise does what [inner] does.
class DiagClient extends http.BaseClient {
  DiagClient(this.inner, [Diag? log]) : log = log ?? diag;
  final http.Client inner;
  final Diag log;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    if (log.skips(r.url)) return inner.send(r);
    final sw = Stopwatch()..start();
    try {
      final res = await inner.send(r);
      log.request(r.url, res.statusCode, sw.elapsedMilliseconds);
      return res;
    } catch (e) {
      log.request(r.url, 0, sw.elapsedMilliseconds, e);
      rethrow;
    }
  }

  @override
  void close() => inner.close();
}
