import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const String kDefaultOsrmRouteUrl = 'https://router.project-osrm.org/route/v1';

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.distanceMeters,
    this.isArrival = false,
  });

  final String instruction;
  final double distanceMeters;
  final bool isArrival;
}

class ShortestRoute {
  const ShortestRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
    required this.usedLocalDijkstra,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<RouteStep> steps;
  final bool usedLocalDijkstra;

  String get formattedDistance => formatRouteDistance(distanceMeters);
  String get formattedDuration => formatRouteDuration(durationSeconds);
}

String formatRouteDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  final km = (meters / 1000).toStringAsFixed(1).replaceFirst('.', ',');
  return '$km km';
}

String formatRouteDuration(double seconds) {
  final minutes = math.max(1, (seconds / 60).round());
  if (minutes < 60) return '±$minutes menit';
  final hours = minutes ~/ 60;
  final remaining = minutes % 60;
  return remaining > 0 ? '±$hours jam $remaining menit' : '±$hours jam';
}

/// Menghitung jarak Haversine antar dua titik koordinat dalam meter.
double haversineMeters(LatLng a, LatLng b) {
  const earthRadiusMeters = 6371000.0;
  final dLat = _toRadians(b.latitude - a.latitude);
  final dLng = _toRadians(b.longitude - a.longitude);
  final lat1 = _toRadians(a.latitude);
  final lat2 = _toRadians(b.latitude);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) *
          math.cos(lat2) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * earthRadiusMeters * math.asin(math.min(1.0, math.sqrt(h)));
}

double _toRadians(double deg) => deg * math.pi / 180.0;

class DijkstraResult<T> {
  const DijkstraResult({required this.path, required this.totalCost});

  final List<T> path;
  final double totalCost;
}

/// Implementasi algoritma Dijkstra untuk mencari lintasan terpendek
/// pada graf berbobot non-negatif.
DijkstraResult<T>? dijkstraShortestPath<T>({
  required T start,
  required T goal,
  required Map<T, Map<T, double>> graph,
}) {
  if (start == goal) {
    return DijkstraResult<T>(path: [start], totalCost: 0);
  }
  final distances = <T, double>{start: 0};
  final previous = <T, T>{};
  final unvisited = <T>{...graph.keys, start, goal};

  while (unvisited.isNotEmpty) {
    T? current;
    var bestDist = double.infinity;
    for (final node in unvisited) {
      final d = distances[node] ?? double.infinity;
      if (d < bestDist) {
        bestDist = d;
        current = node;
      }
    }
    if (current == null || bestDist.isInfinite) break;
    unvisited.remove(current);
    if (current == goal) break;

    final neighbors = graph[current];
    if (neighbors == null) continue;
    for (final entry in neighbors.entries) {
      if (!unvisited.contains(entry.key) || entry.value < 0) continue;
      final candidate = bestDist + entry.value;
      if (candidate < (distances[entry.key] ?? double.infinity)) {
        distances[entry.key] = candidate;
        previous[entry.key] = current;
      }
    }
  }

  final goalDistance = distances[goal];
  if (goalDistance == null || goalDistance.isInfinite) return null;

  final path = <T>[];
  T? cursor = goal;
  while (cursor != null) {
    path.add(cursor);
    if (cursor == start) break;
    cursor = previous[cursor];
  }
  if (path.isEmpty || path.last != start) return null;
  return DijkstraResult<T>(
    path: path.reversed.toList(growable: false),
    totalCost: goalDistance,
  );
}

class _CampusNode {
  const _CampusNode(this.id, this.name, this.point);

  final String id;
  final String name;
  final LatLng point;
}

