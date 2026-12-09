import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../services/auth_service.dart';

class CatalogActions {
  const CatalogActions({
    required this.isOwner,
    required this.canOpenSchedulePreview,
  });

  final bool isOwner;
  final bool canOpenSchedulePreview;

  static Future<CatalogActions> load(
    http.Client client,
    CookieRequest session,
    int id,
  ) async {
    final uri = Uri.parse(kBaseUrl).resolve('/barang/api/katalog/$id/aksi/');
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    await session.init();
    final cookie = session.headers['cookie'];
    if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;

    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      if (SessionExpiredException.matches(response)) {
        throw const SessionExpiredException();
      }
      if (response.statusCode == 404) {
        throw const ApiException(
          'Aksi barang belum tersedia. Muat ulang detail.',
        );
      }
      if (response.statusCode != 200) {
        throw const ApiException('Aksi barang gagal dimuat. Coba lagi.');
      }
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final owner = data['is_owner'] as bool;
      return CatalogActions(
        isOwner: owner,
        canOpenSchedulePreview:
            (data['can_open_schedule_preview'] as bool) && !owner,
      );
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } on FormatException {
      throw const ApiException(kBadResponseMessage);
    } on TypeError {
      throw const ApiException(kBadResponseMessage);
    }
  }
}
