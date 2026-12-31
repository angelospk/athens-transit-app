// «Τι νέο» in «Σχετικά»: the app's GitHub Releases (as the web's releases.ts). Read without a token: 60
// requests per hour per IP, plenty for one screen. Each push to main also publishes a «dev-<run>» pre-release
// (.github/workflows/staging.yml); those are builds, not news, so they show only while nothing else exists.

const releasesUrl =
    'https://api.github.com/repos/angelospk/athens-transit-app/releases?per_page=10';
const releasesPage = 'https://github.com/angelospk/athens-transit-app/releases';
const appStoreLookupUrl =
    'https://itunes.apple.com/lookup?bundleId=gr.staseis.app&country=gr';

class Release {
  const Release({
    required this.tag,
    required this.title,
    required this.date,
    required this.url,
    required this.notes,
  });
  final String tag, title, url;
  final DateTime date; // published, UTC
  final List<String> notes;
}

final _bullet = RegExp(r'^\s*[-*+•]\s+');

/// The release body as items: each bullet is one, a paragraph is one, and a wrapped line joins its item.
List<String> releaseNotes(String? body) {
  final out = <String>[];
  var open = false; // the last item may go on
  for (final raw in (body ?? '').split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) {
      open = false;
    } else if (_bullet.hasMatch(raw)) {
      out.add(raw.replaceFirst(_bullet, '').trim());
      open = true;
    } else if (open) {
      out[out.length - 1] = '${out.last} $line';
    } else {
      out.add(line);
      open = true;
    }
  }
  return out;
}

/// Newest first; no drafts; the `dev-` builds only when there is nothing else.
List<Release> parseReleases(Object? json) {
  if (json is! List) return const [];
  final all = <Release>[
    for (final r in json.whereType<Map<dynamic, dynamic>>())
      if (r['draft'] != true && r['tag_name'] is String)
        if (DateTime.tryParse('${r['published_at']}') case final d?)
          Release(
            tag: r['tag_name'] as String,
            title: (r['name'] as String?)?.trim().isNotEmpty == true
                ? (r['name'] as String).trim()
                : r['tag_name'] as String,
            date: d.toUtc(),
            url: '${r['html_url'] ?? releasesPage}',
            notes: releaseNotes(r['body'] as String?),
          ),
  ];
  final real = all.where((r) => !r.tag.startsWith('dev-')).toList();
  return (real.isEmpty ? all : real)..sort((a, b) => b.date.compareTo(a.date));
}
