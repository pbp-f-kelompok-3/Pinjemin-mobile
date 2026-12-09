import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pinjemin_mobile/catalog/catalog_models.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/models/transaction.dart';
import 'package:pinjemin_mobile/services/public_area.dart';
import 'package:pinjemin_mobile/services/route_service.dart';

void main() {
  test('dijkstraShortestPath finds optimal multi-hop path', () {
    final graph = <String, Map<String, double>>{
      'A': {'B': 2, 'C': 10},
      'B': {'A': 2, 'D': 3},
      'D': {'B': 3, 'C': 1},
      'C': {'A': 10, 'D': 1},
      'Z': {},
    };

    final result = dijkstraShortestPath<String>(
      start: 'A',
      goal: 'C',
      graph: graph,
    );
    expect(result, isNotNull);
    expect(result!.path, ['A', 'B', 'D', 'C']);
    expect(result.totalCost, 6);

    final same = dijkstraShortestPath<String>(
      start: 'A',
      goal: 'A',
      graph: graph,
    );
    expect(same!.path, ['A']);
    expect(same.totalCost, 0);

    final unreachable = dijkstraShortestPath<String>(
      start: 'A',
      goal: 'Z',
      graph: graph,
    );
    expect(unreachable, isNull);
  });

  test('parseOsrmPayload parses geometry, metrics, and Indonesian steps', () {
    final route = RouteService.parseOsrmPayload({
      'code': 'Ok',
      'routes': [
        {
          'distance': 1420.5,
          'duration': 310.0,
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [106.8286, -6.3645],
              [106.8245, -6.3624],
              [106.8235, -6.3646],
            ],
          },
          'legs': [
            {
              'steps': [
                {
                  'name': 'Jl. Prof. Dr. Ir. Soemantri Brodjonegoro',
                  'distance': 850.0,
                  'maneuver': {'type': 'depart', 'modifier': 'straight'},
                },
                {
                  'name': 'Jl. Teknik',
                  'distance': 570.5,
                  'maneuver': {'type': 'turn', 'modifier': 'left'},
                },
                {
                  'name': '',
                  'distance': 0.0,
                  'maneuver': {'type': 'arrive'},
                },
              ],
            },
          ],
        },
      ],
    });

    expect(route, isNotNull);
    expect(route!.usedLocalDijkstra, isFalse);
    expect(route.points.length, 3);
    expect(route.points.first, const LatLng(-6.3645, 106.8286));
    expect(route.points.last, const LatLng(-6.3646, 106.8235));
    expect(route.formattedDistance, '1,4 km');
    expect(route.formattedDuration, '±5 menit');
    expect(route.steps.length, 3);
    expect(
      route.steps[0].instruction,
      'Mulai perjalanan ke Jl. Prof. Dr. Ir. Soemantri Brodjonegoro',
    );
    expect(route.steps[1].instruction, 'Belok ke kiri ke Jl. Teknik');
    expect(route.steps[2].instruction, 'Kamu tiba di lokasi barang');
    expect(route.steps[2].isArrival, isTrue);
  });

  test('findShortestPath uses OSRM when available and falls back to Dijkstra', () async {
    const fasilkom = LatLng(-6.3645, 106.8286);
    const kutek = LatLng(-6.3646, 106.8235);

    final okService = RouteService(
      client: MockClient((request) async {
        expect(request.url.path, contains('/driving/106.8286,-6.3645;106.8235,-6.3646'));
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 750.0,
                'duration': 180.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [106.8286, -6.3645],
                    [106.8235, -6.3646],
                  ],
                },
                'legs': [
                  {
                    'steps': [
                      {
                        'name': 'Jl. Lingkar UI',
                        'distance': 750.0,
                        'maneuver': {'type': 'depart'},
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
        );
      }),
    );
    final osrmRoute = await okService.findShortestPath(fasilkom, kutek);
    expect(osrmRoute.usedLocalDijkstra, isFalse);
    expect(osrmRoute.formattedDistance, '750 m');

    final failingService = RouteService(
      client: MockClient((_) async => http.Response('Service Unavailable', 503)),
    );
    final fallbackRoute = await failingService.findShortestPath(fasilkom, kutek);
    expect(fallbackRoute.usedLocalDijkstra, isTrue);
    expect(fallbackRoute.points.first, fasilkom);
    expect(fallbackRoute.points.last, kutek);
    expect(fallbackRoute.distanceMeters, greaterThan(0));
    expect(fallbackRoute.steps, isNotEmpty);
  });

  test('resolvePublicAreaFromPoint maps rounded coordinates to safe public zones', () {
    expect(
      resolvePublicAreaFromPoint(const LatLng(-6.3648, 106.8246)),
      'Kutek UI',
    );
    expect(
      resolvePublicAreaFromPoint(const LatLng(-6.3690, 106.8323)),
      'Pondok Cina',
    );
    expect(
      resolvePublicAreaFromPoint(const LatLng(-6.3645, 106.8286)),
      'Kampus UI Depok',
    );
    expect(
      resolvePublicAreaFromPoint(const LatLng(-6.3568, 106.8229)),
      'Srengseng Sawah',
    );
    expect(
      resolvePublicAreaFromPoint(const LatLng(-6.9175, 107.6191)),
      'Area perkiraan tersedia',
    );
  });

  test('CatalogPickupMap.fromOrderHtml parses order-pickup-data as exact point', () {
    const html =
        '<script id="order-pickup-data" type="application/json">'
        '{"label":"Gerbang Kutek","latitude":-6.3646,"longitude":106.8235}'
        '</script>';
    final parsed = CatalogPickupMap.fromOrderHtml(html);
    expect(parsed, isNotNull);
    expect(parsed!.label, 'Gerbang Kutek');
    expect(parsed.point, const LatLng(-6.3646, 106.8235));
    expect(parsed.isApproximate, isFalse);
  });

  test('extractWhatsAppUriFromHtml and parseWhatsAppUri allow only https wa.me links', () {
    const html =
        '<a href="https://wa.me/6281234567890?text=Halo%20UI&amp;foo=1">Hubungi</a>';
    final extracted = extractWhatsAppUriFromHtml(html);
    expect(extracted, isNotNull);
    expect(extracted!.host, 'wa.me');
    expect(extracted.path, '/6281234567890');
    expect(extracted.queryParameters['text'], 'Halo UI');

    expect(parseWhatsAppUri('http://wa.me/6281234567890'), isNull);
    expect(parseWhatsAppUri('https://evil.example/6281234567890'), isNull);
    expect(parseWhatsAppUri('javascript:alert(1)'), isNull);
  });

  test('extractProfileReviewsFromHtml parses web profile review cards', () {
    const html = '''
      <article class="pf-review-card">
        <div class="pf-review-top">
          <div>
            <div class="pf-reviewer-name">Alphard Qodaruddin</div>
            <div class="pf-review-item-tag">Meminjam: <strong>Binatang</strong></div>
          </div>
          <div class="pf-rating-pill">
            <span class="pf-rating-pill__num">5.0</span>
          </div>
        </div>
        <p class="pf-review-comment">"barang diterima dan berfungsi dengan sesuai"</p>
        <div class="pf-review-time">31 October 2026 00:33 WIB</div>
      </article>
    ''';
    final reviews = extractProfileReviewsFromHtml(html);
    expect(reviews.length, 1);
    expect(reviews.first.reviewerName, 'Alphard Qodaruddin');
    expect(reviews.first.itemName, 'Binatang');
    expect(reviews.first.rating, 5);
    expect(reviews.first.komentar, 'barang diterima dan berfungsi dengan sesuai');
    expect(reviews.first.formattedDate, '31 October 2026 00:33 WIB');
  });
}
