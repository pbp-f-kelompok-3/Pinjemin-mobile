import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/screens/profile_screen.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession());

  /// Shows [json] as the cached profile. Opening the screen asks the server
  /// again; by default the server answers with the same profile.
  Future<({SessionProvider session, FakeCookieRequest request})> pumpProfile(
    WidgetTester tester,
    Map<String, dynamic>? json, {
    FakeResponder? me,
  }) async {
    final session = SessionProvider();
    if (json != null) session.setProfile(Profile.fromJson(json));
    final request = FakeCookieRequest(
      responders: {
        'GET /akun/api/me/': me ?? (_) => {'status': true, 'profile': json},
      },
    );
    await pumpSettled(
      tester,
      wrapWithApp(const ProfileScreen(), request: request, session: session),
    );
    return (session: session, request: request);
  }

  testWidgets('shows name, NPM, batch and the initial avatar', (tester) async {
    await pumpProfile(tester, profileJson());

    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Roisul Umam'), findsOneWidget);
    expect(find.text('2506620210 · Angkatan 2025'), findsOneWidget);
    expect(find.text('R'), findsOneWidget);
  });

  testWidgets('shows completeness with each check', (tester) async {
    await pumpProfile(tester, profileJson());

    expect(find.text('Kelengkapan profil'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.75);
    expect(find.text('Foto profil'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNWidgets(3));
  });

  testWidgets('shows contact info and marks empty fields', (tester) async {
    final json = profileJson()
      ..['phone'] = ''
      ..['bio'] = ' ';
    await pumpProfile(tester, json);

    expect(find.text('Kantin Fasilkom'), findsOneWidget);
    expect(find.text('Belum diisi'), findsNWidgets(2));
  });

  testWidgets('leaves out missing NPM and batch', (tester) async {
    final json = profileJson()
      ..['npm'] = ''
      ..['angkatan'] = null;
    await pumpProfile(tester, json);

    expect(find.textContaining('Angkatan'), findsNothing);
  });

  testWidgets('loads the photo when the profile has one', (tester) async {
    final json = profileJson()..['photo_url'] = 'https://example.test/foto.jpg';
    await pumpProfile(tester, json);

    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect((avatar.foregroundImage! as NetworkImage).url, 'https://example.test/foto.jpg');
    // A failed download falls back to the initial without crashing
    avatar.onForegroundImageError!(Exception('offline'), null);
    expect(find.text('R'), findsOneWidget);
  });

  testWidgets('handles a missing profile without asking the server', (tester) async {
    final pumped = await pumpProfile(tester, null);

    expect(find.textContaining('Profil belum dimuat'), findsOneWidget);
    expect(pumped.request.calls, isEmpty);
  });

  group('Reputasi', () {
    const emptyState = 'Belum ada ulasan. Reputasi muncul setelah transaksi pertama.';

    testWidgets('shows rating, reviews and finished rentals', (tester) async {
      await pumpProfile(
        tester,
        profileJson(reputation: {'rating': 4.3, 'review_count': 12, 'done_count': 8}),
      );

      expect(find.text('Reputasi'), findsOneWidget);
      expect(find.text('4.3'), findsOneWidget);
      expect(find.text('Rating'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Ulasan'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Transaksi selesai'), findsOneWidget);
      expect(find.text(emptyState), findsNothing);
    });

    testWidgets('reads each stat as one phrase', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpProfile(
        tester,
        profileJson(reputation: {'rating': 4.3, 'review_count': 12, 'done_count': 8}),
      );

      expect(find.bySemanticsLabel('4.3\nRating'), findsOneWidget);
      expect(find.bySemanticsLabel('8\nTransaksi selesai'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a new account sees an empty state, not zeros', (tester) async {
      await pumpProfile(tester, profileJson());

      expect(find.text(emptyState), findsOneWidget);
      expect(find.text('Rating'), findsNothing);
    });

    testWidgets('shows a dash before the first review', (tester) async {
      await pumpProfile(
        tester,
        profileJson(reputation: {'rating': null, 'review_count': 0, 'done_count': 1}),
      );

      expect(find.text('-'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('refresh on open', () {
    testWidgets('picks up a review that arrived after login', (tester) async {
      final pumped = await pumpProfile(
        tester,
        profileJson(reputation: {'rating': 4.0, 'review_count': 1, 'done_count': 1}),
        me: (_) => {
          'status': true,
          'profile': profileJson(
            reputation: {'rating': 3.5, 'review_count': 2, 'done_count': 2},
          ),
        },
      );

      expect(pumped.request.calls.single.url, api('/akun/api/me/'));
      expect(find.text('3.5'), findsOneWidget);
      expect(find.text('4.0'), findsNothing);
      expect(pumped.session.profile!.reputation.reviewCount, 2);
    });

    testWidgets('keeps the cached profile when the server cannot be reached', (tester) async {
      final pumped = await pumpProfile(
        tester,
        profileJson(reputation: {'rating': 4.0, 'review_count': 1, 'done_count': 1}),
        me: (_) => throw http.ClientException('offline'),
      );

      expect(find.text('4.0'), findsOneWidget);
      expect(pumped.session.isLoggedIn, isTrue);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('signs out when the session has expired', (tester) async {
      final pumped = await pumpProfile(
        tester,
        profileJson(),
        me: (_) => {'status': false, 'message': 'Sesi kamu berakhir. Silakan masuk kembali.'},
      );
      await flush(tester);

      expect(pumped.session.isLoggedIn, isFalse);
      expect(find.text('Sesi kamu berakhir. Silakan masuk kembali.'), findsOneWidget);
      expect(pumped.request.loggedIn, isFalse);
    });
  });
}
