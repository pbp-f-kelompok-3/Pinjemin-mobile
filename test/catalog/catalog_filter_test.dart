import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/catalog/catalog_api.dart';
import 'package:pinjemin_mobile/catalog/catalog_section.dart';
import 'package:pinjemin_mobile/main.dart' show PinjeminTheme;

import '../helpers/fakes.dart' show setUpTestEnvironment;
import 'fixtures.dart';

const categoriesPath = '${catalogPath}kategori/';

http.Response _categories() => http.Response(
  jsonEncode([
    {'id': 3, 'nama': 'Alat'},
  ]),
  200,
);

http.Response _filtered(List<int> items, {String? next}) => http.Response(
  page(items, next: next).body,
  200,
  headers: {'x-catalog-filters': '1'},
);

Future<void> _showCatalog(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler, {
  GlobalKey<CatalogSectionState>? key,
  Size size = const Size(800, 1000),
  ThemeData? theme,
  TextScaler? textScaler,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final client = MockClient(handler);
  addTearDown(client.close);
  final api = CatalogApi(baseUrl: origin, client: client);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      builder: textScaler == null
          ? null
          : (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: textScaler),
              child: child!,
            ),
      home: Scaffold(
        body: ListView(
          children: [CatalogSection(key: key, api: api)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String name) => find.byKey(ValueKey('catalog-$name'));

Future<void> _choose(WidgetTester tester, String field, String label) async {
  await _tap(tester, _field(field));
  await _tap(tester, find.text(label).last);
}

void main() {
  setUpAll(setUpTestEnvironment);

  for (final brightness in Brightness.values) {
    testWidgets('filter layout adapts in ${brightness.name} mode', (
      tester,
    ) async {
      final narrow = brightness == Brightness.dark;
      final requests = <Map<String, String>>[];
      await _showCatalog(
        tester,
        (request) async {
          if (request.url.path == categoriesPath) return _categories();
          requests.add(request.url.queryParameters);
          return page([1]);
        },
        size: narrow ? const Size(320, 640) : const Size(800, 1000),
        theme: narrow ? PinjeminTheme.buildDark() : PinjeminTheme.build(),
        textScaler: narrow ? const TextScaler.linear(1.5) : null,
      );
      await _tap(tester, find.text('Filter & urutan'));

      expect(find.text('Kategori barang'), findsOneWidget);
      expect(find.text('Harga'), findsOneWidget);
      expect(find.text('Urutan hasil'), findsOneWidget);
      final min = tester.getRect(_field('min-price'));
      final max = tester.getRect(_field('max-price'));
      if (narrow) {
        expect(max.top, greaterThan(min.bottom));
      } else {
        expect(max.top, min.top);
        expect(max.left, greaterThan(min.right));
      }
      expect(find.text('Terapkan').hitTestable(), findsOneWidget);
      await _tap(tester, find.text('Batal'));
      expect(requests, [<String, String>{}]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'applies all filters, preserves them across pagination and refresh, and resets',
    (tester) async {
      final key = GlobalKey<CatalogSectionState>();
      const filters = {
        'q': 'kopi & teh',
        'kategori': '3',
        'price_type': 'sewa',
        'min_price': '0',
        'max_price': '10000',
        'sort': 'harga_asc',
      };
      final requests = <Map<String, String>>[];
      await _showCatalog(tester, (request) async {
        if (request.url.path == categoriesPath) return _categories();
        expect(request.url.path, catalogPath);
        final query = request.url.queryParameters;
        requests.add(query);
        if (query.isEmpty) return page([1], next: '?page=2');
        if (query['page'] != null) return _filtered([3]);
        return _filtered([2], next: '?page=2');
      }, key: key);

      await tester.enterText(_field('search'), ' kopi & teh ');
      await _tap(tester, find.text('Filter & urutan'));
      await _choose(tester, 'category', 'Alat');
      await _choose(tester, 'price-type', 'Sewa');
      await _choose(tester, 'sort', 'Harga terendah');
      await tester.enterText(_field('min-price'), '0');
      await tester.enterText(_field('max-price'), '10000');
      await _tap(tester, find.text('Terapkan'));
      expect(find.text('Barang 2'), findsOneWidget);
      expect(find.text('Barang 1'), findsNothing);
      expect(requests, [{}, filters]);

      await _tap(tester, find.text('Selanjutnya'));
      expect(find.text('Barang 3'), findsOneWidget);
      await key.currentState!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Barang 2'), findsOneWidget);
      await _tap(tester, find.text('Reset filter'));
      expect(find.text('Barang 1'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('search')).controller!.text,
        isEmpty,
      );
      expect(requests, [
        {},
        filters,
        {...filters, 'page': '2'},
        filters,
        {},
      ]);
    },
  );

  testWidgets(
    'rejects invalid price bounds and distinguishes a filtered empty result',
    (tester) async {
      final requests = <Map<String, String>>[];
      await _showCatalog(tester, (request) async {
        if (request.url.path == categoriesPath) return _categories();
        final query = request.url.queryParameters;
        requests.add(query);
        return query.isEmpty ? page([1]) : _filtered([]);
      });
      await _tap(tester, find.text('Filter & urutan'));
      await tester.enterText(_field('min-price'), '-1');
      await _tap(tester, find.text('Terapkan'));
      expect(find.text('Masukkan angka bulat ≥ 0.'), findsOneWidget);
      await tester.enterText(_field('min-price'), '2147483648');
      await _tap(tester, find.text('Terapkan'));
      expect(find.text('Harga maksimal Rp 2.147.483.647.'), findsOneWidget);
      await tester.enterText(_field('min-price'), '20');
      await tester.enterText(_field('max-price'), '10');
      await _tap(tester, find.text('Terapkan'));
      expect(find.text('Harga maksimum di bawah minimum.'), findsOneWidget);
      expect(requests, [{}]);

      await tester.enterText(_field('max-price'), '30');
      await _tap(tester, find.text('Terapkan'));
      expect(
        find.text('Tidak ada barang yang cocok dengan filter.'),
        findsOneWidget,
      );
      expect(requests.last, {'min_price': '20', 'max_price': '30'});
    },
  );

  testWidgets(
    'old server allows browsing but filtered responses are not shown',
    (tester) async {
      await _showCatalog(tester, (request) async {
        if (request.url.path == categoriesPath) return http.Response('', 404);
        return page(request.url.hasQuery ? [9] : [1]);
      });
      expect(find.text('Barang 1'), findsOneWidget);
      await _tap(tester, find.text('Filter & urutan'));
      expect(
        find.text('Filter katalog belum tersedia di server.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Batal'));
      await tester.enterText(_field('search'), 'kopi');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        find.text('Filter katalog belum tersedia di server.'),
        findsOneWidget,
      );
      expect(find.text('Barang 9'), findsNothing);
      expect(find.text('Barang 1'), findsNothing);
      await _tap(tester, find.text('Reset filter'));
      expect(find.text('Barang 1'), findsOneWidget);
    },
  );

  testWidgets('slow filtered response cannot replace a later search', (
    tester,
  ) async {
    final slow = Completer<http.Response>();
    await _showCatalog(tester, (request) async {
      return switch (request.url.queryParameters['q']) {
        'lama' => slow.future,
        'baru' => _filtered([3]),
        _ => page([1]),
      };
    });
    await tester.enterText(_field('search'), 'lama');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(find.text('Barang 1'), findsNothing);
    await tester.enterText(_field('search'), 'baru');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Barang 3'), findsOneWidget);
    slow.complete(_filtered([2]));
    await tester.pumpAndSettle();
    expect(find.text('Barang 3'), findsOneWidget);
    expect(find.text('Barang 2'), findsNothing);
  });
}
