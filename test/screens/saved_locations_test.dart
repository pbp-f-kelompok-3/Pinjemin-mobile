import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/screens/lokasi/location_map.dart';
import 'package:pinjemin_mobile/screens/lokasi/pickup_location_form.dart';
import 'package:pinjemin_mobile/screens/lokasi/saved_locations_page.dart';
import 'package:pinjemin_mobile/services/location_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession());

  const locations = [
    {
      'id': 1,
      'label': 'Kos Kukusan',
      'address': 'Jl. K.H.M. Usman No. 21',
      'latitude': -6.3621,
      'longitude': 106.8279,
    },
    {
      'id': 2,
      'label': 'Stasiun UI',
      'address': 'Pondok Cina, Depok',
      'latitude': -6.3606,
      'longitude': 106.8317,
    },
  ];

  testWidgets('debounces search input and filters saved locations', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = MockClient(
      (_) async => http.Response(jsonEncode(locations), 200),
    );
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://saved-search.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        SavedLocationsPage(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    expect(find.text('Kos Kukusan'), findsWidgets);
    expect(find.text('Stasiun UI'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Stasiun');
    // Before 300ms debounce fires, both tiles are still present.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Kos Kukusan'), findsWidgets);

    // After debounce completes, list filters down to Stasiun UI.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Stasiun UI'), findsWidgets);
    expect(find.text('Jl. K.H.M. Usman No. 21'), findsNothing);
  });

  testWidgets('optimistically deletes a location and rolls back on failure', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final deleteCompleter = Completer<http.Response>();
    final client = MockClient((request) async {
      if (request.method == 'DELETE') return deleteCompleter.future;
      return http.Response(jsonEncode(locations), 200);
    });
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://saved-optimistic.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        SavedLocationsPage(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    final menuButton = find.byTooltip('Opsi lokasi Stasiun UI');
    await tester.ensureVisible(menuButton);
    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus lokasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pump(const Duration(milliseconds: 200));

    // Immediately removed before server responds (optimistic UI).
    expect(find.text('Stasiun UI'), findsNothing);

    // Server rejects -> item is restored and error is shown.
    deleteCompleter.complete(
      http.Response(jsonEncode({'detail': 'error'}), 500),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stasiun UI'), findsOneWidget);
    expect(
      find.text('Layanan lokasi belum tersedia. Coba lagi nanti.'),
      findsOneWidget,
    );
  });

  testWidgets('renders 2-pane master-detail layout on tablet width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final client = MockClient(
      (_) async => http.Response(jsonEncode(locations), 200),
    );
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://saved-tablet.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        SavedLocationsPage(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.byType(LocationMap), findsOneWidget);
  });

  testWidgets('falls back to offline cache and shows offline banner when disconnected', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var offline = false;
    final client = MockClient((_) async {
      if (offline) throw http.ClientException('offline');
      return http.Response(jsonEncode(locations), 200);
    });
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://saved-offline.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    // Prime cache while online.
    final loaded = await api.savedLocations();
    expect(loaded.length, 2);
    expect(api.lastLoadedFromCache, isFalse);

    // Switch to offline and open SavedLocationsPage.
    offline = true;
    await pumpSettled(
      tester,
      wrapWithApp(
        SavedLocationsPage(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    expect(api.lastLoadedFromCache, isTrue);
    expect(find.text('Kos Kukusan'), findsWidgets);
    expect(
      find.textContaining('Menampilkan lokasi tersimpan (offline).'),
      findsOneWidget,
    );
  });

  testWidgets('supports swipe-to-delete gesture on saved location tiles', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var deleteCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'DELETE') {
        deleteCount++;
        return http.Response(jsonEncode({'deleted': true}), 200);
      }
      return http.Response(
        jsonEncode(deleteCount > 0 ? [locations.first] : locations),
        200,
      );
    });
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://saved-swipe.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        SavedLocationsPage(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    final tile = find.byKey(const ValueKey('dismiss-location-2'));
    await tester.ensureVisible(tile);
    await tester.drag(tile, const Offset(-320, 0));
    await tester.pumpAndSettle();

    expect(find.text('Hapus lokasi?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();

    expect(deleteCount, 1);
    expect(find.text('Stasiun UI'), findsNothing);
  });

  testWidgets('PickupLocationForm adapts to tablet and shows live public area from preset', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final client = MockClient((_) async => http.Response('[]', 200));
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://pickup-form.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        PickupLocationForm(api: api),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    expect(find.text('Detail lokasi'), findsOneWidget);
    expect(find.text('Titik penjemputan di peta'), findsOneWidget);
    final fieldsX = tester.getTopLeft(find.text('Detail lokasi')).dx;
    final mapX = tester.getTopLeft(find.text('Titik penjemputan di peta')).dx;
    expect(fieldsX, lessThan(mapX));

    await tester.tap(find.widgetWithText(ActionChip, 'Kutek UI'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Area publik: Kutek UI'), findsOneWidget);
  });
}
