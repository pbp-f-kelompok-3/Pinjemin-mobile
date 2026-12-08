import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';
import 'package:pinjemin_mobile/services/deactivate_api.dart';

import '../helpers/fakes.dart';

const deactivatedMessage =
    'Akunmu sudah dinonaktifkan. Login lagi dengan SSO UI kapan saja untuk '
    'mengaktifkannya kembali.';

http.Response answer(int status, Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Matcher throwsMessage(String message) =>
    throwsA(isA<ApiException>().having((e) => e.message, 'message', message));

void main() {
  setUp(mockStoredSession);

  DeactivateApi apiWith(
    FutureOr<http.Response> Function(http.Request) server, {
    FakeCookieRequest? request,
  }) => DeactivateApi(
    request ?? FakeCookieRequest(),
    client: MockClient((outgoing) async => server(outgoing)),
  );

  group('fetchBlocking', () {
    test('reads the running transactions with the session headers', () async {
      late http.Request sent;
      final api = apiWith((outgoing) {
        sent = outgoing;
        return answer(200, {
          'status': true,
          'blocking': [
            {
              'label': 'Kamu punya pesanan terkonfirmasi: Kamera dari Bagas',
              'status': 'Terkonfirmasi',
            },
          ],
        });
      });

      final blocking = await api.fetchBlocking();

      expect(sent.method, 'GET');
      expect(sent.url, Uri.parse('$kBaseUrl/akun/api/nonaktifkan/'));
      expect(sent.headers['Accept'], 'application/json');
      expect(sent.headers['Cookie'], contains('sessionid=abc'));
      expect(blocking.single.label, contains('Kamera dari Bagas'));
      expect(blocking.single.status, 'Terkonfirmasi');
    });

    test('an empty list means nothing blocks', () async {
      final api = apiWith((_) => answer(200, {'status': true, 'blocking': []}));

      expect(await api.fetchBlocking(), isEmpty);
    });

    test('a 401 means the session has expired', () async {
      final api = apiWith(
        (_) => answer(401, {'status': false, 'message': 'Sesi habis.'}),
      );

      await expectLater(
        api.fetchBlocking(),
        throwsA(isA<SessionExpiredException>()),
      );
    });

    test('an unexpected answer is reported, not crashed on', () async {
      for (final body in [
        http.Response('<html>500</html>', 500),
        answer(200, ['bukan', 'objek']),
        answer(200, {'status': true, 'blocking': 'bukan daftar'}),
        answer(200, {
          'status': true,
          'blocking': [
            {'label': 1},
          ],
        }),
      ]) {
        await expectLater(
          apiWith((_) => body).fetchBlocking(),
          throwsMessage(kBadResponseMessage),
        );
      }
    });

    test('a dropped connection shows the network message', () async {
      final api = apiWith((_) => throw http.ClientException('offline'));

      await expectLater(
        api.fetchBlocking(),
        throwsMessage(kNetworkErrorMessage),
      );
    });

    testWidgets('gives up after 12 seconds', (tester) async {
      final api = apiWith((_) => Completer<http.Response>().future);
      Object? error;
      unawaited(api.fetchBlocking().then((_) {}, onError: (e) => error = e));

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

  group('deactivate', () {
    test('posts the confirmation and forgets the session', () async {
      late http.Request sent;
      final request = FakeCookieRequest();
      await request.init();
      final api = apiWith((outgoing) {
        sent = outgoing;
        return answer(200, {'status': true, 'message': deactivatedMessage});
      }, request: request);

      final message = await api.deactivate();

      expect(sent.method, 'POST');
      expect(sent.bodyFields, {'confirm': 'yes'});
      expect(sent.followRedirects, isFalse);
      expect(sent.headers['X-CSRFToken'], 'stored-token');
      expect(sent.headers['Origin'], kBaseUrl);
      expect(sent.headers['Cookie'], contains('sessionid=abc'));
      expect(message, deactivatedMessage);
      expect(request.cookies, isEmpty);
      expect(request.loggedIn, isFalse);
    });

    test('falls back to a plain message when the server sends none', () async {
      final api = apiWith((_) => answer(200, {'status': true}));

      expect(await api.deactivate(), 'Akunmu sudah dinonaktifkan.');
    });

    test('a new running transaction comes back with the list', () async {
      final request = FakeCookieRequest();
      final api = apiWith(
        (_) => answer(409, {
          'status': false,
          'message': 'Akun belum bisa dinonaktifkan.',
          'blocking': [
            {'label': 'Proyektor milikmu sudah dipesan', 'status': 'x'},
          ],
        }),
        request: request,
      );

      await expectLater(
        api.deactivate(),
        throwsA(
          isA<DeactivationBlockedException>()
              .having(
                (e) => e.message,
                'message',
                'Akun belum bisa dinonaktifkan.',
              )
              .having(
                (e) => e.blocking.single.label,
                'blocking',
                'Proyektor milikmu sudah dipesan',
              ),
        ),
      );
      // The session stays, so the user can finish the transaction
      expect(request.cookies['sessionid']?.value, 'abc');
    });

    test('other refusals show the server message', () async {
      await expectLater(
        apiWith(
          (_) => answer(400, {'status': false, 'message': 'Centang dulu.'}),
        ).deactivate(),
        throwsMessage('Centang dulu.'),
      );
      await expectLater(
        apiWith((_) => answer(403, {'status': false})).deactivate(),
        throwsMessage('Akun belum bisa dinonaktifkan. Coba lagi.'),
      );
    });
  });
}
