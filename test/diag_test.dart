// The feedback's log (#8): the app's last 20 requests and 10 errors, without what says who or where the user is.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/diag.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('keeps the last 20 requests and the last 10 errors', () {
    var now = 0;
    final d = Diag(now: () => now++);
    for (var i = 0; i < 25; i++) {
      d.request(Uri.parse('https://transit.haroldpoi.dev/v1/lines/$i'), 200, i);
    }
    for (var i = 0; i < 12; i++) {
      d.error('error $i');
    }
    final s = d.snapshot();
    final reqs = s['requests']! as List, errs = s['errors']! as List;
    expect(reqs.length, Diag.maxRequests);
    expect(errs.length, Diag.maxErrors);
    expect((reqs.first as Map)['url'], 'transit.haroldpoi.dev/v1/lines/5');
    expect((reqs.last as Map)['url'], 'transit.haroldpoi.dev/v1/lines/24');
    expect((errs.first as Map)['message'], 'error 2');
    expect(reqs.last, {'at': 24, 'url': 'transit.haroldpoi.dev/v1/lines/24', 'status': 200, 'ms': 24});
  });

  test('no query, no tile position, no coordinates, no credentials', () {
    expect(diagWhere(Uri.parse('https://transit.haroldpoi.dev/v2/plan?from=37.9755,23.7348&to=38.0,23.8&n=3')), 'transit.haroldpoi.dev/v2/plan');
    expect(diagWhere(Uri.parse('https://geocode.haroldpoi.dev/api?q=Σπίτι μου&lat=37.97&lon=23.73')), 'geocode.haroldpoi.dev/api');
    expect(diagWhere(Uri.parse('https://transit.haroldpoi.dev/v1/vehicles/tiles/13/4693/3160')), 'transit.haroldpoi.dev/v1/vehicles/tiles/13/x/y');
    expect(diagWhere(Uri.parse('https://user:pw@example.com/at/37.97551/23.73482#frag')), 'example.com/at/#/#');
    final msg = scrubDiag('ClientException: Failed host lookup, uri=https://user:pw@transit.haroldpoi.dev/v2/plan?from=37.9755,23.7348&to=38.01,23.8 '
        'and /search?q=Σπίτι at 37.97551, 23.73482');
    expect(msg, 'ClientException: Failed host lookup, uri=https://transit.haroldpoi.dev/v2/plan and /search at #, #');
    expect(scrubDiag('x' * 1000).length, Diag.maxMessage);
  });

  test('the Api records each request through its client, failures too, but not the feedback endpoint', () async {
    final d = diag..clear();
    final api = Api(
        client: MockClient((r) async {
          if (r.url.host == 'down.example') throw http.ClientException('Failed host lookup', r.url);
          return http.Response(jsonEncode({'trips': []}), r.url.path.contains('missing') ? 404 : 200);
        }),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    await api.planTry((37.9755, 23.7348), (38.0, 23.8));
    await api.sendReport({'text': 'abc'});
    final reqs = (d.snapshot()['requests']! as List).cast<Map>();
    expect(reqs, isNotEmpty);
    final all = jsonEncode(d.snapshot());
    expect(all, isNot(contains('37.97')));
    expect(all, isNot(contains('script.google')));
    expect(reqs.last['url'], endsWith('/v2/plan'));

    final c = DiagClient(MockClient((r) async => throw http.ClientException('Failed host lookup', r.url)), d);
    await expectLater(c.get(Uri.parse('https://down.example/v1/lines?stop=1')), throwsA(isA<http.ClientException>()));
    final last = (d.snapshot()['requests']! as List).last as Map;
    expect(last['url'], 'down.example/v1/lines');
    expect(last['status'], 0);
    expect(last['error'], contains('Failed host lookup'));
    expect(last['error'], isNot(contains('stop=1')));
  });
}
