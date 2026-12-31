// metro.json (metro, ISAP, tram), read once into types: every screen takes its stations from here.

typedef MetroStop = ({String name, double lat, double lon, List<String> lines});

List<MetroStop> metroStops(Map<String, dynamic> j) => [
  for (final s
      in (j['stations'] as List? ?? const []).cast<Map<String, dynamic>>())
    (
      name: s['name'] as String,
      lat: (s['lat'] as num).toDouble(),
      lon: (s['lon'] as num).toDouble(),
      lines: (s['lines'] as List? ?? const []).cast<String>().toList(),
    ),
];