/// Graf simpul jalan utama sekitar Kampus UI Depok, Kutek, Kukusan, Pocin,
/// Barel, dan Margonda sebagai fallback Dijkstra lokal saat OSRM tidak
/// terjangkau.
const _uiRoadNodes = <_CampusNode>[
  _CampusNode('kutek', 'Gerbang Kutek UI', LatLng(-6.3646, 106.8235)),
  _CampusNode('kukel', 'Kukusan Kelurahan', LatLng(-6.3688, 106.8206)),
  _CampusNode('srengseng', 'Jl. Srengseng Sawah', LatLng(-6.3568, 106.8229)),
  _CampusNode('ftui', 'Fakultas Teknik UI', LatLng(-6.3624, 106.8245)),
  _CampusNode('fasilkom', 'Fasilkom UI', LatLng(-6.3645, 106.8286)),
  _CampusNode('balairung', 'Balairung & Bundaran UI', LatLng(-6.3679, 106.8288)),
  _CampusNode('perpus', 'Perpustakaan Pusat UI', LatLng(-6.3647, 106.8308)),
  _CampusNode('stasiun_ui', 'Stasiun UI', LatLng(-6.3607, 106.8318)),
  _CampusNode('pocin', 'Stasiun Pondok Cina', LatLng(-6.3690, 106.8323)),
  _CampusNode('barel', 'Barel Pondok Cina', LatLng(-6.3708, 106.8339)),
  _CampusNode('margonda', 'Jl. Margonda Raya', LatLng(-6.3684, 106.8350)),
  _CampusNode('gerbang_ui', 'Gerbang Utama UI', LatLng(-6.3712, 106.8314)),
];

const _uiRoadEdges = <(String, String)>[
  ('kutek', 'ftui'),
  ('kutek', 'kukel'),
  ('kutek', 'srengseng'),
  ('ftui', 'fasilkom'),
  ('ftui', 'stasiun_ui'),
  ('fasilkom', 'balairung'),
  ('fasilkom', 'perpus'),
  ('perpus', 'stasiun_ui'),
  ('perpus', 'pocin'),
  ('balairung', 'gerbang_ui'),
  ('balairung', 'kukel'),
  ('gerbang_ui', 'pocin'),
  ('gerbang_ui', 'barel'),
  ('pocin', 'barel'),
  ('pocin', 'margonda'),
  ('barel', 'margonda'),
  ('stasiun_ui', 'srengseng'),
];

