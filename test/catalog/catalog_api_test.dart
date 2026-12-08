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
          1: {'area_penjemputan': 'Kecamatan Sukmajaya, Kota Depok'},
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
    final second = await api.list(page: first.next!);
    expect(second.previous, 1);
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
}
