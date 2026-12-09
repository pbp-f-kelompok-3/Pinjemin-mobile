import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/screens/edit_profile_page.dart';
import 'package:pinjemin_mobile/services/onboarding_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

/// A real 1x1 PNG, so the chosen photo can be drawn.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const formError =
    'Periksa kembali format nomor WhatsApp, foto, atau bio yang diisi.';

http.StreamedResponse redirectTo(String location) => http.StreamedResponse(
  const Stream.empty(),
  302,
  headers: {'location': location},
);

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(mockStoredSession);

  late SessionProvider session;
  late FakeCookieRequest request;
  late List<Object?> popped;

  /// Opens the page on top of a home route, so saving can pop back.
  Future<void> openPage(
    WidgetTester tester, {
    Map<String, dynamic>? profile,
    PhotoPicker? pickPhoto,
    Map<String, dynamic>? refreshedProfile,
  }) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final json = profile ?? profileJson();
    session = SessionProvider()..setProfile(Profile.fromJson(json));
    request = FakeCookieRequest(
      responders: {
        'GET /akun/api/me/': (_) => {
          'status': true,
          'profile':
              refreshedProfile ?? (profileJson()..['phone'] = '081299998888'),
        },
      },
    );
    popped = [];
    await pumpSettled(
      tester,
      wrapWithApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => EditProfilePage(
                      profile: Profile.fromJson(json),
                      pickPhoto: pickPhoto ?? () async => null,
                    ),
                  ),
                );
                popped.add(result);
              },
              child: const Text('Buka'),
            ),
          ),
        ),
        request: request,
        session: session,
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  String textOf(WidgetTester tester, String label) =>
      tester.widget<TextFormField>(field(label)).controller!.text;

  Future<void> save(
    WidgetTester tester,
    Future<http.StreamedResponse> Function(http.MultipartRequest) server,
  ) {
    return http.runWithClient(
      () async {
        await tester.tap(find.text('Simpan perubahan'));
        await tester.pumpAndSettle();
      },
      () => MockClient.streaming(
        (outgoing, _) => server(outgoing as http.MultipartRequest),
      ),
    );
  }

  testWidgets('fills the form from the profile', (tester) async {
    await openPage(tester);

    expect(find.text('Edit profil'), findsOneWidget);
    expect(textOf(tester, 'Nomor WhatsApp'), '08123456789');
    expect(textOf(tester, 'Titik temu favorit'), 'Kantin Fasilkom');
    expect(textOf(tester, 'Bio singkat'), 'Suka kucing.');
    expect(find.text('Pilih foto'), findsOneWidget);
    expect(find.text('Hapus foto'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  for (final enabled in [true, false]) {
    testWidgets('saves explicit catalog photo setting $enabled', (
      tester,
    ) async {
      const key = 'show_photo_in_public_catalog';
      await openPage(
        tester,
        profile: profileJson()..[key] = !enabled,
        refreshedProfile: profileJson()..[key] = enabled,
      );
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Tampilkan foto profil di katalog publik',
      );
      expect(tester.widget<SwitchListTile>(toggle).value, !enabled);
      expect(find.textContaining('Nama SSO'), findsOneWidget);
      expect(find.textContaining('tanpa login'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, enabled);
      await save(tester, (outgoing) async {
        expect(outgoing.fields[key], enabled.toString());
        return redirectTo('/akun/profil/');
      });
      expect(popped, [true]);
      expect(session.profile!.showPhotoInPublicCatalog, enabled);
    });
  }

  testWidgets('a meeting point chip fills the location', (tester) async {
    await openPage(tester);

    await tester.tap(find.text('Stasiun UI'));
    await tester.pump();

    expect(textOf(tester, 'Titik temu favorit'), 'Stasiun UI');
  });

  group('phone number', () {
    testWidgets('is required', (tester) async {
      await openPage(tester);

      await tester.enterText(field('Nomor WhatsApp'), ' ');
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pump();

      expect(find.text('Nomor WhatsApp wajib diisi.'), findsOneWidget);
      expect(find.byType(EditProfilePage), findsOneWidget);
    });

    testWidgets('must look like a phone number', (tester) async {
      await openPage(tester);

      await tester.enterText(field('Nomor WhatsApp'), '0812abc');
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pump();

      expect(
        find.text('Nomor WhatsApp tidak valid. Contoh: 08123456789.'),
        findsOneWidget,
      );
    });

    testWidgets('accepts spaces, dashes and a country code', (tester) async {
      await openPage(tester);
      final sent = <http.MultipartRequest>[];

      await tester.enterText(field('Nomor WhatsApp'), '+62 812-3456-789');
      await save(tester, (outgoing) async {
        sent.add(outgoing);
        return redirectTo('/akun/profil/');
      });

      expect(sent.single.fields['phone'], '+62 812-3456-789');
    });
  });

  group('saving', () {
    testWidgets('sends the trimmed form and goes back with the new profile', (
      tester,
    ) async {
      await openPage(tester);
      late http.MultipartRequest sent;

      await tester.enterText(field('Bio singkat'), '  Suka kopi.  ');
      await save(tester, (outgoing) async {
        sent = outgoing;
        return redirectTo('/akun/profil/');
      });

      expect(sent.url.path, '/akun/profil/edit/');
      expect(sent.fields, {
        'phone': '08123456789',
        'location': 'Kantin Fasilkom',
        'bio': 'Suka kopi.',
      });
      expect(sent.files, isEmpty);
      expect(popped, [true]);
      expect(session.profile!.phone, '081299998888');
    });

    testWidgets('locks the form while the server answers', (tester) async {
      await openPage(tester);
      final answer = Completer<http.StreamedResponse>();

      await http.runWithClient(() async {
        await tester.tap(find.text('Simpan perubahan'));
        await tester.pump();

        expect(find.text('Simpan perubahan'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final phone = tester.widget<TextFormField>(field('Nomor WhatsApp'));
        expect(phone.enabled, isFalse);
        final pick = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Pilih foto'),
        );
        expect(pick.onPressed, isNull);

        answer.complete(redirectTo('/akun/profil/'));
        await tester.pumpAndSettle();
      }, () => MockClient.streaming((_, _) => answer.future));

      expect(popped, [true]);
    });

    testWidgets('a rejected field keeps the page open with a message', (
      tester,
    ) async {
      await openPage(tester);

      await save(
        tester,
        (_) async => http.StreamedResponse(const Stream.empty(), 200),
      );

      expect(find.text(formError), findsOneWidget);
      expect(find.byType(EditProfilePage), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
      expect(popped, isEmpty);
    });

    testWidgets('an expired session signs out', (tester) async {
      await openPage(tester);

      await save(tester, (_) async => redirectTo('/akun/login/'));

      expect(session.isLoggedIn, isFalse);
      expect(find.byType(EditProfilePage), findsNothing);
      expect(
        find.text('Sesi kamu berakhir. Silakan masuk kembali.'),
        findsOneWidget,
      );
    });
  });

  group('photo', () {
    testWidgets('a picked photo is shown and uploaded', (tester) async {
      await openPage(
        tester,
        pickPhoto: () async => PickedPhoto(name: 'foto.png', bytes: tinyPng),
      );

      await tester.tap(find.text('Pilih foto'));
      await tester.pumpAndSettle();

      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.foregroundImage, isA<MemoryImage>());
      expect(find.text('Ganti foto'), findsOneWidget);
      expect(find.text('Hapus foto'), findsOneWidget);

      late http.MultipartRequest sent;
      await save(tester, (outgoing) async {
        sent = outgoing;
        return redirectTo('/akun/profil/');
      });

      expect(sent.files.single.filename, 'foto.png');
      expect(sent.fields.containsKey('remove_photo'), isFalse);
    });

    testWidgets('a file that is not a photo is refused', (tester) async {
      await openPage(
        tester,
        pickPhoto: () async =>
            PickedPhoto(name: 'foto.png', bytes: utf8.encode('bukan foto')),
      );

      await tester.tap(find.text('Pilih foto'));
      await tester.pumpAndSettle();

      expect(
        find.text('Format foto harus JPG, JPEG, atau PNG.'),
        findsOneWidget,
      );
      expect(find.text('Pilih foto'), findsOneWidget);
    });

    testWidgets('a picker that fails shows a message', (tester) async {
      await openPage(tester, pickPhoto: () async => throw Exception('denied'));

      await tester.tap(find.text('Pilih foto'));
      await tester.pumpAndSettle();

      expect(find.text('Foto belum dapat dipilih. Coba lagi.'), findsOneWidget);
    });

    testWidgets('waits for the picker and ignores a second tap', (
      tester,
    ) async {
      final picker = Completer<PickedPhoto?>();
      var opened = 0;
      await openPage(
        tester,
        pickPhoto: () {
          opened++;
          return picker.future;
        },
      );

      await tester.tap(find.text('Pilih foto'));
      await tester.pump();
      expect(find.text('Memilih…'), findsOneWidget);
      await tester.tap(find.text('Memilih…'));
      await tester.pump();

      // Cancelling the picker changes nothing
      picker.complete(null);
      await tester.pumpAndSettle();

      expect(opened, 1);
      expect(find.text('Pilih foto'), findsOneWidget);
    });

    testWidgets('the current photo can be removed', (tester) async {
      await openPage(
        tester,
        profile: profileJson()..['photo_url'] = 'https://example.test/foto.jpg',
      );

      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.foregroundImage, isA<NetworkImage>());
      // A failed download falls back to the initial without crashing
      avatar.onForegroundImageError!(Exception('offline'), null);
      expect(find.text('Ganti foto'), findsOneWidget);

      await tester.tap(find.text('Hapus foto'));
      await tester.pump();

      expect(find.text('Pilih foto'), findsOneWidget);
      expect(find.text('Hapus foto'), findsNothing);

      late http.MultipartRequest sent;
      await save(tester, (outgoing) async {
        sent = outgoing;
        return redirectTo('/akun/profil/');
      });

      expect(sent.fields['remove_photo'], 'on');
    });
  });
}
