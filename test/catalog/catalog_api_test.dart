import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/catalog/catalog_api.dart';
import 'package:pinjemin_mobile/catalog/catalog_models.dart';

import 'fixtures.dart';

void main() {
  test('anonymous GETs parse list, continuation and public detail', () async {
    final urls = <Uri>[];
    final client = MockClient((req) async {
      urls.add(req.url);
      expect(req.method, 'GET');
      expect(req.headers['cookie'], isNull);
      expect(req.headers['authorization'], isNull);
      expect(req.headers['x-csrftoken'], isNull);
      expect(req.followRedirects, isFalse);
      if (req.url.path.endsWith('9/')) {
        return http.Response(
          jsonEncode({
            ...row(9),
            'deskripsi': 'Detail lengkap',
            'area_penjemputan': '  Kecamatan Beji, Kota Depok  ',
            'jenis_penawaran': 'gratis',
            'ketersediaan': 'sedang_dipinjam',
            'foto_url': '/media/9.jpg',
          }),
          200,
        );
      }
      if (req.url.hasQuery) return page([9], previous: catalogPath, count: 2);
      return page(
        [1],
        next: '$origin$catalogPath?page=2',
        count: 2,
        overrides: {
          1: {
            'area_penjemputan': 'Kecamatan Sukmajaya, Kota Depok',
            'pemilik_nama_singkat': '  Ayu Putri L.  ',
          },
        },
      );
    });
    final api = CatalogApi(baseUrl: origin, client: client);
    final first = await api.list();
    expect(first.count, 2);
    expect(first.next, 2);
    final item = first.results.single;
    expect(item.id, 1);
    expect(item.kategoriId, 3);
    expect(item.tarifLabel, 'Rp 10.500,5/hari');
    expect(item.deskripsi, isNull);
    expect(item.areaPenjemputan, 'Kecamatan Sukmajaya, Kota Depok');
    expect(item.areaLabel, 'Kecamatan Sukmajaya, Kota Depok');
    expect(item.foto, isNull);
    expect(item.pemilikNamaSingkat, 'Ayu Putri L.');
    final second = await api.list(page: first.next!);
    expect(second.previous, 1);
    expect(second.results.single.pemilikNamaSingkat, isNull);
    final detail = await api.detail(second.results.single.id);
    expect(detail.deskripsi, 'Detail lengkap');
    expect(detail.areaPenjemputan, 'Kecamatan Beji, Kota Depok');
    expect(detail.areaLabel, 'Kecamatan Beji, Kota Depok');
    expect(detail.tarifLabel, 'Gratis');
    expect(detail.ketersediaan, CatalogAvailability.sedangDipinjam);
    expect(detail.foto.toString(), '$origin/media/9.jpg');
    expect(urls.map((uri) => uri.toString()), [
      '$origin$catalogPath',
      '$origin$catalogPath?page=2',
      '$origin${catalogPath}9/',
    ]);
  });

  test('missing or invalid short owner names are ignored', () {
    for (final value in [null, '', '  ', 42]) {
      final item = CatalogItem.fromJson({
        ...row(1),
        'pemilik_nama_singkat': value,
      }, Uri.parse(origin));
      expect(item.pemilikNamaSingkat, isNull);
    }
  });

  test(
    'fetches anonymous immutable category options from a bare list',
    () async {
      final api = CatalogApi(
        baseUrl: origin,
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.toString(), '$origin${catalogPath}kategori/');
          expect(request.headers['cookie'], isNull);
          expect(request.headers['authorization'], isNull);
          return http.Response(
            jsonEncode([
              {'id': 3, 'nama': 'Alat'},
            ]),
            200,
          );
        }),
      );
      final categories = await api.categories();
      expect(categories.single.id, 3);
      expect(categories.single.nama, 'Alat');
      expect(categories.clear, throwsUnsupportedError);
    },
  );

  test(
    'requires filter support only when non-default criteria are sent',
    () async {
      final queries = <Map<String, String>>[];
      final api = CatalogApi(
        baseUrl: origin,
        client: MockClient((request) async {
          queries.add(request.url.queryParameters);
          return page([1]);
        }),
      );
      expect(
        (await api.list(filter: const CatalogFilter(query: ' '))).count,
        1,
      );
      await expectLater(
        api.list(filter: const CatalogFilter(sort: CatalogSort.hargaAsc)),
        throwsA(isA<CatalogFiltersUnavailable>()),
      );
      expect(queries, [
        {},
        {'sort': 'harga_asc'},
      ]);
    },
  );

  test('absent, blank, or non-string areas use the fallback label', () {
    final base = Uri.parse(origin);
    for (final fields in <Map<String, Object?>>[
      {},
      {'area_penjemputan': null},
      {'area_penjemputan': ''},
      {'area_penjemputan': ' \t\n '},
      {'area_penjemputan': 42},
      {
        'area_penjemputan': {'label': 'Private address'},
      },
    ]) {
      final item = CatalogItem.fromJson({...row(1), ...fields}, base);
      expect(item.areaPenjemputan, isNull, reason: '$fields');
      expect(item.areaLabel, 'Area belum tersedia', reason: '$fields');
    }
  });

  group('owner summary', () {
    const owner = {
      'nama': '  Ayu SSO  ',
      'foto_url': '/media/owners/ayu.png',
      'rating': 4,
      'jumlah_ulasan': 3,
    };

    CatalogItem parse(Map<String, Object?> fields, {bool detail = true}) =>
        CatalogItem.fromJson(
          {...row(1), 'deskripsi': 'Detail', ...fields},
          Uri.parse(origin),
          detail: detail,
        );

    test('parses public fields on detail only and prefers the new name', () {
      final fields = {'pemilik_nama': 'Legacy', 'pemilik': owner};
      final item = parse(fields);
      expect(item.namaPemilikPublik, 'Ayu SSO');
      expect(item.pemilik!.foto, Uri.parse('$origin/media/owners/ayu.png'));
      expect(item.pemilik!.rating, 4.0);
      expect(item.pemilik!.jumlahUlasan, 3);
      final listItem = parse(fields, detail: false);
      expect(listItem.pemilik, isNull);
      expect(listItem.namaPemilikPublik, isNull);
    });

    test('keeps a zero count distinct from missing or invalid review data', () {
      final empty = parse({
        'pemilik': {...owner, 'rating': null, 'jumlah_ulasan': 0},
      });
      expect(empty.pemilik!.jumlahUlasan, 0);
      expect(empty.pemilik!.rating, isNull);

      for (final value in [null, '0', -1, 1.5]) {
        final invalid = parse({
          'pemilik': {...owner, 'rating': '4', 'jumlah_ulasan': value},
        });
        expect(invalid.pemilik!.jumlahUlasan, isNull);
        expect(invalid.pemilik!.rating, isNull);
      }
    });

    test('uses legacy or generic name without inventing reviews', () {
      expect(parse({}).namaPemilikPublik, isNull);
      for (final value in [null, [], 'bad']) {
        final item = parse({'pemilik_nama': '  Legacy  ', 'pemilik': value});
        expect(item.namaPemilikPublik, 'Legacy');
        expect(item.pemilik, isNull);
      }
      final item = parse({
        'pemilik': {'nama': ' ', 'username': 'private'},
      });
      expect(item.namaPemilikPublik, isNull);
      expect(item.pemilik!.jumlahUlasan, isNull);
    });

    test('rejects photos that are not plain root-relative paths', () {
      for (final photo in [
        null,
        1,
        '$origin/media/img.png',
        '//catalog.example/media/img.png',
        '/media/img.png#fragment',
        '/media/img.png?foo=bar',
        'media/img.png',
        '/%2Fcatalog.example/media/img.png',
        '/media/%2e%2e/private.png',
        '/media/%5cimg.png',
        '/media/%00img.png',
        '/media/%not-encoded.png',
        '/',
      ]) {
        final item = parse({
          'pemilik': {...owner, 'foto_url': photo},
        });
        expect(item.pemilik!.foto, isNull, reason: '$photo');
        expect(item.namaPemilikPublik, 'Ayu SSO');
      }
    });
  });

  test('blocks non-origin photos and refuses photo redirects', () async {
    final base = Uri.parse(origin);
    for (final value in [
      null,
      '',
      'data:image/png,xxx',
      '//other.example/img',
      'http://catalog.example/img',
      'https://catalog.example:8080/img',
      'https://user@catalog.example/img',
    ]) {
      expect(catalogPhotoUri(value, base), isNull, reason: '$value');
    }
    final api = CatalogApi(
      baseUrl: origin,
      client: MockClient((req) async {
        expect(req.url.origin, origin);
        expect(req.followRedirects, isFalse);
        return http.Response(
          '',
          302,
          headers: {'location': 'https://other.example/p.jpg'},
        );
      }),
    );
    await expectLater(
      api.photo(base.resolve('/media/p.jpg')),
      throwsA(isA<CatalogException>().having((e) => e.status, 'status', 302)),
    );
  });

  test('unsafe continuation links are never used', () async {
    for (final next in [
      'https://other.example$catalogPath?page=2',
      '/private/?page=2',
    ]) {
      final api = CatalogApi(
        baseUrl: origin,
        client: MockClient((_) async => page([1], next: next)),
      );
      expect((await api.list()).next, isNull);
    }
  });

  test('malformed responses surface as catalog errors', () async {
    final api = CatalogApi(
      baseUrl: origin,
      client: MockClient((_) async => http.Response('<html>', 200)),
    );
    await expectLater(api.list(), throwsA(isA<CatalogException>()));
  });

  test('parses valid lokasi_peta on detail and rejects invalid coordinates', () {
    final base = Uri.parse(origin);
    final withMap = CatalogItem.fromJson(
      {
        ...row(1),
        'deskripsi': 'Deskripsi',
        'lokasi_peta': {
          'label': 'Kutek UI',
          'latitude': -6.365,
          'longitude': 106.825,
          'is_approximate': true,
        },
      },
      base,
      detail: true,
    );
    expect(withMap.lokasiPeta, isNotNull);
    expect(withMap.lokasiPeta!.label, 'Kutek UI');
    expect(withMap.lokasiPeta!.point.latitude, -6.365);
    expect(withMap.lokasiPeta!.point.longitude, 106.825);
    expect(withMap.lokasiPeta!.isApproximate, isTrue);

    final listItem = CatalogItem.fromJson(
      {
        ...row(1),
        'lokasi_peta': {
          'label': 'Kutek UI',
          'latitude': -6.365,
          'longitude': 106.825,
          'is_approximate': true,
        },
      },
      base,
    );
    expect(listItem.lokasiPeta, isNull);

    for (final invalid in [
      null,
      'invalid',
      {'latitude': 95.0, 'longitude': 106.825},
      {'latitude': -6.365, 'longitude': 200.0},
      {'latitude': double.nan, 'longitude': 106.825},
      {'latitude': '-6.365', 'longitude': '106.825'},
    ]) {
      final parsed = CatalogItem.fromJson(
        {...row(1), 'deskripsi': 'Deskripsi', 'lokasi_peta': invalid},
        base,
        detail: true,
      );
      expect(parsed.lokasiPeta, isNull, reason: '$invalid');
    }
  });

  test('parses pickup-detail-data json_script from web detail HTML', () async {
    const html = r'''
      <html><body>
        <script id="pickup-detail-data" type="application/json">{"label": "SR Royal Kost \u0026 Kontrakan", "latitude": -6.365, "longitude": 106.825, "isApproximate": true}</script>
      </body></html>
    ''';
    final parsed = CatalogPickupMap.fromDetailHtml(html);
    expect(parsed, isNotNull);
    expect(parsed!.label, 'SR Royal Kost & Kontrakan');
    expect(parsed.point.latitude, -6.365);
    expect(parsed.point.longitude, 106.825);
    expect(parsed.isApproximate, isTrue);

    expect(CatalogPickupMap.fromDetailHtml('<html>no map</html>'), isNull);
    expect(
      CatalogPickupMap.fromDetailHtml(
        '<script id="pickup-detail-data" type="application/json">{bad}</script>',
      ),
      isNull,
    );

    final api = CatalogApi(
      baseUrl: origin,
      enableWebPickupFallback: true,
      client: MockClient((req) async {
        expect(req.url.toString(), '$origin/barang/42/');
        return http.Response(html, 200);
      }),
    );
    final loaded = await api.pickupMap(42);
    expect(loaded, isNotNull);
    expect(loaded!.label, 'SR Royal Kost & Kontrakan');
  });
}
