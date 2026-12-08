import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pinjemin_mobile/services/help_center_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  HelpCenterApi answering(FakeResponder responder) => HelpCenterApi(
        FakeCookieRequest(responders: {'GET /bantuan/api/kontak/': responder}),
      );

  test('returns the wa.me link set in Django admin', () async {
    final request = FakeCookieRequest(
      responders: {
        'GET /bantuan/api/kontak/': (_) => {
              'status': true,
              'whatsapp_url': 'https://wa.me/6281234567890?text=Halo',
            },
      },
    );

    final link = await HelpCenterApi(request).fetchWhatsAppUrl();

    expect(link, Uri.parse('https://wa.me/6281234567890?text=Halo'));
    expect(request.calls.single.url, api('/bantuan/api/kontak/'));
  });

  test('returns null when no number is set or the button is off', () async {
    final link = await answering(
      (_) => {'status': true, 'whatsapp_url': null},
    ).fetchWhatsAppUrl();

    expect(link, isNull);
  });

  test('ignores links that do not open a WhatsApp chat', () async {
    const links = [
      'https://example.com/chat',
      'http://wa.me/6281234567890',
      'javascript:alert(1)',
      '',
    ];
    for (final url in links) {
      final link = await answering(
        (_) => {'status': true, 'whatsapp_url': url},
      ).fetchWhatsAppUrl();
      expect(link, isNull, reason: url);
    }
  });

  test('returns null for an answer it does not recognise', () async {
    final answers = <dynamic>[
      {'status': false, 'message': 'Gagal.'},
      {'status': true, 'whatsapp_url': 42},
      [1, 2, 3],
      'teks biasa',
    ];
    for (final answer in answers) {
      final link = await answering((_) => answer).fetchWhatsAppUrl();
      expect(link, isNull, reason: '$answer');
    }
  });

  test('returns null when the server cannot be reached', () async {
    final link = await answering(
      (_) => throw http.ClientException('offline'),
    ).fetchWhatsAppUrl();

    expect(link, isNull);
  });

  test('returns null when the server answers with an HTML page', () async {
    final link = await answering(
      (_) => throw const FormatException('<!DOCTYPE html>'),
    ).fetchWhatsAppUrl();

    expect(link, isNull);
  });
}
