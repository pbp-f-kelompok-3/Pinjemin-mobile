import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/screens/barang/daftar_barang_page.dart';
import 'package:pinjemin_mobile/screens/help_center_screen.dart';
import 'package:pinjemin_mobile/screens/kategori/browse_page.dart';
import 'package:pinjemin_mobile/screens/lokasi/saved_locations_page.dart';
import 'package:pinjemin_mobile/screens/transaksi/daftar_transaksi_page.dart';
import 'package:pinjemin_mobile/screens/login_screen.dart';
import 'package:pinjemin_mobile/screens/barang/tambah_barang_page.dart';
import 'package:pinjemin_mobile/widgets/left_drawer.dart';
import 'package:pinjemin_mobile/screens/profile_screen.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';

import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession(loggedIn: false));

  SessionProvider sessionWith({
    String mode = 'renter',
    String fullName = 'Roisul Umam',
  }) =>
      SessionProvider()
        ..setProfile(sampleProfile(mode: mode, fullName: fullName));

  const home = Scaffold(
    appBar: PinjeminAppBar(),
    drawer: LeftDrawer(),
    body: Text('Public Home'),
  );

  testWidgets('signed-in app bar has a listing CTA', (tester) async {
    await pumpSettled(
      tester,
      wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
    );

    expect(find.text('Sewakan'), findsOneWidget);
  });

  testWidgets('mode chip follows the provider', (tester) async {
    final session = sessionWith();
    await pumpSettled(
      tester,
      wrapWithApp(
        const Scaffold(body: ModeChip()),
        request: FakeCookieRequest(),
        session: session,
      ),
    );

    session.setProfile(sampleProfile(mode: 'seller'));
    await tester.pumpAndSettle();

    expect(find.text('Minjemin'), findsOneWidget);
  });

  testWidgets('app bar can show a page title instead of the logo', (
    tester,
  ) async {
    await pumpSettled(
      tester,
      wrapWithApp(
        const Scaffold(appBar: PinjeminAppBar(title: 'Profil')),
        request: FakeCookieRequest(),
        session: sessionWith(),
      ),
    );

    expect(find.text('Profil'), findsOneWidget);
    expect(find.bySemanticsLabel('Pinjemin'), findsNothing);
  });

  testWidgets('drawer shows the user and goes back to the home screen', (
    tester,
  ) async {
    await pumpSettled(
      tester,
      wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
    );

    // Push a second page, then use the drawer on the home screen below it
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute(builder: (_) => home));
    await tester.pumpAndSettle();
    expect(find.text('Public Home'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Roisul Umam'), findsOneWidget);
    expect(find.text('2506620210'), findsOneWidget);
    expect(find.text('R'), findsOneWidget);

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isFalse);
    expect(find.text('Beranda'), findsNothing);
  });

  Future<void> openDrawerItem(WidgetTester tester, String label) async {
    final transactionPageIsOpen = find
        .byType(DaftarTransaksiPage)
        .evaluate()
        .isNotEmpty;
    await tester.tap(find.byTooltip('Open navigation menu').last);
    if (transactionPageIsOpen) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    } else {
      await tester.pumpAndSettle();
    }
    final item = find.descendant(
      of: find.byType(Drawer),
      matching: find.text(label),
    );
    await tester.ensureVisible(item);
    await tester.tap(item);
    if (label == 'Transaksi') {
      // The history request is asynchronous, so the loading indicator remains
      // active until the endpoint responds.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    } else {
      await tester.pumpAndSettle();
    }
  }

  testWidgets('drawer opens Profil and Bantuan without stacking pages', (
    tester,
  ) async {
    await pumpSettled(
      tester,
      wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    await openDrawerItem(tester, 'Profil');
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.byType(Drawer), findsNothing);

    await openDrawerItem(tester, 'Bantuan');
    expect(find.byType(HelpCenterScreen), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);

    // Back goes straight to home, not to the profile page
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('Public Home'), findsOneWidget);
    expect(navigator.canPop(), isFalse);
  });

  testWidgets('drawer opens the other modules\' pages', (tester) async {
    final client = MockClient((request) async {
      return http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
      );

      final pages = {
        'Jelajahi Barang': BrowsePage,
        'Barang Saya': DaftarBarangPage,
        'Transaksi': DaftarTransaksiPage,
        'Lokasi Saya': SavedLocationsPage,
      };
      for (final entry in pages.entries) {
        await openDrawerItem(tester, entry.key);
        expect(find.byType(entry.value), findsOneWidget, reason: entry.key);
      }
    }, () => client);
  });

  testWidgets('Beranda in the drawer closes it on the home screen', (
    tester,
  ) async {
    await pumpSettled(
      tester,
      wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
    );

    await openDrawerItem(tester, 'Beranda');
    expect(find.byType(Drawer), findsNothing);
    expect(find.text('Public Home'), findsOneWidget);
  });

  testWidgets(
    'guest listing CTA keeps its public context and never calls the private action',
    (tester) async {
      var invoked = false;
      final request = FakeCookieRequest();
      await pumpSettled(tester, wrapWithApp(home, request: request));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: PinjeminAppBar(onSewakan: () => invoked = true),
            body: const Text('Public detail'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(TambahBarangPage), findsNothing);
      expect(invoked, isFalse);
      expect(request.calls, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Public detail'), findsOneWidget);
    },
  );

  testWidgets('guest can browse and open help without login', (tester) async {
    final client = MockClient((_) async => http.Response('[]', 200));
    addTearDown(client.close);
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(home, request: FakeCookieRequest()),
      );
      await openDrawerItem(tester, 'Jelajahi Barang');
      expect(find.byType(BrowsePage), findsOneWidget);
      await openDrawerItem(tester, 'Bantuan');
      expect(find.byType(HelpCenterScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    }, () => client);
  });

  testWidgets('signed-in listing CTA opens the form', (tester) async {
    final client = MockClient((_) async => http.Response('[]', 200));
    addTearDown(client.close);
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(home, request: FakeCookieRequest(), session: sessionWith()),
      );
      await tester.tap(find.text('Sewakan'));
      await tester.pumpAndSettle();
      expect(find.byType(TambahBarangPage), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    }, () => client);
  });

  testWidgets('successful logout removes the private stack', (tester) async {
    mockStoredSession();
    final session = sessionWith();
    final client = MockClient(
      (request) async => switch (request.url.path) {
        '/barang/api/' => http.Response('[]', 200),
        '/akun/logout/' => http.Response('', 302),
        _ => throw StateError('Unexpected request path: ${request.url.path}'),
      },
    );
    addTearDown(client.close);
    await http.runWithClient(() async {
      await pumpSettled(
        tester,
        wrapWithApp(home, request: FakeCookieRequest(), session: session),
      );
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await openDrawerItem(tester, 'Barang Saya');
      expect(find.byType(DaftarBarangPage), findsOneWidget);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Keluar'), 250);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(session.isLoggedIn, isFalse);
      expect(navigator.canPop(), isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Public Home'), findsOneWidget);
      expect(find.byType(DaftarBarangPage, skipOffstage: false), findsNothing);
    }, () => client);
  });

  testWidgets(
    'expired inventory clears the profile and removes private pages',
    (tester) async {
      mockStoredSession();
      final session = sessionWith();
      final request = FakeCookieRequest();
      final client = MockClient((_) async => http.Response('{}', 401));
      addTearDown(client.close);
      await http.runWithClient(() async {
        await pumpSettled(
          tester,
          wrapWithApp(home, request: request, session: session),
        );
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
        );
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const DaftarBarangPage()),
        );
        await tester.pumpAndSettle();
        expect(session.isLoggedIn, isFalse);
        expect(request.cookies, isEmpty);
        expect(find.text('Public Home'), findsOneWidget);
        expect(navigator.canPop(), isFalse);
        await tester.tap(find.text('Masuk'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      }, () => client);
    },
  );

  testWidgets('drawer handles a missing profile', (tester) async {
    await pumpSettled(tester, wrapWithApp(home, request: FakeCookieRequest()));

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Tamu'), findsOneWidget);
    for (final private in [
      'Profil',
      'Barang Saya',
      'Tambah Barang',
      'Transaksi',
      'Lokasi Saya',
    ]) {
      expect(find.text(private), findsNothing);
    }
    expect(find.text('Jelajahi Barang'), findsOneWidget);
    expect(find.text('Bantuan'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Masuk')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Public Home'), findsOneWidget);
  });
}
