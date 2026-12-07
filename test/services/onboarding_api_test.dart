import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';
import 'package:pinjemin_mobile/services/onboarding_api.dart';

import '../helpers/fakes.dart';

const pngHeader = [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10];
const jpegHeader = [0xff, 0xd8, 0xff, 0xe0];

http.Response answer(int status, Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.StreamedResponse streamed(int status, Object body) => http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

PickedPhoto photo(String name, List<int> bytes) =>
    PickedPhoto(name: name, bytes: Uint8List.fromList(bytes));

void main() {
  setUp(mockStoredSession);

  Future<Profile> send(http.Client client, {PickedPhoto? photo}) {
    return OnboardingApi(FakeCookieRequest(), client: client).submit(
      phone: '08123456789',
      location: 'Stasiun UI',
      bio: 'Halo.',
      mode: 'seller',
      photo: photo,
    );
  }

  group('submit', () {
    test('posts the form as multipart with the session headers', () async {
      late http.MultipartRequest sent;
      final client = MockClient.streaming((outgoing, _) async {
        sent = outgoing as http.MultipartRequest;
        return streamed(200, {
          'status': true,
          'message': 'Profil kamu sudah siap.',
          'profile': profileJson(mode: 'seller'),
        });
      });

      final profile = await send(client);

      expect(sent.method, 'POST');
      expect(sent.url, Uri.parse(api('/akun/api/onboarding/')));
      expect(sent.followRedirects, isFalse);
      expect(sent.fields, {
        'phone': '08123456789',
        'location': 'Stasiun UI',
        'bio': 'Halo.',
        'mode': 'seller',
        'accept_privacy': 'true',
      });
      expect(sent.files, isEmpty);
      expect(sent.headers['Accept'], 'application/json');
      expect(sent.headers['X-CSRFToken'], 'stored-token');
      expect(sent.headers['Origin'], kBaseUrl);
      expect(sent.headers['Cookie'], contains('sessionid=abc'));
      expect(profile.isOnboarded, isTrue);
      expect(profile.mode, 'seller');
    });

    test('sends the photo as an image part', () async {
      final parts = <http.MultipartFile>[];
      final client = MockClient.streaming((outgoing, _) async {
        parts.addAll((outgoing as http.MultipartRequest).files);
        return streamed(200, {'status': true, 'profile': profileJson()});
      });

      await send(client, photo: photo('Foto.PNG', pngHeader));
      await send(client, photo: photo('wisuda.jpeg', jpegHeader));

      expect(parts.map((part) => part.field), ['photo', 'photo']);
      expect(parts.map((part) => part.filename), ['Foto.PNG', 'wisuda.jpeg']);
      expect(
        parts.map((part) => part.contentType.mimeType),
        ['image/png', 'image/jpeg'],
      );
      expect(
        parts.map((part) => part.length),
        [pngHeader.length, jpegHeader.length],
      );
    });

    test('an account finished on the web counts as done', () async {
      final client = MockClient(
        (_) async => answer(409, {
          'status': false,
          'message': 'Profil kamu sudah lengkap.',
          'profile': profileJson(fullName: 'Rois Web'),
        }),
      );

      final profile = await send(client);

      expect(profile.fullName, 'Rois Web');
    });

    test('keeps the first message of each field the server refused', () async {
      const phoneError = 'Nomor WhatsApp tidak valid. Contoh: 08123456789.';
      const consentError =
          'Kamu harus menyetujui Kebijakan Privasi dan Ketentuan Pinjemin.';
      final client = MockClient(
        (_) async => answer(400, {
          'status': false,
          'message': phoneError,
          'errors': {
            'phone': [phoneError, 'Pesan kedua.'],
            'accept_privacy': [consentError],
            'bio': [],
          },
        }),
      );

      await expectLater(
        send(client),
        throwsA(
          isA<OnboardingException>()
              .having((e) => e.message, 'message', phoneError)
              .having((e) => e.fieldErrors, 'fieldErrors', {
            'phone': phoneError,
            'accept_privacy': consentError,
          }),
        ),
      );
    });

    test('falls back to a general message', () async {
      final bodies = [
        {'status': false},
        {'status': false, 'message': 42, 'errors': 'bukan map'},
        {'status': true},
      ];
      for (final body in bodies) {
        await expectLater(
          send(MockClient((_) async => answer(500, body))),
          throwsA(
            isA<OnboardingException>()
                .having(
                  (e) => e.message,
                  'message',
                  'Profil belum bisa disimpan. Coba lagi.',
                )
                .having((e) => e.fieldErrors, 'fieldErrors', isEmpty),
          ),
          reason: '$body',
        );
      }
    });

    test('an expired session asks to sign in again', () async {
      const detail = {'detail': 'Authentication credentials were not provided.'};
      for (final status in [401, 403]) {
        await expectLater(
          send(MockClient((_) async => answer(status, detail))),
          throwsA(isA<SessionExpiredException>()),
          reason: '$status',
        );
      }
    });

    test('an answer that is not the API JSON is a bad response', () async {
      final responses = [
        http.Response('<h1>Server Error</h1>', 500),
        answer(200, [1, 2, 3]),
        answer(200, {
          'status': true,
          'profile': {'id': 'tujuh'},
        }),
      ];
      for (final response in responses) {
        await expectLater(
          send(MockClient((_) async => response)),
          throwsApiException(kBadResponseMessage),
        );
      }
    });

    test('a failed connection gives the network message', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('offline'),
      );

      await expectLater(send(client), throwsApiException(kNetworkErrorMessage));
    });

    testWidgets('a request still running after a minute gives up', (
      tester,
    ) async {
      final client = MockClient.streaming(
        (_, _) => Completer<http.StreamedResponse>().future,
      );
      Object? error;
      unawaited(send(client).then((_) {}, onError: (Object e) => error = e));

      await tester.pump(const Duration(seconds: 59));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));

      expect(
        error,
        isA<ApiException>()
            .having((e) => e.message, 'message', kNetworkErrorMessage),
      );
    });
  });

  group('validateProfilePhoto', () {
    const formatError = 'Format foto harus JPG, JPEG, atau PNG.';

    test('accepts JPG, JPEG and PNG files', () {
      expect(validateProfilePhoto(photo('a.jpg', jpegHeader)), isNull);
      expect(validateProfilePhoto(photo('b.JPEG', jpegHeader)), isNull);
      expect(validateProfilePhoto(photo('c.png', pngHeader)), isNull);
    });

    test('refuses an empty file', () {
      expect(
        validateProfilePhoto(photo('kosong.jpg', [])),
        'Foto tidak dapat dibaca. Pilih foto lain.',
      );
    });

    test('allows up to 10 MB', () {
      final limit = Uint8List(kMaxProfilePhotoBytes)..setAll(0, jpegHeader);
      final over = Uint8List(kMaxProfilePhotoBytes + 1)..setAll(0, jpegHeader);

      expect(
        validateProfilePhoto(PickedPhoto(name: 'pas.jpg', bytes: limit)),
        isNull,
      );
      expect(
        validateProfilePhoto(PickedPhoto(name: 'besar.jpg', bytes: over)),
        'Ukuran foto maksimal 10 MB.',
      );
    });

    test('refuses other formats and renamed files', () {
      expect(validateProfilePhoto(photo('a.gif', [0x47, 0x49, 0x46])), formatError);
      expect(validateProfilePhoto(photo('a.png', jpegHeader)), formatError);
      expect(validateProfilePhoto(photo('a.jpg', pngHeader)), formatError);
      expect(validateProfilePhoto(photo('tanpa-titik', jpegHeader)), formatError);
      expect(validateProfilePhoto(photo('pendek.jpg', [0xff, 0xd8])), formatError);
    });

    test('reads the extension after the last dot', () {
      expect(photo('Foto.Profil.PNG', jpegHeader).extension, 'png');
      expect(photo('tanpa-titik', jpegHeader).extension, '');
    });
  });
}
