// #65: staseis.gr links (App Links, Universal Links, the QR codes at stops). The parser reads the web's URLs
// (athens-transit-map paths.ts, cards.ts); the manifest claims only the pages the app shows.
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

DeepLink? p(String url) => parseDeepLink(Uri.parse(url));

void main() {
  test('city aliases keep the card and direction', () {
    expect(
      p('https://staseis.gr/SKG/line/oseth-01?dir=1#test'),
      const DeepLink(city: City.thessaloniki, line: 'oseth:01', dir: 1),
    );
    expect(
      p('https://staseis.gr/?city=Πάτρας'),
      const DeepLink(city: City.patras),
    );
    expect(
      p('https://staseis.gr/patra/stop/pat-55'),
      const DeepLink(city: City.patras, stop: 'pat:55'),
    );
    expect(findCities('skg'), [City.thessaloniki]);
    expect(findCities('Αθή'), contains(City.athens));
    expect(findCities('Θεσσ'), contains(City.thessaloniki));
    expect(findCities('ΠΑΤΡΑΣ'), [City.patras]);
    expect(p('https://staseis.gr/skg-old/'), isNull);
  });
  test('a shared trip: both ends with their names, or no trip', () {
    expect(
      p(
        'https://staseis.gr/athens/?from=37.97625,23.73625&fn=%CE%A3%CF%8D%CE%BD%CF%84%CE%B1%CE%B3%CE%BC%CE%B1&to=38.07375,23.80875&tn=Kifisia',
      ),
      const DeepLink(
        city: City.athens,
        from: (label: 'Σύνταγμα', at: (37.97625, 23.73625)),
        to: (label: 'Kifisia', at: (38.07375, 23.80875)),
      ),
    );
    for (final q in [
      'from=37.9,23.7',
      'from=a,b&to=37.9,23.7',
      'from=0,0&to=37.9,23.7',
      'from=NaN,23.7&to=37.9,23.7',
      'from=37.9,23.7,5&to=37.9,23.7',
    ]) {
      expect(
        p('https://staseis.gr/athens/?$q'),
        const DeepLink(city: City.athens),
        reason: q,
      );
    }
  });
  group('canonical paths', () {
    test('the home page: no city, no card', () {
      expect(p('https://staseis.gr'), const DeepLink());
      expect(p('https://staseis.gr/'), const DeepLink());
    });

    test('a city, with or without the slash', () {
      expect(
        p('https://staseis.gr/thessaloniki/'),
        const DeepLink(city: City.thessaloniki),
      );
      expect(p('https://staseis.gr/patras'), const DeepLink(city: City.patras));
    });

    test('every city of the app has its page', () {
      for (final c in City.values) {
        expect(p('https://staseis.gr/${c.id}/')?.city, c, reason: c.id);
      }
    });

    test('a bus stop: the first "-" is the namespace\'s ":"', () {
      expect(
        p('https://staseis.gr/athens/stop/oasa-60718'),
        const DeepLink(city: City.athens, stop: 'oasa:60718'),
      );
      expect(
        p('https://staseis.gr/patras/stop/pat-55'),
        const DeepLink(city: City.patras, stop: 'pat:55'),
      );
    });

    test('a STASY station keeps the "-" of its id', () {
      expect(
        p('https://staseis.gr/athens/stop/stasy-syntagma'),
        const DeepLink(city: City.athens, stop: 'stasy:syntagma'),
      );
      expect(
        p(
          'https://staseis.gr/athens/stop/stasy-%CF%83%CF%85%CE%BD%CF%84%CE%B1%CE%B3%CE%BC%CE%B1-metro',
        ),
        const DeepLink(city: City.athens, stop: 'stasy:συνταγμα-metro'),
      );
    });

    test('the prerendered file name (.html) and %-encoding', () {
      expect(
        p('https://staseis.gr/athens/stop/oasa-60718.html'),
        const DeepLink(city: City.athens, stop: 'oasa:60718'),
      );
      expect(
        p('https://staseis.gr/athens/line/oasa-%CE%911.html'),
        const DeepLink(city: City.athens, line: 'oasa:Α1'),
      );
    });

    test('a line, with its direction', () {
      expect(
        p('https://staseis.gr/athens/line/oasa-040'),
        const DeepLink(city: City.athens, line: 'oasa:040'),
      );
      expect(
        p('https://staseis.gr/athens/line/oasa-040?dir=1'),
        const DeepLink(city: City.athens, line: 'oasa:040', dir: 1),
      );
      expect(
        p('https://staseis.gr/athens/line/oasa-040?dir=0'),
        const DeepLink(city: City.athens, line: 'oasa:040', dir: 0),
      );
      expect(
        p('https://staseis.gr/athens/line/oasa-040?dir=2'),
        const DeepLink(city: City.athens, line: 'oasa:040'),
      );
      expect(
        p('https://staseis.gr/athens/line/oasa-040?dir=x'),
        const DeepLink(city: City.athens, line: 'oasa:040'),
      );
    });

    test('a card without an id or namespace: the city\'s map', () {
      expect(
        p('https://staseis.gr/athens/stop/60718'),
        const DeepLink(city: City.athens),
      );
      expect(
        p('https://staseis.gr/athens/stop/oasa-'),
        const DeepLink(city: City.athens),
      );
      expect(
        p('https://staseis.gr/athens/line/-040'),
        const DeepLink(city: City.athens),
      );
    });
  });

  group('old links (the query)', () {
    test('?city=', () {
      expect(
        p('https://staseis.gr/?city=thessaloniki'),
        const DeepLink(city: City.thessaloniki),
      );
      expect(p('https://staseis.gr/?city=nowhere'), const DeepLink());
    });

    test('?stop= and ?line= with ?dir=', () {
      expect(
        p('https://staseis.gr/?stop=oasa:60718'),
        const DeepLink(stop: 'oasa:60718'),
      );
      expect(
        p('https://staseis.gr/?stop=oasa%3A60718&city=athens'),
        const DeepLink(city: City.athens, stop: 'oasa:60718'),
      );
      expect(
        p('https://staseis.gr/?line=oasa:040'),
        const DeepLink(line: 'oasa:040'),
      );
      expect(
        p('https://staseis.gr/?line=oasa:040&dir=1'),
        const DeepLink(line: 'oasa:040', dir: 1),
      );
    });

    test('a vehicle comes with its line; without a line it is no card', () {
      expect(
        p('https://staseis.gr/?line=oasa:040&vehicle=oasa:12345'),
        const DeepLink(line: 'oasa:040', vehicle: 'oasa:12345'),
      );
      expect(p('https://staseis.gr/?vehicle=oasa:12345'), const DeepLink());
    });

    test('a line pick (?l=) opens its first line, in Greek capitals', () {
      expect(p('https://staseis.gr/?l=040'), const DeepLink(line: 'oasa:040'));
      expect(
        p('https://staseis.gr/?l=a1,040'),
        const DeepLink(line: 'oasa:Α1'),
      );
      expect(
        p('https://staseis.gr/patras/?l=609'),
        const DeepLink(city: City.patras, line: 'pat:609'),
      );
    });

    test('a city page with an old card query', () {
      expect(
        p('https://staseis.gr/athens/?stop=oasa:60718'),
        const DeepLink(city: City.athens, stop: 'oasa:60718'),
      );
    });

    test('empty values count as missing', () {
      expect(p('https://staseis.gr/?stop=&line='), const DeepLink());
    });
  });

  group('not for the app', () {
    for (final url in [
      'https://staseis.gr/privacy/',
      'https://staseis.gr/terms/',
      'https://staseis.gr/support/',
      'https://staseis.gr/speed/',
      'https://staseis.gr/api/x',
      'https://staseis.gr/athens/stats/',
      'https://staseis.gr/athens/stats/040',
      'https://staseis.gr/trips-patras.json',
      'https://staseis.gr/municipal-times.json',
      'https://staseis.gr/athens/stop/oasa-1/more',
      'https://staseis.gr/athens/bus/oasa-1',
      'https://staseis.gr/nowhere/stop/oasa-1',
      'https://example.com/athens/stop/oasa-60718',
      'https://www.staseis.gr/athens/',
      'https://bus.haroldpoi.dev/?stop=oasa:1',
      'mailto:x@staseis.gr',
    ]) {
      test(url, () => expect(p(url), isNull));
    }

    test(
      'a broken %-escape',
      () => expect(
        parseDeepLink(
          Uri(
            scheme: 'https',
            host: 'staseis.gr',
            path: '/athens/stop/oasa-%E0',
          ),
        ),
        isNull,
      ),
    );
  });

  group('staseis:// internal links', () {
    test(
      'plan?to=home asks the planner for Home from the current location',
      () {
        expect(p('staseis://plan?to=home'), const DeepLink(toHome: true));
        expect(p('staseis://plan?to=work'), isNull);
        expect(p('staseis://live?o=x'), isNull);
      },
    );

    test('widget taps carry the same link on Android and iOS', () {
      final kotlin = File(
        'android/app/src/main/kotlin/gr/staseis/app/HomeLastWidgetProvider.kt',
      ).readAsStringSync();
      expect(
        RegExp(r'Uri\.parse\("staseis://plan\?to=home"\)')
            .allMatches(kotlin)
            .length,
        2,
      );
      final swift = File('ios/StaseisLive/StaseisLive.swift')
          .readAsStringSync();
      expect(
        swift,
        contains('.widgetURL(URL(string: "staseis://plan?to=home"))'),
      );
    });
  });

  group('AndroidManifest.xml', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final filter = RegExp(
      r'<intent-filter android:autoVerify="true">([\s\S]*?)</intent-filter>',
    ).firstMatch(manifest)!.group(1)!;
    final paths = {
      for (final m in RegExp(r'android:path="([^"]*)"').allMatches(filter))
        m.group(1)!,
    };
    final prefixes = {
      for (final m in RegExp(
        r'android:pathPrefix="([^"]*)"',
      ).allMatches(filter))
        m.group(1)!,
    };
    final patterns = RegExp(
      r'android:pathPattern|android:pathAdvancedPattern|android:pathSuffix',
    ).hasMatch(filter);
    bool claims(String path) =>
        paths.contains(path) || prefixes.any(path.startsWith);

    test('the filter is for staseis.gr over https, verified, and opens views from a browser', () {
      expect(filter, contains('android:scheme="https"'));
      expect(filter, contains('android:host="staseis.gr"'));
      expect(filter, isNot(contains('android:scheme="http"')));
      expect(filter, contains('android.intent.action.VIEW'));
      expect(filter, contains('android.intent.category.BROWSABLE'));
      expect(filter, contains('android.intent.category.DEFAULT'));
      expect(
        patterns,
        isFalse,
        reason: 'only exact paths and prefixes: a pattern could claim the legal pages',
      );
      expect(
        manifest,
        contains(
          'android:name="flutter_deeplinking_enabled" android:value="false"',
        ),
      );
    });

    test('it claims the home page and every city\'s pages', () {
      expect(claims(''), isTrue);
      expect(claims('/'), isTrue);
      for (final c in City.values) {
        for (final path in [
          '/${c.id}',
          '/${c.id}/',
          '/${c.id}/stop/oasa-1',
          '/${c.id}/line/oasa-040',
        ]) {
          expect(claims(path), isTrue, reason: path);
        }
      }
    });

    test('no city it does not know', () {
      for (final alias in [
        'SKG',
        'ATH',
        'Patra',
        'Πάτρα',
        ...cityAliases.values.expand((names) => names),
      ]) {
        expect(claims('/$alias/'), isTrue);
        expect(claims('/$alias/line/oseth-01'), isTrue);
      }
      final named = {
        for (final x in [...paths, ...prefixes])
          ?x.split('/').where((s) => s.isNotEmpty).firstOrNull,
      };
      expect(named.where((name) => resolveCity(name) == null), isEmpty);
    });

    test('the browser\'s pages stay in the browser', () {
      for (final path in [
        '/privacy/',
        '/privacy',
        '/terms/',
        '/support/',
        '/speed/',
        '/api/v1',
        '/athens/stats/',
        '/patras/stats/609',
        '/trips-patras.json',
        '/index.html',
      ]) {
        expect(claims(path), isFalse, reason: path);
      }
    });

    test('every path it claims is one the app opens', () {
      for (final path in [...paths, ...prefixes.map((x) => '${x}oasa-1')]) {
        expect(p('https://staseis.gr$path'), isNotNull, reason: path);
      }
    });
  });
}
