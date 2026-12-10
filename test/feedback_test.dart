// Feedback from «Σχετικά» (#8): the payload the web's Apps Script reads, its redirect to the reply, its answers.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/feedback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Uint8List jpeg(int n) => Uint8List(n)..setAll(0, [0xff, 0xd8, 0xff, 0xe0]);

Map<String, Object?> payload(String text, {FeedbackImage? image}) =>
    feedbackPayload(text: text, version: '0.3.0 (9)', page: 'app/athens/about', ua: 'Στάσεις app · android 14', diag: {'requests': [], 'errors': []}, image: image);

void main() {
  test('text: 3 to 2000 characters, spaces around do not count', () {
    expect(canSendFeedback('ab'), isFalse);
    expect(canSendFeedback('  ab  '), isFalse);
    expect(canSendFeedback('abc'), isTrue);
    expect(canSendFeedback('x' * maxText), isTrue);
    expect(canSendFeedback('x' * (maxText + 1)), isFalse);
  });

  test('the payload: trimmed text, the context, the image as base64 (and only its size when shown)', () {
    final img = FeedbackImage.of(jpeg(2048))!;
    final p = payload('  Το 040 άργησε \n', image: img);
    expect(p['text'], 'Το 040 άργησε');
    expect(p['version'], '0.3.0 (9)');
    expect(p['page'], 'app/athens/about');
    expect(p['diag'], {'requests': [], 'errors': []});
    expect(p['image'], {'type': 'image/jpeg', 'data': base64Encode(img.bytes)});
    final shown = feedbackPayload(text: 'abc', version: '', page: '', ua: '', image: img, shown: true);
    expect(shown['image'], {'type': 'image/jpeg', 'data': '… 2 KB'});
    expect(jsonEncode(shown), isNot(contains(base64Encode(img.bytes))));
    expect(feedbackPayload(text: 'abc', version: '', page: '', ua: '').keys, ['text', 'version', 'page', 'ua']);
  });

  test('image: JPEG, PNG or WebP by their bytes; at most 1.5 MB', () {
    expect(imageType(jpeg(8)), 'image/jpeg');
    expect(imageType(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a])), 'image/png');
    expect(imageType(Uint8List.fromList([...ascii.encode('RIFF'), 0, 0, 0, 0, ...ascii.encode('WEBP')])), 'image/webp');
    expect(imageType(Uint8List.fromList(ascii.encode('GIF89a'))), isNull);
    expect(FeedbackImage.of(Uint8List.fromList(ascii.encode('<html>'))), isNull);
    expect(FeedbackImage.of(jpeg(maxImageBytes))!.fits, isTrue);
    expect(FeedbackImage.of(jpeg(maxImageBytes + 1))!.fits, isFalse);
  });

  test('Apps Script: a POST answered with 302, the reply read with a GET', () async {
    final asked = <String>[];
    Map<String, dynamic>? sent;
    final client = MockClient((r) async {
      asked.add('${r.method} ${r.url}');
      if (r.method == 'POST') {
        sent = jsonDecode(r.body) as Map<String, dynamic>;
        expect(r.headers['content-type'], startsWith('text/plain'));
        return http.Response('', 302, headers: {'location': 'https://script.googleusercontent.com/macros/echo?user_content_key=k'});
      }
      return http.Response('{"ok":true}', 200);
    });
    expect(await postFeedback(client, payload('Το 040 άργησε')), (ok: true, error: null));
    expect(asked, ['POST $feedbackUrl', 'GET https://script.googleusercontent.com/macros/echo?user_content_key=k']);
    expect(sent!['text'], 'Το 040 άργησε');
    expect(sent!['diag'], isA<Map>());
  });

  test('a direct 200 is read as it is; {ok: false} and failures say why', () async {
    Future<FeedbackResult> answer(http.Response Function() res) => postFeedback(MockClient((_) async => res()), payload('abc'));
    expect(await answer(() => http.Response('{"ok":true}', 200)), (ok: true, error: null));
    expect(await answer(() => http.Response('{"ok":false,"error":"busy"}', 200)), (ok: false, error: 'busy'));
    expect(await answer(() => http.Response('{"ok":false}', 200)), (ok: false, error: 'failed'));
    expect(await answer(() => http.Response('<html>sign in</html>', 200)), (ok: false, error: 'failed'));
    expect(await answer(() => http.Response('', 500)), (ok: false, error: 'http_500'));
    expect(await answer(() => http.Response('', 302)), (ok: false, error: 'http_302'), reason: 'a redirect with nowhere to go');
    expect(await postFeedback(MockClient((_) async => throw const SocketException('offline')), payload('abc')), (ok: false, error: 'network'));
  });

  test('nothing is sent for too short a text or too large an image', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{"ok":true}', 200);
    });
    expect(await postFeedback(client, payload('  a ')), (ok: false, error: 'empty'));
    expect(await postFeedback(client, payload('abc', image: FeedbackImage.of(jpeg(maxImageBytes + 4096)))), (ok: false, error: 'bad_image'));
    expect(calls, 0);
    expect(await postFeedback(client, payload('abc', image: FeedbackImage.of(jpeg(maxImageBytes)))), (ok: true, error: null));
  });

  test('Api.sendReport goes through the app client', () async {
    final api = Api(client: MockClient((r) async => http.Response('{"ok":true}', 200)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    expect((await api.sendReport(payload('abc'))).ok, isTrue);
  });
}
