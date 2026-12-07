import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pinjemin_mobile/main.dart';
import 'package:pinjemin_mobile/screens/barang/daftar_barang_page.dart';
import 'package:pinjemin_mobile/screens/help_center_screen.dart';
import 'package:pinjemin_mobile/screens/home_screen.dart';
import 'package:pinjemin_mobile/screens/kategori/browse_page.dart';
import 'package:pinjemin_mobile/screens/login_screen.dart';
import 'package:pinjemin_mobile/screens/lokasi/peta_barang_page.dart';
import 'package:pinjemin_mobile/screens/lokasi/saved_locations_page.dart';
import 'package:pinjemin_mobile/screens/profile_screen.dart';
import 'package:pinjemin_mobile/screens/transaksi/daftar_transaksi_page.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';
import 'package:pinjemin_mobile/services/location_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:pinjemin_mobile/services/transaction_api.dart';
import 'package:pinjemin_mobile/widgets/login_required.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';

import '../helpers/fakes.dart';

const prompt = 'Masuk dulu untuk membuka halaman ini.';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession(loggedIn: false));

  Future<void> pumpHome(WidgetTester tester, SessionProvider session) => pumpSettled(
        tester,
        wrapWithApp(const HomeScreen(), request: FakeCookieRequest(), session: session),
      );

  Future<void> openDrawerItem(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Open navigation menu').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('guests see a login button and no mode', (tester) async {
    await pumpHome(tester, SessionProvider());

    expect(find.text('Halo!'), findsOneWidget);
    expect(find.text('Minjem'), findsNothing);
    expect(
      find.descendant(of: find.byType(ModeChip), matching: find.byType(Text)),
      findsNothing,
    );

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    // Guests can change their mind
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('guests can open the public pages', (tester) async {
    await pumpHome(tester, SessionProvider());

    final pages = {
      'Jelajahi Barang': BrowsePage,
      'Peta Barang': PetaBarangPage,
      'Bantuan': HelpCenterScreen,
    };
    for (final entry in pages.entries) {
      await openDrawerItem(tester, entry.key);
      expect(find.byType(entry.value), findsOneWidget, reason: entry.key);
      expect(find.text(prompt), findsNothing);
    }
  });

  testWidgets('guests get a login prompt on the private pages', (tester) async {
    await pumpHome(tester, SessionProvider());

    final pages = {
      'Barang Saya': DaftarBarangPage,
      'Transaksi': DaftarTransaksiPage,
      'Profil': ProfileScreen,
    };
    for (final entry in pages.entries) {
      await openDrawerItem(tester, entry.key);
      expect(find.text(prompt), findsOneWidget, reason: entry.key);
      expect(find.byType(entry.value), findsNothing, reason: entry.key);
    }
  });

  testWidgets('saved locations are private and keep a back button', (tester) async {
    await pumpHome(tester, SessionProvider());
    await openDrawerItem(tester, 'Peta Barang');

    final button = find.text('Lokasi Tersimpan');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find
          .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
          .first,
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text(prompt), findsOneWidget);
    expect(find.byType(SavedLocationsPage), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PetaBarangPage), findsOneWidget);
  });

  testWidgets('the drawer offers login to guests only', (tester) async {
    final session = SessionProvider();
    await pumpHome(tester, session);

    await openDrawerItem(tester, 'Masuk');
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.pageBack();
    session.setProfile(sampleProfile());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk'), findsNothing);
  });

  testWidgets('logging in continues to the page that asked for it', (tester) async {
    final session = SessionProvider();
    final request = FakeCookieRequest(responders: {
      'GET /akun/api/sso/start/': (_) => {'status': true, 'login_url': 'https://sso.test'},
      'POST /akun/api/sso/exchange/': (_) => {'status': true, 'profile': profileJson()},
    });
    await pumpSettled(
      tester,
      wrapWithApp(
        const LoginRequired(title: 'Profil', child: ProfileScreen()),
        request: request,
        session: session,
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => LoginScreen(launchSso: (context, url, prefix) async => 'ST-1'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Roisul Umam'), findsOneWidget);
  });

  testWidgets('a private page disappears when the session ends', (tester) async {
    final session = SessionProvider()..setProfile(sampleProfile());
    await pumpHome(tester, session);
    await openDrawerItem(tester, 'Profil');
    expect(find.text('2506620210 · Angkatan 2025'), findsOneWidget);

    session.clear();
    await tester.pumpAndSettle();

    expect(find.text('2506620210 · Angkatan 2025'), findsNothing);
    expect(find.text(prompt), findsOneWidget);
  });

  testWidgets('logging out leads to the guest home with nothing to go back to', (tester) async {
    mockStoredSession();
    final request = FakeCookieRequest(responders: {
      'GET /akun/api/me/': (_) => {'status': true, 'profile': profileJson()},
    });
    final client = MockClient((_) async => http.Response('', 302));
    await http.runWithClient(() async {
      await pumpSettled(tester, PinjeminApp(request: request));
      await openDrawerItem(tester, 'Profil');
      await tester.scrollUntilVisible(
        find.text('Keluar'),
        200,
        scrollable: find
            .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
            .first,
      );
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
    }, () => client);

    expect(find.text('Halo!'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    expect(request.cookies, isEmpty);
  });

  testWidgets('a failed logout keeps the user logged in', (tester) async {
    mockStoredSession();
    final session = SessionProvider()..setProfile(sampleProfile());
    final client = MockClient((_) async => http.Response('Forbidden', 403));
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(const ProfileScreen(), request: FakeCookieRequest(), session: session),
      );
      await tester.scrollUntilVisible(find.text('Keluar'), 200);
      await tester.tap(find.text('Keluar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }, () => client);

    expect(find.textContaining('Gagal keluar'), findsOneWidget);
    expect(session.isLoggedIn, isTrue);
  });

  group('session recheck', () {
    Future<SessionProvider> recheckWith(FakeResponder me) async {
      mockStoredSession();
      final session = SessionProvider()..setProfile(sampleProfile());
      await session.recheck(
        AuthService(FakeCookieRequest(responders: {'GET /akun/api/me/': me})),
      );
      return session;
    }

    test('clears an expired session', () async {
      final session = await recheckWith((_) => {'status': false});
      expect(session.isLoggedIn, isFalse);
    });

    test('keeps and refreshes a live session', () async {
      final session =
          await recheckWith((_) => {'status': true, 'profile': profileJson(mode: 'seller')});
      expect(session.isSeller, isTrue);
    });

    test('keeps the session when the server is unreachable', () async {
      final session = await recheckWith((_) => throw const SocketException('offline'));
      expect(session.isLoggedIn, isTrue);
    });

    test('is triggered by a denied private request only', () async {
      var checks = 0;
      Future<void> onDenied() async => checks++;
      final client = MockClient((_) async => http.Response('{}', 403));
      final locations =
          LocationApi(FakeCookieRequest(), client: client, onAccessDenied: onDenied);
      final orders =
          TransactionApi(FakeCookieRequest(), client: client, onAccessDenied: onDenied);

      await expectLater(locations.nearby(const LatLng(0, 0), 1), throwsA(isA<ApiException>()));
      expect(checks, 0);
      await expectLater(locations.savedLocations(), throwsA(isA<ApiException>()));
      await expectLater(orders.history(), throwsA(isA<ApiException>()));
      expect(checks, 2);
    });
  });

  testWidgets('an expired session turns the transactions page into a login prompt',
      (tester) async {
    mockStoredSession();
    final session = SessionProvider()..setProfile(sampleProfile());
    final request = FakeCookieRequest(responders: {
      'GET /akun/api/me/': (_) => {'status': false},
    });
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(
          const LoginRequired(title: 'Transaksi', child: DaftarTransaksiPage()),
          request: request,
          session: session,
        ),
      );
    }, () => MockClient((_) async => http.Response('{}', 403)));

    expect(session.isLoggedIn, isFalse);
    expect(find.text(prompt), findsOneWidget);
  });

  group('location detection as a guest', () {
    Future<http.Request> detect(FakeCookieRequest request) async {
      late http.Request sent;
      final api = LocationApi(
        request,
        client: MockClient((outgoing) async {
          sent = outgoing;
          return http.Response('{"label": "Beji"}', 200);
        }),
      );
      expect(await api.currentArea(const LatLng(-6.36, 106.83)), 'Beji');
      return sent;
    }

    FakeCookieRequest guest() {
      final request = FakeCookieRequest();
      request.responders['GET /akun/api/sso/start/'] = (_) {
        request.setCookiesOnNextResponse = {'csrftoken': 'guest-token'};
        return {'status': true, 'login_url': 'https://sso.test'};
      };
      return request;
    }

    test('fetches a CSRF cookie first, once', () async {
      final request = guest();
      final sent = await detect(request);
      expect(sent.headers['X-CSRFToken'], 'guest-token');
      expect(sent.headers['Cookie'], contains('csrftoken=guest-token'));

      await detect(request);
      expect(request.calls, hasLength(1));
    });

    test('replaces a stored token that is no longer in the cookie header', () async {
      mockStoredSession();
      final stored = guest();
      await stored.init();
      stored.headers.remove('cookie');

      final sent = await detect(stored);
      expect(sent.headers['Cookie'], contains('csrftoken=guest-token'));
    });
  });
}