class RouteService {
  RouteService({
    String routeUrl = kDefaultOsrmRouteUrl,
    http.Client? client,
  }) : _routeUrl = routeUrl.replaceFirst(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const _timeout = Duration(seconds: 12);
  final String _routeUrl;
  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) _client.close();
  }

  /// Mencari rute terpendek via OSRM (Contraction Hierarchies / Dijkstra pada
  /// jaringan jalan OpenStreetMap) seperti di website Pinjemin, dengan
  /// fallback algoritma Dijkstra lokal jika layanan OSRM sedang tidak
  /// terjangkau.
  Future<ShortestRoute> findShortestPath(
    LatLng origin,
    LatLng destination,
  ) async {
    final directMeters = haversineMeters(origin, destination);
    if (directMeters < 15) {
      return ShortestRoute(
        points: [origin, destination],
        distanceMeters: directMeters,
        durationSeconds: 60,
        steps: const [
          RouteStep(
            instruction: 'Kamu sudah sangat dekat dengan titik lokasi barang',
            distanceMeters: 0,
            isArrival: true,
          ),
        ],
        usedLocalDijkstra: true,
      );
    }

    try {
      final osrmRoute = await _fetchOsrmRoute(origin, destination);
      if (osrmRoute != null) return osrmRoute;
    } on Exception {
      // Fallback ke Dijkstra lokal di bawah.
    }
    return computeLocalDijkstraRoute(origin, destination);
  }

  Future<ShortestRoute?> _fetchOsrmRoute(
    LatLng origin,
    LatLng destination,
  ) async {
    final base = Uri.parse(
      '$_routeUrl/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}',
    );
    final uri = base.replace(
      queryParameters: const {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
      },
    );
    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(_timeout);
    if (response.statusCode != 200) return null;
    final payload = jsonDecode(utf8.decode(response.bodyBytes));
    return parseOsrmPayload(payload);
  }

  static ShortestRoute? parseOsrmPayload(Object? payload) {
    if (payload is! Map<String, dynamic>) return null;
    if (payload['code'] != 'Ok') return null;
    final routes = payload['routes'];
    if (routes is! List || routes.isEmpty) return null;
    final route = routes.first;
    if (route is! Map<String, dynamic>) return null;

    final geometry = route['geometry'];
    if (geometry is! Map<String, dynamic>) return null;
    final coords = geometry['coordinates'];
    if (coords is! List || coords.isEmpty) return null;

    final points = <LatLng>[];
    for (final entry in coords) {
      if (entry is List && entry.length >= 2) {
        final lng = entry[0];
        final lat = entry[1];
        if (lat is num && lng is num && lat.isFinite && lng.isFinite) {
          points.add(LatLng(lat.toDouble(), lng.toDouble()));
        }
      }
    }
    if (points.length < 2) return null;

    final distance = (route['distance'] as num?)?.toDouble() ?? 0;
    final duration = (route['duration'] as num?)?.toDouble() ?? 60;

    final steps = <RouteStep>[];
    final legs = route['legs'];
    if (legs is List && legs.isNotEmpty && legs.first is Map<String, dynamic>) {
      final rawSteps = (legs.first as Map<String, dynamic>)['steps'];
      if (rawSteps is List) {
        for (final rawStep in rawSteps) {
          if (rawStep is! Map<String, dynamic>) continue;
          final maneuver = rawStep['maneuver'] is Map<String, dynamic>
              ? rawStep['maneuver'] as Map<String, dynamic>
              : const <String, dynamic>{};
          final type = maneuver['type'] as String? ?? 'continue';
          final modifier = maneuver['modifier'] as String? ?? '';
          final roadName = (rawStep['name'] as String? ?? '').trim();
          final stepDistance = (rawStep['distance'] as num?)?.toDouble() ?? 0;
          steps.add(
            RouteStep(
              instruction: formatIndonesianManeuver(
                type: type,
                modifier: modifier,
                roadName: roadName,
              ),
              distanceMeters: stepDistance,
              isArrival: type == 'arrive',
            ),
          );
        }
      }
    }

    return ShortestRoute(
      points: List.unmodifiable(points),
      distanceMeters: distance,
      durationSeconds: duration,
      steps: List.unmodifiable(steps),
      usedLocalDijkstra: false,
    );
  }

  /// Membangun graf jalan lokal UI Depok dan menjalankan algoritma Dijkstra
  /// untuk menemukan rute terpendek antara [origin] dan [destination].
  static ShortestRoute computeLocalDijkstraRoute(
    LatLng origin,
    LatLng destination,
  ) {
    final directMeters = haversineMeters(origin, destination);
    final nodeMap = <String, LatLng>{
      'origin': origin,
      'destination': destination,
      for (final node in _uiRoadNodes) node.id: node.point,
    };
    final nodeNames = <String, String>{
      'origin': 'Lokasimu',
      'destination': 'Lokasi Barang',
      for (final node in _uiRoadNodes) node.id: node.name,
    };

    final graph = <String, Map<String, double>>{
      for (final key in nodeMap.keys) key: <String, double>{},
    };
    void connect(String a, String b, {double factor = 1.0}) {
      final weight = haversineMeters(nodeMap[a]!, nodeMap[b]!) * factor;
      graph[a]![b] = weight;
      graph[b]![a] = weight;
    }

    for (final (a, b) in _uiRoadEdges) {
      connect(a, b);
    }

    // Hubungkan origin & destination ke 3 simpul terdekat jika berada dekat
    // area UI Depok (radius <= 6 km), dan tambahkan sisi langsung dengan faktor
    // belok jalan (1.28) agar graf tetap memilih rute via koridor jalan bila
    // lebih efisien.
    List<String> nearestNodes(LatLng point) {
      final ranked = _uiRoadNodes
          .map((n) => (id: n.id, dist: haversineMeters(point, n.point)))
          .where((e) => e.dist <= 6000)
          .toList()
        ..sort((a, b) => a.dist.compareTo(b.dist));
      return ranked.take(3).map((e) => e.id).toList();
    }

    for (final id in nearestNodes(origin)) {
      connect('origin', id, factor: 1.05);
    }
    for (final id in nearestNodes(destination)) {
      connect('destination', id, factor: 1.05);
    }
    connect('origin', 'destination', factor: directMeters < 400 ? 1.0 : 1.28);

    final result = dijkstraShortestPath<String>(
      start: 'origin',
      goal: 'destination',
      graph: graph,
    );

    final pathIds = result?.path ?? const ['origin', 'destination'];
    final pathPoints = pathIds.map((id) => nodeMap[id]!).toList(growable: false);

    var totalMeters = 0.0;
    final steps = <RouteStep>[];
    for (var i = 0; i < pathIds.length - 1; i++) {
      final segMeters = haversineMeters(pathPoints[i], pathPoints[i + 1]);
      totalMeters += segMeters;
      final nextId = pathIds[i + 1];
      if (nextId == 'destination') {
        steps.add(
          RouteStep(
            instruction: 'Menuju titik lokasi barang',
            distanceMeters: segMeters,
            isArrival: true,
          ),
        );
      } else {
        steps.add(
          RouteStep(
            instruction: 'Arahkan rute melewati ${nodeNames[nextId]}',
            distanceMeters: segMeters,
          ),
        );
      }
    }

    // Asumsi kecepatan rata-rata kendaraan kampus / area sekitar ~22 km/jam.
    final estimatedSeconds = math.max(60.0, totalMeters / (22000 / 3600));
    return ShortestRoute(
      points: pathPoints,
      distanceMeters: totalMeters,
      durationSeconds: estimatedSeconds,
      steps: List.unmodifiable(steps),
      usedLocalDijkstra: true,
    );
  }
}

