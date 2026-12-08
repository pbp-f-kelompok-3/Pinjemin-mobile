import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:provider/provider.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/main.dart';
import 'package:pinjemin_mobile/screens/home_screen.dart';
import 'package:pinjemin_mobile/screens/login_screen.dart';
import 'package:pinjemin_mobile/screens/onboarding_screen.dart';

import '../catalog/fixtures.dart';
import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);

  SessionProvider session(WidgetTester tester) =>
      tester.element(find.byType(HomeScreen)).read<SessionProvider>();

  Future<void> pumpApp(WidgetTester tester, FakeCookieRequest request) {
    return http.runWithClient(
      () async {
        await tester.pumpWidget(PinjeminApp(request: request));
        expect(find.byType(HomeScreen), findsOneWidget);
        final scroll = find
            .descendant(
              of: find.byType(RefreshIndicator),
              matching: find.byType(Scrollable),
            )
            .first;
        expect(find.text('Barang di dekatmu'), findsOneWidget);
        expect(find.text('Barang 7').hitTestable(), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Barang 7'),
          180,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
      },
      () => MockClient((request) async {
        expect(request.url.path, catalogPath);
        expect(request.headers.containsKey('cookie'), isFalse);
        return page([7]);
      }),
    );
  }

  testWidgets('Home is public without a stored session', (tester) async {
    mockStoredSession(loggedIn: false);
    final request = FakeCookieRequest();
    await pumpApp(tester, request);
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pumpAndSettle();
    expect(session(tester).isLoggedIn, isFalse);
    expect(request.calls, isEmpty);
    expect(find.text('Barang 7'), findsOneWidget);
  });

  testWidgets('pending restore shows guest Home until a profile is verified', (
    tester,
  ) async {
    mockStoredSession();
    final pending = Completer<Map<String, dynamic>>();
    final request = FakeCookieRequest(
      responders: {'GET /akun/api/me/': (_) => pending.future},
    );
    await pumpApp(tester, request);
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pump();
    expect(session(tester).isLoggedIn, isFalse);
    expect(find.text('Barang 7'), findsOneWidget);
    expect(find.widgetWithText(PinjeminAppBar, 'Masuk'), findsOneWidget);
    pending.complete({'status': true, 'profile': profileJson(mode: 'seller')});
    await tester.pumpAndSettle();
    expect(session(tester).isSeller, isTrue);
    expect(find.widgetWithText(PinjeminAppBar, 'Sewakan'), findsOneWidget);
  });

  testWidgets(
    'late restore cannot unlock actions after explicit login begins',
    (tester) async {
      mockStoredSession();
      final pending = Completer<Map<String, dynamic>>();
      final request = FakeCookieRequest(
        responders: {'GET /akun/api/me/': (_) => pending.future},
      );
      await pumpApp(tester, request);
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(PinjeminAppBar),
          matching: find.text('Masuk'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      pending.complete({'status': true, 'profile': profileJson()});
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(session(tester).isLoggedIn, isFalse);
    },
  );

  testWidgets('a new account fills in its profile before Home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    mockStoredSession();
    final request = FakeCookieRequest(
      responders: {
        'GET /akun/api/me/': (_) => {
          'status': true,
          'profile': profileJson(isOnboarded: false),
        },
      },
    );
    final saved = <String>[];

    await http.runWithClient(
      () async {
        await tester.pumpWidget(PinjeminApp(request: request));
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);

        await tester.tap(find.text('Lanjut'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.text('Mulai pakai Pinjemin'));
        await tester.pumpAndSettle();
      },
      () => MockClient((outgoing) async {
        if (outgoing.url.path == catalogPath) return page([7]);
        saved.add(outgoing.url.path);
        return http.Response(
          jsonEncode({'status': true, 'profile': profileJson()}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    expect(saved, ['/akun/api/onboarding/']);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(session(tester).profile!.isOnboarded, isTrue);
  });

  testWidgets('failed restore keeps guest Home usable', (tester) async {
    mockStoredSession();
    final request = FakeCookieRequest(
      responders: {
        'GET /akun/api/me/': (_) => throw const SocketException('offline'),
      },
    );
    await pumpApp(tester, request);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(session(tester).isLoggedIn, isFalse);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Barang 7'), findsOneWidget);
    expect(find.widgetWithText(PinjeminAppBar, 'Masuk'), findsOneWidget);
  });

  testWidgets('theme follows the Pinjemin palette', (tester) async {
    final theme = PinjeminTheme.build();
    final colors = theme.extension<PinjeminColors>()!;

    expect(theme.colorScheme.primary, const Color(0xFFFFE100));
    expect(theme.colorScheme.onPrimary, const Color(0xFF1C1C1C));
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF8F6F7));
    expect(theme.colorScheme.error, const Color(0xFFC4161C));
    expect(theme.appBarTheme.scrolledUnderElevation, 0);
    expect(theme.appBarTheme.surfaceTintColor, Colors.transparent);
    expect(theme.textTheme.headlineMedium!.fontWeight, FontWeight.w800);
    expect(theme.textTheme.bodyLarge!.height, 1.5);
    expect(theme.textTheme.bodyLarge!.fontFamily, contains('PlusJakartaSans'));
    expect(colors.copyWith(), same(colors));
    expect(colors.lerp(null, 0.5), same(colors));

    final fill = theme.inputDecorationTheme.fillColor as WidgetStateColor;
    expect(fill.resolve({WidgetState.focused}), Colors.white);
    expect(fill.resolve({}), colors.fieldFill);
  });
}
