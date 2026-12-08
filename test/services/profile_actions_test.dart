import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';

import '../helpers/fakes.dart';

const modeError = 'Mode akun belum dapat diubah. Coba lagi.';
const formError =
    'Periksa kembali format nomor WhatsApp, foto, atau bio yang diisi.';
const saveError = 'Profil belum dapat diperbarui. Coba lagi.';

http.StreamedResponse reply(int status, {String? location}) =>
    http.StreamedResponse(
      const Stream.empty(),
      status,
      headers: {'location': ?location},
    );

Matcher throwsMessage(String message) =>
    throwsA(isA<ApiException>().having((e) => e.message, 'message', message));

final throwsSessionExpired = throwsA(isA<SessionExpiredException>());

void main() {
  setUp(mockStoredSession);

  /// The server's answer to the profile refresh after a change.
  FakeCookieRequest serverWith(Map<String, dynamic> profile) =>
      FakeCookieRequest(
        responders: {
          'GET /akun/api/me/': (_) => {'status': true, 'profile': profile},
        },
      );

  group('toggleMode', () {
    test('posts the chosen mode and returns the refreshed profile', () async {
      late http.Request sent;
      final request = serverWith(profileJson(mode: 'seller'));
      final client = MockClient((outgoing) async {
        sent = outgoing;
        return http.Response('{"mode": "seller"}', 200);
      });

      final profile = await AuthService(request)
          .toggleMode(mode: 'seller', client: client);

      expect(sent.method, 'POST');
      expect(sent.url, Uri.parse(api('/akun/mode/toggle/')));
      expect(sent.followRedirects, isFalse);
      expect(sent.bodyFields, {'mode': 'seller'});
      expect(sent.headers['X-Requested-With'], 'XMLHttpRequest');
      expect(sent.headers['Accept'], 'application/json');
      expect(sent.headers['X-CSRFToken'], 'stored-token');
      expect(sent.headers['Origin'], kBaseUrl);
      expect(sent.headers['Cookie'], contains('sessionid=abc'));
      expect(profile.isSeller, isTrue);
      expect(request.calls.single.url, api('/akun/api/me/'));
    });

    test('without a mode the server flips the current one', () async {
      late http.Request sent;
      final client = MockClient((outgoing) async {
        sent = outgoing;
        return http.Response('{}', 200);
      });

      await AuthService(serverWith(profileJson())).toggleMode(client: client);

      expect(sent.body, isEmpty);
    });

    test('a redirect or 401 means the session has expired', () async {
      for (final status in [302, 401]) {
        final client = MockClient((_) async => http.Response('', status));
        await expectLater(
          AuthService(FakeCookieRequest()).toggleMode(client: client),
          throwsSessionExpired,
        );
      }
    });

    test('a server error asks to try again', () async {
      final client = MockClient((_) async => http.Response('Error', 500));

      await expectLater(
        AuthService(FakeCookieRequest()).toggleMode(client: client),
        throwsMessage(modeError),
      );
    });

    test('a dropped connection shows the network message', () async {
      final client = MockClient((_) => throw http.ClientException('offline'));

      await expectLater(
        AuthService(FakeCookieRequest()).toggleMode(client: client),
        throwsMessage(kNetworkErrorMessage),
      );
    });

    testWidgets('gives up after 12 seconds', (tester) async {
      final client = MockClient((_) => Completer<http.Response>().future);
      Object? error;
      unawaited(
        AuthService(FakeCookieRequest())
            .toggleMode(client: client)
            .then((_) {}, onError: (Object e) => error = e),
      );

      await tester.pump(const Duration(seconds: 11));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));

      expect(
        error,
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          kNetworkErrorMessage,
        ),
      );
    });
  });

  group('updateProfile', () {
    Future<void> update(
      http.Client client, {
      FakeCookieRequest? request,
      String? photoName,
      List<int>? photoBytes,
      bool removePhoto = false,
    }) {
      return AuthService(request ?? FakeCookieRequest()).updateProfile(
        phone: '08123456789',
        location: 'Stasiun UI',
        bio: 'Halo.',
        photoName: photoName,
        photoBytes: photoBytes == null ? null : Uint8List.fromList(photoBytes),
        removePhoto: removePhoto,
        client: client,
      );
    }

    test('posts the form and returns the refreshed profile', () async {
      late http.MultipartRequest sent;
      final request = serverWith(profileJson(fullName: 'Rois Baru'));
      final client = MockClient.streaming((outgoing, _) async {
        sent = outgoing as http.MultipartRequest;
        return reply(302, location: '/akun/profil/');
      });

      final profile = await AuthService(request).updateProfile(
        phone: '08123456789',
        location: 'Stasiun UI',
        bio: 'Halo.',
        client: client,
      );

      expect(sent.method, 'POST');
      expect(sent.url, Uri.parse(api('/akun/profil/edit/')));
      expect(sent.followRedirects, isFalse);
      expect(sent.fields, {
        'phone': '08123456789',
        'location': 'Stasiun UI',
        'bio': 'Halo.',
      });
      expect(sent.files, isEmpty);
      expect(sent.headers['X-CSRFToken'], 'stored-token');
      expect(sent.headers['Origin'], kBaseUrl);
      expect(sent.headers['Cookie'], contains('sessionid=abc'));
      expect(profile.fullName, 'Rois Baru');
    });

    test('sends a new photo with its image type', () async {
      final sent = <http.MultipartRequest>[];
      final client = MockClient.streaming((outgoing, _) async {
        sent.add(outgoing as http.MultipartRequest);
        return reply(303, location: '/akun/profil/');
      });
      final request = serverWith(profileJson());

      await update(
        client,
        request: request,
        photoName: 'Foto.PNG',
        photoBytes: [1, 2, 3],
      );
      await update(
        client,
        request: request,
        photoName: 'foto.jpg',
        photoBytes: [4, 5],
        removePhoto: true,
      );

      final png = sent[0].files.single;
      expect(png.field, 'photo');
      expect(png.filename, 'Foto.PNG');
      expect(png.contentType.mimeType, 'image/png');
      expect(sent[1].files.single.contentType.mimeType, 'image/jpeg');
      // A new photo wins over removing the old one
      expect(sent[1].fields.containsKey('remove_photo'), isFalse);
    });

    test('asks the server to remove the photo', () async {
      late http.MultipartRequest sent;
      final client = MockClient.streaming((outgoing, _) async {
        sent = outgoing as http.MultipartRequest;
        return reply(302, location: '/akun/profil/');
      });

      await update(
        client,
        request: serverWith(profileJson()),
        removePhoto: true,
      );

      expect(sent.fields['remove_photo'], 'on');
    });

    test(
      'a redirect to login or a 401 means the session has expired',
      () async {
        await expectLater(
          update(
            MockClient.streaming(
              (_, _) async =>
                  reply(302, location: '/akun/login/?next=/akun/profil/edit/'),
            ),
          ),
          throwsSessionExpired,
        );
        await expectLater(
          update(MockClient.streaming((_, _) async => reply(401))),
          throwsSessionExpired,
        );
      },
    );

    test('the form page coming back means a field was rejected', () async {
      final client = MockClient.streaming((_, _) async => reply(200));

      await expectLater(update(client), throwsMessage(formError));
    });

    test('a server error asks to try again', () async {
      final client = MockClient.streaming((_, _) async => reply(500));

      await expectLater(update(client), throwsMessage(saveError));
    });

    test('a dropped connection shows the network message', () async {
      final client = MockClient.streaming(
        (_, _) => throw http.ClientException('offline'),
      );

      await expectLater(update(client), throwsMessage(kNetworkErrorMessage));
    });

    testWidgets('gives up after 60 seconds', (tester) async {
      final client = MockClient.streaming(
        (_, _) => Completer<http.StreamedResponse>().future,
      );
      Object? error;
      unawaited(update(client).then((_) {}, onError: (Object e) => error = e));

      await tester.pump(const Duration(seconds: 59));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));

      expect(
        error,
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          kNetworkErrorMessage,
        ),
      );
    });
  });
}
