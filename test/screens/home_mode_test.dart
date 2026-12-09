import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pinjemin_mobile/catalog/catalog_api.dart';
import 'package:pinjemin_mobile/catalog/catalog_section.dart';
import 'package:pinjemin_mobile/routes/app_router.dart';
import 'package:pinjemin_mobile/screens/home_screen.dart';
import 'package:pinjemin_mobile/screens/lokasi/location_map.dart';
import 'package:pinjemin_mobile/screens/lokasi/nearby_items_section.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/models/transaction.dart';
import 'package:pinjemin_mobile/screens/profile_screen.dart';
import 'package:pinjemin_mobile/screens/transaksi/daftar_transaksi_page.dart';
import 'package:pinjemin_mobile/screens/transaksi/transaction_detail_page.dart';
import 'package:pinjemin_mobile/services/auth_service.dart' show kBaseUrl;
import 'package:pinjemin_mobile/services/device_location.dart';
import 'package:pinjemin_mobile/services/location_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:pinjemin_mobile/services/theme_provider.dart';
import 'package:pinjemin_mobile/services/transaction_api.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';

import '../catalog/fixtures.dart';
import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession());

  testWidgets(
    'HomeScreen adapts UI between Minjem and Minjemin modes and locks nearby map',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final catalogClient = MockClient((_) async => page([1]));
      addTearDown(catalogClient.close);
      final catalogApi = CatalogApi(baseUrl: kBaseUrl, client: catalogClient);
      addTearDown(catalogApi.close);
      final session = SessionProvider()..setProfile(sampleProfile(mode: 'renter'));

      await pumpSettled(
        tester,
        wrapWithApp(
          HomeScreen(catalogApi: catalogApi),
          request: FakeCookieRequest(),
          session: session,
        ),
      );

      expect(find.text('LOKASI KAMU'), findsOneWidget);
      expect(find.text('Lokasi belum aktif'), findsOneWidget);
      expect(find.text('Mode Minjem'), findsOneWidget);
      expect(find.text('Dasbor Minjemin'), findsNothing);

      session.setProfile(sampleProfile(mode: 'seller'));
      await tester.pumpAndSettle();

      expect(find.text('Mode Minjemin'), findsOneWidget);
      expect(find.text('Dasbor Minjemin'), findsOneWidget);
      expect(find.text('Kelola titik penjemputan'), findsOneWidget);
    },
  );

  testWidgets(
    'DaftarTransaksiPage opens Pesanan Masuk by default in Minjemin mode',
    (tester) async {
      final client = MockClient((_) async => http.Response(jsonEncode([]), 200));
      addTearDown(client.close);
      final api = TransactionApi(
        FakeCookieRequest(),
        baseUrl: 'https://transaksi-mode.pinjemin.test',
        client: client,
      );
      addTearDown(api.close);

      await pumpSettled(
        tester,
        wrapWithApp(
          DaftarTransaksiPage(api: api),
          request: FakeCookieRequest(),
          session: SessionProvider()..setProfile(sampleProfile(mode: 'seller')),
        ),
      );

      final toggle = tester.widget<SegmentedButton<bool>>(
        find.byType(SegmentedButton<bool>),
      );
      expect(toggle.selected, {true});
      expect(
        find.text('Pantau pesanan masuk untuk barang yang kamu sewakan.'),
        findsOneWidget,
      );
    },
  );

  test('AppRouter resolves named routes and returns null for unknown routes', () {
    expect(
      AppRouter.onGenerateRoute(const RouteSettings(name: AppRoutes.savedLocations)),
      isNotNull,
    );
    expect(
      AppRouter.onGenerateRoute(const RouteSettings(name: '/unknown-route')),
      isNull,
    );
  });

  testWidgets('LeftDrawer switches between light and dark themes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalogClient = MockClient((_) async => page([1]));
    addTearDown(catalogClient.close);
    final catalogApi = CatalogApi(baseUrl: kBaseUrl, client: catalogClient);
    addTearDown(catalogApi.close);
    final themeProvider = ThemeProvider();

    await pumpSettled(
      tester,
      wrapWithApp(
        HomeScreen(catalogApi: catalogApi),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
        theme: themeProvider,
      ),
    );

    expect(themeProvider.isDark, isFalse);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    final toggle = find.widgetWithText(SwitchListTile, 'Mode gelap');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(themeProvider.isDark, isTrue);
    expect(find.text('Tampilan gelap aktif'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );
    expect(
      find.descendant(
        of: find.byType(PinjeminAppBar),
        matching: find.image(const AssetImage('assets/images/logo_on_dark.png')),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byType(TileLayer),
        matching: find.byType(ColorFiltered),
      ),
      findsWidgets,
    );
  });

  test('ThemeProvider persists dark mode preference and reloads it', () async {
    final provider = ThemeProvider();
    await provider.setDark(true);
    expect(provider.isDark, isTrue);

    final reloaded = ThemeProvider();
    await reloaded.load();
    expect(reloaded.isDark, isTrue);
  });

  testWidgets('HomeScreen places nearby and catalog side-by-side on tablet', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalogClient = MockClient((_) async => page([1]));
    addTearDown(catalogClient.close);
    final catalogApi = CatalogApi(baseUrl: kBaseUrl, client: catalogClient);
    addTearDown(catalogApi.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        HomeScreen(catalogApi: catalogApi),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    final nearbyX = tester.getTopLeft(find.byType(NearbyItemsSection)).dx;
    final catalogX = tester.getTopLeft(find.byType(CatalogSection)).dx;
    expect(nearbyX, lessThan(catalogX));
  });

  testWidgets('NearbyItemsSection unlocks with position and updates 1km/2km circle', (
    tester,
  ) async {
    final radii = <String>[];
    final client = MockClient((request) async {
      radii.add(request.url.queryParameters['radius'] ?? '');
      return http.Response(
        jsonEncode({
          'items': [
            {
              'name': 'Tripod Mini',
              'price': 'Rp 10.000/hari',
              'area': 'Kukusan',
              'distance_km': 0.5,
              'latitude': -6.362,
              'longitude': 106.828,
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    final api = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://nearby-radius.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        Scaffold(
          body: ListView(
            children: [
              NearbyItemsSection(
                api: api,
                position: const LatLng(-6.3621, 106.8279),
              ),
            ],
          ),
        ),
        request: FakeCookieRequest(),
      ),
    );

    expect(find.text('Lokasi belum aktif'), findsNothing);
    expect(find.text('Tripod Mini'), findsOneWidget);
    expect(radii, ['1']);
    expect(
      tester.widget<LocationMap>(find.byType(LocationMap)).radiusMeters,
      1000.0,
    );

    await tester.tap(find.text('2 km'));
    await tester.pumpAndSettle();

    expect(radii, ['1', '2']);
    expect(
      tester.widget<LocationMap>(find.byType(LocationMap)).radiusMeters,
      2000.0,
    );
  });

  testWidgets('tapping a nearby item navigates directly to CatalogDetail', (
    tester,
  ) async {
    addTearDown(clearCachedDeviceLocation);
    final locationClient = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'items': [
            {
              'id': 7,
              'name': 'Tripod Mini',
              'price': 'Rp 10.000/hari',
              'area': 'Kukusan',
              'distance_km': 0.5,
              'latitude': -6.362,
              'longitude': 106.828,
            },
          ],
        }),
        200,
      );
    });
    addTearDown(locationClient.close);
    final locationApi = LocationApi(
      FakeCookieRequest(),
      baseUrl: 'https://nearby-tap.pinjemin.test',
      client: locationClient,
    );
    addTearDown(locationApi.close);

    final catalogClient = MockClient((request) async {
      if (request.url.path == '${catalogPath}7/') {
        return detail(
          7,
          overrides: {
            'nama': 'Tripod Mini',
            'area_penjemputan': 'Kutek UI',
          },
        );
      }
      throw StateError('Unexpected request: ${request.url}');
    });
    addTearDown(catalogClient.close);
    final catalogApi = CatalogApi(baseUrl: kBaseUrl, client: catalogClient);
    addTearDown(catalogApi.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        Scaffold(
          body: ListView(
            children: [
              NearbyItemsSection(
                api: locationApi,
                catalogApi: catalogApi,
                position: const LatLng(-6.3621, 106.8279),
              ),
            ],
          ),
        ),
        request: FakeCookieRequest(),
      ),
    );

    await tester.tap(find.text('Tripod Mini'));
    await tester.pumpAndSettle();

    expect(find.text('Detail barang'), findsOneWidget);
    expect(find.text('Tripod Mini'), findsOneWidget);
    expect(find.text('Kutek UI'), findsOneWidget);
  });

  testWidgets('TransactionDetailPage shows role-aware WhatsApp button for confirmed orders', (
    tester,
  ) async {
    final orderJson = {
      'id': 'order-wa-1',
      'item_name': 'Kamera Sony',
      'role': 'owner',
      'partner_name': 'Budi',
      'status': 'dikonfirmasi',
      'stage': 'Berlangsung',
      'pickup_location': 'Gerbang Kutek',
      'whatsapp_url': 'https://wa.me/6281234567890?text=Halo',
      'actions': <String>[],
    };
    final client = MockClient((_) async => http.Response(jsonEncode(orderJson), 200));
    addTearDown(client.close);
    final api = TransactionApi(
      FakeCookieRequest(),
      baseUrl: 'https://wa-detail.pinjemin.test',
      client: client,
    );
    addTearDown(api.close);

    await pumpSettled(
      tester,
      wrapWithApp(
        TransactionDetailPage(
          initial: RentalTransaction.fromJson(orderJson),
          api: api,
        ),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );

    expect(find.text('Hubungi peminjam via WhatsApp'), findsOneWidget);
  });

  testWidgets(
    'TransactionDetailPage hides check-payment and allows rating when completed',
    (tester) async {
      var reviewed = false;
      final client = MockClient((request) async {
        if (request.method == 'POST' && request.url.path.endsWith('/review/')) {
          reviewed = true;
        }
        return http.Response(
          jsonEncode({
            'id': 'order-done-1',
            'item_name': 'Proyektor Mini',
            'role': 'borrower',
            'partner_name': 'Fauzan',
            'status': 'selesai',
            'stage': 'Selesai',
            'pickup_location': 'Gerbang Kutek',
            'actions': ['check-payment', if (!reviewed) 'review'],
            if (reviewed)
              'review': {
                'rating': 5,
                'komentar': 'Barang mulus dan sangat membantu.',
              },
          }),
          200,
        );
      });
      addTearDown(client.close);
      final api = TransactionApi(
        FakeCookieRequest(),
        baseUrl: 'https://review-detail.pinjemin.test',
        client: client,
      );
      addTearDown(api.close);

      await pumpSettled(
        tester,
        wrapWithApp(
          TransactionDetailPage(
            initial: RentalTransaction.fromJson({
              'id': 'order-done-1',
              'item_name': 'Proyektor Mini',
              'role': 'borrower',
              'partner_name': 'Fauzan',
              'status': 'selesai',
              'stage': 'Selesai',
              'actions': ['check-payment', 'review'],
            }),
            api: api,
          ),
          request: FakeCookieRequest(),
          session: SessionProvider()..setProfile(sampleProfile()),
        ),
      );

      // Tombol Periksa pembayaran tidak tampil saat pesanan sudah selesai.
      expect(find.text('Periksa pembayaran'), findsNothing);
      expect(find.text('Beri Rating & Ulasan Pemilik'), findsOneWidget);

      await tester.tap(find.text('Beri Rating & Ulasan Pemilik'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Barang mulus dan sangat membantu.',
      );
      await tester.tap(find.text('Kirim Ulasan'));
      await tester.pumpAndSettle();

      expect(reviewed, isTrue);
      expect(find.text('Ulasan yang Kamu Berikan'), findsOneWidget);
      expect(find.text('(5/5)'), findsOneWidget);
      expect(
        find.text('"Barang mulus dan sangat membantu."'),
        findsOneWidget,
      );
      expect(find.text('Beri Rating & Ulasan Pemilik'), findsNothing);
    },
  );

  testWidgets('ProfileScreen displays received reviews with reviewer, item, stars, and comment', (
    tester,
  ) async {
    final base = sampleProfile();
    final withReviews = Profile(
      id: base.id,
      username: base.username,
      npm: base.npm,
      fullName: base.fullName,
      kodeOrg: base.kodeOrg,
      angkatan: base.angkatan,
      phone: base.phone,
      bio: base.bio,
      location: base.location,
      photoUrl: base.photoUrl,
      mode: base.mode,
      modeLabel: base.modeLabel,
      isSeller: base.isSeller,
      isOnboarded: base.isOnboarded,
      completeness: base.completeness,
      createdAt: base.createdAt,
      reputation: const Reputation(rating: 5.0, reviewCount: 2, doneCount: 2),
      reviews: const [
        ProfileReview(
          reviewerName: 'Alphard Qodaruddin',
          itemName: 'Binatang',
          rating: 5,
          komentar: 'barang diterima dan berfungsi dengan sesuai',
          createdAtLabel: '31 October 2026 00:33 WIB',
        ),
        ProfileReview(
          reviewerName: 'Chelsea Stania',
          itemName: 'Payung',
          rating: 4,
          komentar: 'pengambilan cepat dan ramah',
          createdAtLabel: '1 November 2026 09:10 WIB',
        ),
      ],
    );

    await pumpSettled(
      tester,
      wrapWithApp(
        const ProfileScreen(),
        request: FakeCookieRequest(),
        session: SessionProvider()..setProfile(withReviews),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Lihat semua ulasan (2)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Lihat semua ulasan (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Alphard Qodaruddin'), findsOneWidget);
    expect(find.text('Chelsea Stania'), findsNothing);
    expect(
      find.text('"barang diterima dan berfungsi dengan sesuai"'),
      findsOneWidget,
    );

    await tester.tap(find.text('Lihat semua ulasan (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Semua ulasan (2)'), findsOneWidget);
    expect(find.text('Chelsea Stania'), findsOneWidget);
    expect(find.text('"pengambilan cepat dan ramah"'), findsOneWidget);
  });
}
