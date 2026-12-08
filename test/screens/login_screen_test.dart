import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinjemin_mobile/screens/login_screen.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession(loggedIn: false));

  FakeCookieRequest serverWith({FakeResponder? exchange}) {
    return FakeCookieRequest(
      responders: {
        'GET /akun/api/sso/start/': (_) => {
          'status': true,
          'login_url': 'https://sso.ui.ac.id/cas2/login?service=x',
        },
        'POST /akun/api/sso/exchange/':
            exchange ?? (_) => {'status': true, 'profile': profileJson()},
      },
    );
  }

  testWidgets('shows the logo, promise, title and SSO button', (tester) async {
    await pumpSettled(
      tester,
      wrapWithApp(const LoginScreen(), request: FakeCookieRequest()),
    );

    expect(
      find.image(const AssetImage('assets/images/logo_on_dark.png')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Pinjemin'), findsOneWidget);
    expect(find.text('Pinjam barang dari teman sekampus.'), findsOneWidget);
    expect(find.text('Masuk ke Pinjemin'), findsOneWidget);
    expect(find.text('Masuk dengan SSO UI'), findsOneWidget);
    expect(
      find.textContaining('hanya diketik di halaman SSO UI'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Khusus mahasiswa Universitas Indonesia'),
      findsOneWidget,
    );
  });

  group('top panel', () {
    Finder slash() => find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_SlashPainter',
    );

    testWidgets('has no app bar and no back button as the first page', (
      tester,
    ) async {
      await pumpSettled(
        tester,
        wrapWithApp(const LoginScreen(), request: FakeCookieRequest()),
      );

      expect(find.byType(AppBar), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      final style = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(style.value, SystemUiOverlayStyle.light);
    });

    testWidgets('a round back button returns to the page before', (
      tester,
    ) async {
      await pumpSettled(
        tester,
        wrapWithApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => openLogin(context),
              child: const Text('Katalog'),
            ),
          ),
          request: FakeCookieRequest(),
        ),
      );
      await tester.tap(find.text('Katalog'));
      await tester.pumpAndSettle();

      final back = find.byTooltip('Back');
      expect(back, findsOneWidget);
      expect(tester.getSize(back), const Size.square(48));
      final button = tester.widget<IconButton>(
        find.ancestor(of: back, matching: find.byType(IconButton)),
      );
      expect(button.style!.shape?.resolve({}), isA<CircleBorder>());

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.text('Katalog'), findsOneWidget);
    });

    testWidgets('the slash slides in, or stays put with reduced motion', (
      tester,
    ) async {
      double progress() =>
          (tester.widget<CustomPaint>(slash()).painter as dynamic).progress
              as double;

      await tester.pumpWidget(
        wrapWithApp(const LoginScreen(), request: FakeCookieRequest()),
      );
      expect(progress(), 0);
      await tester.pump(const Duration(milliseconds: 260));
      expect(progress(), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(progress(), 1);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        wrapWithApp(const LoginScreen(), request: FakeCookieRequest()),
      );
      expect(progress(), 1);
    });

    testWidgets('fits a small phone with large text and a landscape tablet', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final (size, scale) in [
        (const Size(320, 568), 1.3),
        (const Size(1280, 800), 1.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpWidget(const SizedBox());
        await pumpSettled(
          tester,
          wrapWithApp(const LoginScreen(), request: FakeCookieRequest()),
        );

        expect(tester.takeException(), isNull);
        final button = find.text('Masuk dengan SSO UI');
        await tester.scrollUntilVisible(button, 200);
        expect(button.hitTestable(), findsOneWidget);
        // On a wide screen the content keeps a readable width
        expect(
          tester.getSize(find.byType(ElevatedButton)).width,
          lessThanOrEqualTo(420),
        );
      }
    });
  });

  testWidgets('successful SSO login fills the session', (tester) async {
    final session = SessionProvider();
    final request = serverWith();
    String? openedUrl;
    String? openedPrefix;

    await pumpSettled(
      tester,
      wrapWithApp(
        LoginScreen(
          launchSso: (context, url, prefix) async {
            openedUrl = url;
            openedPrefix = prefix;
            return 'ST-42';
          },
        ),
        request: request,
        session: session,
      ),
    );
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(openedUrl, 'https://sso.ui.ac.id/cas2/login?service=x');
    expect(openedPrefix, api('/akun/api/sso/callback/'));
    expect(request.calls.last.body, {'ticket': 'ST-42'});
    expect(session.profile!.firstName, 'Roisul');
  });

  testWidgets(
    'successful login pops only login and preserves the public route',
    (tester) async {
      final session = SessionProvider();
      await pumpSettled(
        tester,
        wrapWithApp(
          const Scaffold(body: Text('Home')),
          request: serverWith(),
          session: session,
        ),
      );
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Public detail')),
        ),
      );
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(launchSso: (_, _, _) async => 'ST-1'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk dengan SSO UI'));
      await tester.pumpAndSettle();
      expect(session.isLoggedIn, isTrue);
      expect(find.text('Public detail'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    },
  );

  testWidgets('a new account goes back to the first route to onboard', (
    tester,
  ) async {
    final session = SessionProvider();
    final request = serverWith(
      exchange: (_) => {
        'status': true,
        'profile': profileJson(isOnboarded: false),
      },
    );
    await pumpSettled(
      tester,
      wrapWithApp(
        const Scaffold(body: Text('Home')),
        request: request,
        session: session,
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Public detail')),
      ),
    );
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(launchSso: (_, _, _) async => 'ST-1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(session.profile!.isOnboarded, isFalse);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Public detail'), findsNothing);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('closing the SSO page leaves the user on the login screen', (
    tester,
  ) async {
    final session = SessionProvider();
    final request = serverWith();

    await pumpSettled(
      tester,
      wrapWithApp(
        LoginScreen(launchSso: (context, url, prefix) async => null),
        request: request,
        session: session,
      ),
    );
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(session.isLoggedIn, isFalse);
    expect(request.calls, hasLength(1));
    expect(find.text('Masuk dengan SSO UI'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });

  testWidgets('shows the server message when the account is rejected', (
    tester,
  ) async {
    final request = serverWith(
      exchange: (_) => {
        'status': false,
        'message': 'Pinjemin hanya untuk mahasiswa Universitas Indonesia.',
      },
    );

    await pumpSettled(
      tester,
      wrapWithApp(
        LoginScreen(launchSso: (context, url, prefix) async => 'ST-1'),
        request: request,
      ),
    );
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pinjemin hanya untuk mahasiswa Universitas Indonesia.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('shows a loading state while the SSO page is open', (
    tester,
  ) async {
    final ssoPage = Completer<String?>();

    await pumpSettled(
      tester,
      wrapWithApp(
        LoginScreen(launchSso: (context, url, prefix) => ssoPage.future),
        request: serverWith(),
      ),
    );
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Menghubungkan...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final button = tester.widget<ButtonStyleButton>(
      find.byType(ElevatedButton),
    );
    expect(button.onPressed, isNull);

    ssoPage.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan SSO UI'), findsOneWidget);
  });

  testWidgets('shows a friendly message when the server is unreachable', (
    tester,
  ) async {
    final request = FakeCookieRequest(
      responders: {
        'GET /akun/api/sso/start/': (_) =>
            throw const SocketException('offline'),
      },
    );

    await pumpSettled(
      tester,
      wrapWithApp(
        LoginScreen(launchSso: (context, url, prefix) async => 'ST-1'),
        request: request,
      ),
    );
    await tester.tap(find.text('Masuk dengan SSO UI'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Tidak bisa terhubung ke server'),
      findsOneWidget,
    );
    expect(find.text('Masuk dengan SSO UI'), findsOneWidget);
  });
}