/// Menerjemahkan manuver OSRM ke Bahasa Indonesia (konsisten dengan
/// `transaksi-route.js` di web Pinjemin).
String formatIndonesianManeuver({
  required String type,
  required String modifier,
  required String roadName,
}) {
  const turns = {
    'sharp right': 'tajam ke kanan',
    'right': 'ke kanan',
    'slight right': 'sedikit ke kanan',
    'straight': 'lurus',
    'slight left': 'sedikit ke kiri',
    'left': 'ke kiri',
    'sharp left': 'tajam ke kiri',
    'uturn': 'putar balik',
  };
  final direction = turns[modifier];
  final names = {
    'depart': 'Mulai perjalanan',
    'arrive': 'Kamu tiba di lokasi barang',
    'turn': direction != null ? 'Belok $direction' : 'Ikuti arah jalan',
    'end of road': direction != null
        ? 'Di ujung jalan, belok $direction'
        : 'Ikuti jalan hingga ujung',
    'fork': direction != null ? 'Ambil cabang $direction' : 'Pilih cabang jalan',
    'merge': 'Bergabung ke jalan',
    'on ramp': 'Masuk ke jalan penghubung',
    'off ramp': 'Keluar dari jalan penghubung',
    'roundabout': 'Masuk bundaran',
    'rotary': 'Masuk bundaran',
    'roundabout turn': direction != null
        ? 'Di bundaran, ambil arah $direction'
        : 'Lanjutkan di bundaran',
    'exit roundabout': 'Keluar dari bundaran',
    'exit rotary': 'Keluar dari bundaran',
    'continue': direction != null ? 'Lanjut $direction' : 'Lanjutkan perjalanan',
    'new name': 'Lanjut ke jalan berikutnya',
    'notification': 'Perhatikan perubahan jalan',
  };
  final action =
      names[type] ??
      (direction != null ? 'Lanjut $direction' : 'Lanjutkan perjalanan');
  final road = roadName.isNotEmpty ? ' ke $roadName' : '';
  return '$action$road';
}
