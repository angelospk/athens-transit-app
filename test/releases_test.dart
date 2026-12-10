// «Τι νέο» (#8): the app's GitHub Releases, newest first, without drafts or the dev builds of main.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/releases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> rel(String tag, String? at, {String? name, String? body, bool draft = false, bool pre = false}) => {
      'tag_name': tag,
      'name': name,
      'html_url': 'https://github.com/angelospk/athens-transit-app/releases/tag/$tag',
      'published_at': at,
      'draft': draft,
      'prerelease': pre,
      'body': body,
    };

void main() {
  test('newest first; no drafts, no unpublished ones, no dev builds while real releases exist', () {
    final rs = parseReleases([
      rel('v0.2.0', '2026-10-28T13:30:58Z', name: 'Athens Transit v0.2.0', pre: true),
      rel('dev-65', '2026-12-10T14:31:16Z', name: 'Στάσεις dev dev-65', pre: true),
      rel('v0.4.0', null, draft: true),
      rel('v0.5.0', '2026-12-11T10:00:00Z', draft: true),
      rel('v0.3.0', '2026-10-31T01:41:19Z', name: 'Athens Transit v0.3.0', pre: true),
      'not a release',
    ]);
    expect([for (final r in rs) r.tag], ['v0.3.0', 'v0.2.0']);
    expect(rs.first.title, 'Athens Transit v0.3.0');
    expect(rs.first.date, DateTime.utc(2026, 10, 31, 1, 41, 19));
    expect(rs.first.url, endsWith('/tag/v0.3.0'));
  });

  test('only dev builds: they show, rather than nothing', () {
    final rs = parseReleases([rel('dev-64', '2026-12-09T23:33:38Z'), rel('dev-65', '2026-12-10T14:31:16Z')]);
    expect([for (final r in rs) r.tag], ['dev-65', 'dev-64']);
    expect(rs.first.title, 'dev-65', reason: 'no name: the tag');
  });

  test('anything but a list is no releases', () {
    expect(parseReleases({'message': 'API rate limit exceeded'}), isEmpty);
    expect(parseReleases(null), isEmpty);
  });

  test('notes: one item per bullet or paragraph, a wrapped line joins its item', () {
    expect(releaseNotes('- Νέο «Σχετικά»\r\n* Screenshot στη γνώμη\n  + Τι νέο από το GitHub\n\n'), ['Νέο «Σχετικά»', 'Screenshot στη γνώμη', 'Τι νέο από το GitHub']);
    expect(
      releaseNotes('0.3.0: changelog, README features\n\nNew home screen (map + one sheet), «Γυρνάς\nσπίτι» card and widget.\n- a bullet\n  that wraps'),
      ['0.3.0: changelog, README features', 'New home screen (map + one sheet), «Γυρνάς σπίτι» card and widget.', 'a bullet that wraps'],
    );
    expect(releaseNotes(null), isEmpty);
    expect(releaseNotes('-not a bullet'), ['-not a bullet']);
  });

  test('Api.releases asks GitHub for JSON and throws on an error status', () async {
    http.BaseRequest? asked;
    final api = Api(
        client: MockClient((r) async {
          asked = r;
          return http.Response('[{"tag_name":"v1.0.0","published_at":"2026-12-01T00:00:00Z","draft":false,"body":"- one"}]', 200);
        }),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    final rs = await api.releases();
    expect(asked!.url.toString(), releasesUrl);
    expect(asked!.headers['accept'], 'application/vnd.github+json');
    expect(rs.single.notes, ['one']);

    final limited = Api(client: MockClient((r) async => http.Response('{"message":"rate limit"}', 403)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    expect(limited.releases(), throwsA(isA<ApiError>().having((e) => e.status, 'status', 403)));
  });
}
