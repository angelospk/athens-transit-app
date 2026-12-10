// Feedback from «Σχετικά»: text, an optional screenshot, the version, the page, the device and the app's
// recent requests and errors (diag.dart), so a report can be matched to the backend. It goes to the web's
// Google Apps Script (athens-transit-map docs/feedback/Code.gs), which writes a Sheet row and saves the
// image to Drive, and answers {ok}. The web's bot check is not sent: app reports come without it.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

// Public: the web's bundle carries it too. `--dart-define=FEEDBACK_URL=…` points a build elsewhere.
const feedbackUrl = String.fromEnvironment('FEEDBACK_URL',
    defaultValue: 'https://script.google.com/macros/s/AKfycbzZH84suueqVGCinNzSDdd8oCplE2_w3jH8xkXB2GZ21TgS6U1tvQll0qmXFzdl2GezWw/exec');

const minText = 3, maxText = 2000;
const maxSide = 1600, imageQuality = 82; // a phone screenshot stays readable at a few hundred KB
const maxImageBytes = 1536 * 1024; // Code.gs MAX_IMAGE (1.5 MB after decoding)

bool canSendFeedback(String text) {
  final n = text.trim().length;
  return n >= minText && n <= maxText;
}

/// A picked image, as the picker gave it (≤ [maxSide] px). Code.gs takes JPEG, PNG and WebP.
class FeedbackImage {
  FeedbackImage._(this.type, this.bytes);
  final String type;
  final Uint8List bytes;

  /// null when [bytes] is not a JPEG, PNG or WebP.
  static FeedbackImage? of(Uint8List bytes) {
    final t = imageType(bytes);
    return t == null ? null : FeedbackImage._(t, bytes);
  }

  bool get fits => bytes.length <= maxImageBytes;
  Map<String, String> toJson() => {'type': type, 'data': base64Encode(bytes)};
}

String? imageType(Uint8List b) {
  bool at(int i, List<int> sig) => b.length >= i + sig.length && [for (var k = 0; k < sig.length; k++) b[i + k] == sig[k]].every((x) => x);
  if (at(0, [0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (at(0, [0x89, 0x50, 0x4e, 0x47])) return 'image/png';
  if (at(0, ascii.encode('RIFF')) && at(8, ascii.encode('WEBP'))) return 'image/webp';
  return null;
}

/// The JSON body. With [shown] (the «Τι στέλνεται» preview) the image is its type and size, not its bytes.
Map<String, Object?> feedbackPayload({
  required String text,
  required String version,
  required String page,
  required String ua,
  Map<String, Object>? diag,
  FeedbackImage? image,
  bool shown = false,
}) =>
    {
      'text': text.trim(),
      'version': version,
      'page': page,
      'ua': ua,
      'diag': ?diag,
      if (image != null) 'image': shown ? {'type': image.type, 'data': '… ${(image.bytes.length / 1024).ceil()} KB'} : image.toJson(),
    };

/// The script's answer: [error] is its own code (empty, busy, bad_image, too_big, failed), `http_<status>`,
/// or `network`.
typedef FeedbackResult = ({bool ok, String? error});

/// Posts [payload] to the Apps Script. It answers a POST with a redirect to its reply, which Dart does not
/// follow for a POST: the reply is read with a GET. A direct 200 is read as it is.
Future<FeedbackResult> postFeedback(http.Client client, Map<String, Object?> payload, {String url = feedbackUrl, Map<String, String> headers = const {}}) async {
  if (!canSendFeedback('${payload['text'] ?? ''}')) return (ok: false, error: 'empty');
  // Code.gs refuses a larger one (base64 is 4/3 of the bytes): no upload that cannot pass.
  if (payload['image'] case {'data': final String data} when data.length > maxImageBytes * 4 / 3 + 4) return (ok: false, error: 'bad_image');
  try {
    // text/plain, as the web sends it: Apps Script reads the body whatever its type.
    var r = await client.post(Uri.parse(url), headers: {...headers, 'content-type': 'text/plain; charset=utf-8'}, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    for (var hops = 0; hops < 3 && const {301, 302, 303}.contains(r.statusCode); hops++) {
      final loc = r.headers['location'];
      if (loc == null) break;
      r = await client.get(Uri.parse(url).resolve(loc), headers: headers).timeout(const Duration(seconds: 20));
    }
    if (r.statusCode != 200) return (ok: false, error: 'http_${r.statusCode}');
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (j is Map && j['ok'] == true) return (ok: true, error: null);
    return (ok: false, error: j is Map && j['error'] is String ? j['error'] as String : 'failed');
  } on FormatException {
    return (ok: false, error: 'failed'); // an HTML page, not the script's JSON
  } catch (_) {
    return (ok: false, error: 'network');
  }
}
