import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import 'auth_service.dart';

/// A running transaction that keeps the account from being deactivated.
class BlockingTransaction {
  const BlockingTransaction({required this.label, required this.status});

  factory BlockingTransaction.fromJson(Map<String, dynamic> json) =>
      BlockingTransaction(
        label: json['label'] as String,
        status: json['status'] as String,
      );

  final String label;
  final String status;
}

/// The server refused because of [blocking], which may have changed since
/// the screen loaded.
class DeactivationBlockedException extends ApiException {
  const DeactivationBlockedException(super.message, this.blocking);

  final List<BlockingTransaction> blocking;
}

/// GET and POST /akun/api/nonaktifkan/.
class DeactivateApi {
  DeactivateApi(this.request, {this.baseUrl = kBaseUrl, this.client});

  final CookieRequest request;
  final String baseUrl;

  /// Injected in tests; by default each call opens and closes its own.
  final http.Client? client;

  Uri get _url => Uri.parse('$baseUrl/akun/api/nonaktifkan/');

  /// Running transactions that must finish first. Empty means the account
  /// can be deactivated now.
  Future<List<BlockingTransaction>> fetchBlocking() async {
    final data = await _send(http.Request('GET', _url));
    if (data['status'] != true) throw _refusal(data);
    return _blockingFrom(data['blocking']);
  }

  /// Deactivates the account, forgets the session on this device and
  /// returns the server's goodbye message.
  Future<String> deactivate() async {
    final outgoing = http.Request('POST', _url)
      ..bodyFields = {'confirm': 'yes'};
    final data = await _send(outgoing);
    if (data['status'] != true) throw _refusal(data);
    await AuthService(request, baseUrl: baseUrl).clearLocalSession();
    final message = data['message'];
    return message is String ? message : 'Akunmu sudah dinonaktifkan.';
  }

  Future<Map<String, dynamic>> _send(http.Request outgoing) async {
    await request.init();
    outgoing
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    final csrf = request.cookies['csrftoken']?.value;
    if (csrf != null) outgoing.headers['X-CSRFToken'] = csrf;
    if (!kIsWeb) {
      // Django checks the origin on HTTPS posts; a browser would send it itself
      outgoing.headers['Origin'] = _url.origin;
      final cookie = request.headers['cookie'];
      if (cookie != null) outgoing.headers['Cookie'] = cookie;
    }

    final httpClient = client ?? http.Client();
    final http.Response response;
    try {
      response = await httpClient
          .send(outgoing)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } finally {
      if (client == null) httpClient.close();
    }

    if (SessionExpiredException.matches(response)) {
      throw const SessionExpiredException();
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return decoded;
    } on FormatException {
      throw const ApiException(kBadResponseMessage);
    }
  }

  ApiException _refusal(Map<String, dynamic> data) {
    final message = data['message'] is String
        ? data['message'] as String
        : 'Akun belum bisa dinonaktifkan. Coba lagi.';
    if (data['blocking'] is List) {
      return DeactivationBlockedException(
        message,
        _blockingFrom(data['blocking']),
      );
    }
    return ApiException(message);
  }

  static List<BlockingTransaction> _blockingFrom(Object? raw) {
    try {
      return [
        for (final item in raw as List)
          BlockingTransaction.fromJson(item as Map<String, dynamic>),
      ];
    } on TypeError {
      throw const ApiException(kBadResponseMessage);
    }
  }
}
