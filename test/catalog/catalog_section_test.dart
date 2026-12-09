import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pinjemin_mobile/catalog/catalog_api.dart';
import 'package:pinjemin_mobile/catalog/catalog_detail.dart';
import 'package:pinjemin_mobile/catalog/catalog_section.dart';
import 'package:pinjemin_mobile/main.dart' show PinjeminColors, PinjeminTheme;
import 'package:pinjemin_mobile/screens/lokasi/location_map.dart';
import 'package:pinjemin_mobile/services/route_service.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:pinjemin_mobile/services/auth_service.dart' show kBaseUrl;
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../helpers/fakes.dart'
    show FakeCookieRequest, mockStoredSession, sampleProfile, setUpTestEnvironment;
import 'fixtures.dart';

Future<void> showCatalog(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handle, {
  GlobalKey<CatalogSectionState>? key,
  Future<void> Function(BuildContext)? login,
  bool authenticated = false,
  bool enableWebPickupFallback = false,
  TextScaler? textScaler,
  ThemeData? theme,
}) async {
  final client = MockClient((request) {
    expect(request.method, 'GET');
    expect(request.url.origin, kBaseUrl);
    return handle(request);
  });
  addTearDown(client.close);
  mockStoredSession(loggedIn: authenticated);
  final api = CatalogApi(
    baseUrl: kBaseUrl,
    client: client,
    enableWebPickupFallback: enableWebPickupFallback,
  );
  await tester.pumpWidget(
    Provider<CookieRequest>(
      create: (_) => FakeCookieRequest(),
      child: ChangeNotifierProvider(
        create: (_) {
          final session = SessionProvider();
          if (authenticated) session.setProfile(sampleProfile());
          return session;
        },
        child: MaterialApp(
          theme: theme,
          builder: textScaler == null
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
          home: Scaffold(
            body: ListView(
              children: [CatalogSection(key: key, api: api, login: login)],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const rentCta = 'Masuk untuk sewa';
const borrowCta = 'Masuk untuk pinjam';
const missingArea = 'Area belum tersedia';
const rentNow = 'Sewa Barang Sekarang';
const loginTitle = 'Login test route';
const finishLogin = 'Selesaikan login';

Future<void> pushTestLogin(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      appBar: AppBar(title: const Text(loginTitle)),
      body: Center(
        child: TextButton(
          onPressed: () {
            context.read<SessionProvider>().setProfile(sampleProfile());
            Navigator.of(context).pop();
          },
          child: const Text(finishLogin),
        ),
      ),
    ),
  ),
);

http.Response actionResponse({bool owner = false}) => http.Response(
  jsonEncode({
    'is_owner': owner,
    'can_open_schedule_preview': !owner,
    'profile_path': '/akun/pengguna/7/',
  }),
  200,
);

void expectNoLoginCta() {
  expect(find.text(rentCta), findsNothing);
  expect(find.text(borrowCta), findsNothing);
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets('only builds a bounded slice; fetches next page on demand', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var requests = 0;
    await showCatalog(tester, (req) async {
      requests++;
      return req.url.hasQuery
          ? page([6], previous: catalogPath)
          : page([1, 2, 3, 4, 5], next: '?page=2');
    });
    await tester.pumpAndSettle();
    expect(find.byType(Card), findsNWidgets(4));
    expect(find.text('Barang 5'), findsNothing);
    await tapText(tester, 'Selanjutnya');
    expect(find.text('Barang 5'), findsOneWidget);
    expect(requests, 1);
    await tapText(tester, 'Selanjutnya');
    expect(find.text('Barang 6'), findsOneWidget);
    expect(requests, 2);
    await tapText(tester, 'Sebelumnya');
    expect(find.text('Barang 5'), findsOneWidget);
  });

  testWidgets('offline list retries; empty state can refresh', (tester) async {
    var attempts = 0;
    final key = GlobalKey<CatalogSectionState>();
    await showCatalog(tester, (_) async {
      attempts++;
      if (attempts == 1) throw http.ClientException('offline');
      return page(attempts == 2 ? [] : [7]);
    }, key: key);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cek koneksimu'), findsOneWidget);
    await tapText(tester, 'Coba lagi');
    expect(find.text('Belum ada barang di katalog.'), findsOneWidget);
    await key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Barang 7'), findsOneWidget);
  });

  testWidgets('slow earlier request cannot replace refreshed catalog', (
    tester,
  ) async {
    final key = GlobalKey<CatalogSectionState>();
    final slow = Completer<http.Response>();
    var calls = 0;
    await showCatalog(
      tester,
      (_) async => ++calls == 1 ? slow.future : page([8]),
      key: key,
    );
    await key.currentState!.refresh();
    slow.complete(page([1]));
    await tester.pumpAndSettle();
    expect(find.text('Barang 8'), findsOneWidget);
    expect(find.text('Barang 1'), findsNothing);
  });

  testWidgets(
    'native detail retries offline reads and shows full description',
    (tester) async {
      var attempts = 0;
      await showCatalog(tester, (req) async {
        if (req.url.path == catalogPath) return page([1]);
        expect(req.url.path, '${catalogPath}1/');
        if (++attempts == 1) throw http.ClientException('offline');
        return http.Response(
          jsonEncode({...row(1), 'deskripsi': 'Deskripsi lengkap'}),
          200,
        );
      });
      await tester.pumpAndSettle();
      await tapText(tester, 'Barang 1');
      expect(find.text('Detail barang'), findsOneWidget);
      expect(find.textContaining('Cek koneksimu'), findsOneWidget);
      await tapText(tester, 'Coba lagi');
      expect(find.text('Deskripsi lengkap'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Katalog barang'), findsOneWidget);
    },
  );

  testWidgets('short owner name fits a narrow card and is optional', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const name = 'Ayu Putri L. M. P. R. S. T. U. V. W. Y. Z.';
    await showCatalog(
      tester,
      (_) async => page(
        [1, 2],
        overrides: {
          1: {'pemilik_nama_singkat': name},
        },
      ),
      textScaler: const TextScaler.linear(1.5),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey(1));
    final label = find.descendant(
      of: card,
      matching: find.text('Pemilik: $name'),
    );
    expect(label, findsOneWidget);
    expect(
      tester.getRect(label).right,
      lessThanOrEqualTo(tester.getRect(card).right),
    );
    expect(find.textContaining('Pemilik:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('card metadata has a clear hierarchy in ${brightness.name}', (
      tester,
    ) async {
      final theme = brightness == Brightness.dark
          ? PinjeminTheme.buildDark()
          : PinjeminTheme.build();
      final brand = theme.extension<PinjeminColors>()!;
      await showCatalog(
        tester,
        (_) async => page(
          [1],
          overrides: {
            1: {'pemilik_nama_singkat': 'Ayu Putri L.'},
          },
        ),
        theme: theme,
      );
      await tester.pumpAndSettle();

      final title = tester.widget<Text>(find.text('Barang 1'));
      final owner = tester.widget<Text>(find.text('Pemilik: Ayu Putri L.'));
      final name = (owner.textSpan! as TextSpan).children!.single as TextSpan;
      final description = tester.widget<Text>(find.text('Ringkasan'));
      final area = tester.widget<Text>(find.text(missingArea));
      expect(name.style!.color, theme.colorScheme.onSurface);
      expect(name.style!.fontWeight, FontWeight.w600);
      expect(description.style!.color, brand.warmText);
      expect(area.style!.color, brand.mutedText);
      expect(title.style!.fontSize, greaterThan(description.style!.fontSize!));
      expect(description.style!.fontSize, greaterThan(owner.style!.fontSize!));
      expect(owner.style!.fontSize, greaterThan(area.style!.fontSize!));
    });
  }

  testWidgets('long and missing areas fit on narrow cards and detail', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const area = 'Kecamatan Sukmajaya, Kota Depok, Provinsi Jawa Barat';
    const areaFields = {'area_penjemputan': area};
    await showCatalog(tester, (req) async {
      return switch (req.url.path) {
        catalogPath => page([1, 2], overrides: {1: areaFields}),
        '${catalogPath}1/' => detail(1, overrides: areaFields),
        '${catalogPath}2/' => detail(2),
        _ => throw StateError('Unexpected request: ${req.url}'),
      };
    }, textScaler: const TextScaler.linear(1.5));
    await tester.pumpAndSettle();

    for (final (id, label) in [(1, area), (2, missingArea)]) {
      final card = find.byKey(ValueKey(id));
      final cardLabel = find.descendant(of: card, matching: find.text(label));
      expect(cardLabel, findsOneWidget);
      final cardRect = tester.getRect(card);
      final areaRect = tester.getRect(cardLabel);
      expect(areaRect.left, greaterThanOrEqualTo(cardRect.left));
      expect(areaRect.right, lessThanOrEqualTo(cardRect.right));

      await tapText(tester, 'Barang $id');
      expect(find.text('Detail barang'), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'guest sees owner and protected contact with no photo or reviews',
    (tester) async {
      await showCatalog(tester, (req) async {
        return switch (req.url.path) {
          catalogPath => page([1]),
          '${catalogPath}1/' => detail(
            1,
            overrides: {
              'jenis_penawaran': 'gratis',
              'pemilik': {
                'nama': 'Ayu SSO',
                'foto_url': null,
                'rating': null,
                'jumlah_ulasan': 0,
              },
            },
          ),
          _ => throw StateError('Unexpected request: ${req.url}'),
        };
      });
      await tester.pumpAndSettle();
      await tapText(tester, 'Barang 1');

      expect(find.text('Pemilik Barang'), findsOneWidget);
      expect(find.text('Ayu SSO'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('Belum ada ulasan'), findsOneWidget);
      expect(find.text('Kontak WhatsApp Terlindungi'), findsOneWidget);
      expect(find.text(borrowCta), findsOneWidget);
      expect(find.text('Lihat Profil'), findsNothing);
    },
  );

  testWidgets('legacy detail shows the name but review data is unknown', (
    tester,
  ) async {
    await showCatalog(tester, (req) async {
      return switch (req.url.path) {
        catalogPath => page([1]),
        '${catalogPath}1/' => detail(
          1,
          overrides: {'pemilik_nama': 'Nama Lama'},
        ),
        _ => throw StateError('Unexpected request: ${req.url}'),
      };
    });
    await tester.pumpAndSettle();
    await tapText(tester, 'Barang 1');

    expect(find.text('Nama Lama'), findsOneWidget);
    expect(find.text('Ulasan belum tersedia'), findsOneWidget);
    expect(find.text('Belum ada ulasan'), findsNothing);
  });

  testWidgets('authenticated owner summary does not wait for item actions', (
    tester,
  ) async {
    final actions = Completer<http.Response>();
    var photoRequests = 0;
    await showCatalog(tester, (req) async {
      if (req.url.path == '/media/owner.png') {
        photoRequests++;
        expect(req.headers['cookie'], isNull);
        expect(req.followRedirects, isFalse);
        return http.Response('', 404);
      }
      return switch (req.url.path) {
        catalogPath => page([1]),
        '${catalogPath}1/' => detail(
          1,
          overrides: {
            'pemilik': {
              'nama': 'Bima SSO',
              'foto_url': '/media/owner.png',
              'rating': 4.5,
              'jumlah_ulasan': 2,
            },
          },
        ),
        '${catalogPath}1/aksi/' => actions.future,
        _ => throw StateError('Unexpected request: ${req.url}'),
      };
    }, authenticated: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barang 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Pemilik Barang'), findsOneWidget);
    expect(find.text('Bima SSO'), findsOneWidget);
    expect(find.text('Rating 4,5/5 · 2 ulasan'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(photoRequests, 1);

    actions.complete(actionResponse());
    await tester.pumpAndSettle();
    expect(find.text(rentNow), findsOneWidget);
    expect(find.text('Lihat Profil'), findsNothing);
    expectNoLoginCta();
  });

  for (final (offer, cta, succeeds) in [
    ('sewa', rentCta, false),
    ('gratis', borrowCta, true),
  ]) {
    testWidgets('guest $cta opens detail then login; returns to same item', (
      tester,
    ) async {
      final detailResponse = Completer<http.Response>();
      final paths = <String>[];
      var loginCalls = 0;
      await showCatalog(
        tester,
        (req) async {
          paths.add(req.url.path);
          return switch (req.url.path) {
            catalogPath => page(
              [1, 2],
              overrides: {
                2: {'jenis_penawaran': offer},
              },
            ),
            '${catalogPath}2/' => detailResponse.future,
            '${catalogPath}2/aksi/' => actionResponse(),
            _ => throw StateError('Unexpected request: ${req.url}'),
          };
        },
        login: (context) {
          loginCalls++;
          return pushTestLogin(context);
        },
      );
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey(2));
      final listCta = find.descendant(of: card, matching: find.text(cta));
      await tester.ensureVisible(listCta);
      await tester.pumpAndSettle();
      expect(listCta.hitTestable(), findsOneWidget);
      await tester.tap(listCta);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Detail barang'), findsOneWidget);
      expect(paths, [catalogPath, '${catalogPath}2/']);
      expect(loginCalls, 0);

      detailResponse.complete(detail(2, overrides: {'jenis_penawaran': offer}));
      await tester.pumpAndSettle();
      expect(find.text(loginTitle), findsOneWidget);
      expect(loginCalls, 1);

      if (succeeds) {
        await tapText(tester, finishLogin);
      } else {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.text(loginTitle), findsNothing);
      expect(find.text('Detail barang'), findsOneWidget);
      expect(find.text('Barang 2'), findsOneWidget);
      expect(find.text('Deskripsi barang 2'), findsOneWidget);
      expect(find.text('Barang 1'), findsNothing);
      expect(
        paths,
        succeeds
            ? [
                catalogPath,
                '${catalogPath}2/',
                '${catalogPath}2/',
                '${catalogPath}2/aksi/',
              ]
            : [catalogPath, '${catalogPath}2/'],
      );
      expect(loginCalls, 1);

      if (succeeds) {
        expectNoLoginCta();
        expect(
          find.text(offer == 'gratis' ? 'Pinjam Barang Gratis' : rentNow),
          findsOneWidget,
        );
      } else {
        expect(find.text(rentNow), findsNothing);
        await tapText(tester, rentCta);
        expect(find.text(loginTitle), findsOneWidget);
        expect(loginCalls, 2);
      }
    });
  }

  for (final removed in [false, true]) {
    testWidgets('stale list CTA never logs in if detail is '
        '${removed ? 'not found' : 'borrowed'}', (tester) async {
      var loginCalls = 0;
      await showCatalog(tester, (req) async {
        return switch (req.url.path) {
          catalogPath => page([1]),
          '${catalogPath}1/' =>
            removed
                ? http.Response('', 404)
                : detail(1, overrides: {'ketersediaan': 'sedang_dipinjam'}),
          _ => throw StateError('Unexpected request: ${req.url}'),
        };
      }, login: (_) async => loginCalls++);
      await tester.pumpAndSettle();
      await tapText(tester, rentCta);

      expect(find.text('Detail barang'), findsOneWidget);
      if (removed) {
        expect(find.text('Barang ini tidak ditemukan.'), findsOneWidget);
        expect(find.text('Coba lagi'), findsNothing);
      } else {
        expect(find.text('Barang 1'), findsOneWidget);
        expect(find.textContaining('Sedang dipinjam'), findsOneWidget);
      }
      expectNoLoginCta();
      expect(find.text(rentNow), findsNothing);
      expect(loginCalls, 0);
    });
  }

  testWidgets(
    'authenticated detail offers the schedule without requesting login',
    (tester) async {
      var loginCalls = 0;
      await showCatalog(
        tester,
        (req) async {
          return switch (req.url.path) {
            catalogPath => page([1]),
            '${catalogPath}1/' => detail(1),
            '${catalogPath}1/aksi/' => actionResponse(),
            _ => throw StateError('Unexpected request: ${req.url}'),
          };
        },
        authenticated: true,
        login: (_) async => loginCalls++,
      );
      await tester.pumpAndSettle();
      expectNoLoginCta();
      await tapText(tester, 'Barang 1');

      expect(find.text('Barang 1'), findsOneWidget);
      expect(find.text(rentNow), findsOneWidget);
      expectNoLoginCta();
      expect(loginCalls, 0);
      await tapText(tester, rentNow);
      expect(find.text('Ajukan Peminjaman Barang'), findsOneWidget);
      await tapText(tester, 'Batal');
      expect(find.text('Checkout'), findsNothing);
      await tapText(tester, rentNow);
      await tapText(tester, 'Lanjutkan ke Jadwal');
      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('Barang 1'), findsOneWidget);
    },
  );

  testWidgets('owner can manage the item but cannot rent it', (tester) async {
    await showCatalog(tester, (request) async {
      return switch (request.url.path) {
        catalogPath => page([1]),
        '${catalogPath}1/' => detail(1),
        '${catalogPath}1/aksi/' => actionResponse(owner: true),
        _ => throw StateError('Unexpected request: ${request.url}'),
      };
    }, authenticated: true);
    await tester.pumpAndSettle();
    await tapText(tester, 'Barang 1');
    expect(find.text('Kelola di Barang Saya'), findsOneWidget);
    expect(find.text(rentNow), findsNothing);
  });

  testWidgets('detail renders pickup location map and privacy notice', (
    tester,
  ) async {
    await showCatalog(tester, (request) async {
      return switch (request.url.path) {
        catalogPath => page(
          [1],
          overrides: {
            1: {'area_penjemputan': 'Barel UI'},
          },
        ),
        '${catalogPath}1/' => detail(
          1,
          overrides: {
            'area_penjemputan': 'Barel UI',
            'lokasi_peta': {
              'label': 'Barel UI',
              'latitude': -6.365,
              'longitude': 106.825,
              'is_approximate': true,
            },
          },
        ),
        _ => throw StateError('Unexpected request: ${request.url}'),
      };
    });
    await tester.pumpAndSettle();
    expect(find.text('Barel UI'), findsOneWidget);
    await tapText(tester, 'Barang 1');

    expect(find.text('Barel UI'), findsNWidgets(2));
    expect(find.text('Titik Lokasi Penjemputan'), findsOneWidget);
    expect(find.byType(LocationMap), findsOneWidget);
    expect(
      find.textContaining('Peta menampilkan area perkiraan barang.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'detail falls back to web pickup-detail-data when catalog JSON omits lokasi_peta',
    (tester) async {
      await showCatalog(
        tester,
        (request) async {
          return switch (request.url.path) {
            catalogPath => page([1]),
            '${catalogPath}1/' => detail(1),
            '/barang/1/' => http.Response(
              r'<script id="pickup-detail-data" type="application/json">'
              r'{"label":"SR Royal Kost \u0026 Kontrakan","latitude":-6.3648,"longitude":106.8246,"isApproximate":false}'
              r'</script>',
              200,
            ),
            _ => throw StateError('Unexpected request: ${request.url}'),
          };
        },
        enableWebPickupFallback: true,
      );
      await tester.pumpAndSettle();
      expect(find.text(missingArea), findsNothing);
      expect(find.text('Kutek UI'), findsOneWidget);
      expect(find.text('SR Royal Kost & Kontrakan'), findsNothing);
      await tapText(tester, 'Barang 1');

      expect(find.text(missingArea), findsNothing);
      expect(find.text('Kutek UI'), findsNWidgets(2));
      expect(find.text('SR Royal Kost & Kontrakan'), findsNothing);
      expect(find.text('Titik Lokasi Penjemputan'), findsOneWidget);
      expect(find.byType(LocationMap), findsOneWidget);
      expect(find.text('Buka di Google Maps'), findsOneWidget);
    },
  );

  testWidgets(
    'detail auto-activates user location and renders shortest path with markers',
    (tester) async {
      var locateCalls = 0;
      final client = MockClient((request) async {
        return switch (request.url.path) {
          '${catalogPath}1/' => detail(
            1,
            overrides: {
              'area_penjemputan': 'Kutek UI',
              'lokasi_peta': {
                'label': 'Kutek UI',
                'latitude': -6.3646,
                'longitude': 106.8235,
                'is_approximate': true,
              },
            },
          ),
          _ => throw StateError('Unexpected request: ${request.url}'),
        };
      });
      addTearDown(client.close);
      final api = CatalogApi(baseUrl: kBaseUrl, client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: CatalogDetail(
            api: api,
            id: 1,
            locateUser: () async {
              locateCalls++;
              return const LatLng(-6.3645, 106.8286);
            },
            loadRoute: (origin, destination) async => ShortestRoute(
              points: [origin, const LatLng(-6.3624, 106.8245), destination],
              distanceMeters: 1420,
              durationSeconds: 300,
              steps: const [
                RouteStep(
                  instruction: 'Mulai perjalanan ke Jl. Lingkar UI',
                  distanceMeters: 800,
                ),
                RouteStep(
                  instruction: 'Kamu tiba di lokasi barang',
                  distanceMeters: 620,
                  isArrival: true,
                ),
              ],
              usedLocalDijkstra: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(locateCalls, 1);
      expect(find.text('Lokasimu'), findsWidgets);
      expect(find.text('Lokasi Barang'), findsWidgets);
      expect(find.text('Rute terpendek'), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(find.text('Jarak 1,4 km'), findsOneWidget);
      expect(find.text('±5 menit'), findsOneWidget);

      await tapText(tester, 'Lihat petunjuk arah (2 langkah)');
      expect(find.text('Mulai perjalanan ke Jl. Lingkar UI'), findsOneWidget);
      expect(find.text('Kamu tiba di lokasi barang'), findsOneWidget);
    },
  );
}
