import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';

import '../helpers/fakes.dart';

void main() {
  test('logout posts the session and clears stored credentials', () async {
    mockStoredSession();
    final request = FakeCookieRequest();
    await request.init();
    final client = MockClient((outgoing) async {
      expect(outgoing.method, 'POST');
      expect(outgoing.url.path, '/akun/logout/');
      expect(outgoing.headers['X-CSRFToken'], 'stored-token');
      expect(outgoing.headers['Cookie'], contains('sessionid=abc'));
      return http.Response('', 302);
    });

    await AuthService(request).logout(client: client);

    expect(request.cookies, isEmpty);
    expect(request.loggedIn, isFalse);
    expect(request.headers.containsKey('cookie'), isFalse);
  });

  test('failed logout keeps local credentials for retry', () async {
    mockStoredSession();
    final request = FakeCookieRequest();
    final client = MockClient((_) async => http.Response('Forbidden', 403));

    await expectLater(AuthService(request).logout(client: client), throwsA(isA<ApiException>()));
    expect(request.cookies['sessionid']?.value, 'abc');
  });
}
