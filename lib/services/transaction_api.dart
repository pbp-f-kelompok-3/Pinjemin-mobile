import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../models/transaction.dart';
import 'auth_service.dart';

class TransactionApi {
  TransactionApi(this._session, {this.baseUrl = kBaseUrl, http.Client? client})
    : _client = client ?? http.Client();

  static const _orders = '/api/pesanan/';
  final CookieRequest _session;
  final http.Client _client;
  final String baseUrl;

  void close() => _client.close();

  Future<List<RentalTransaction>> history() async {
    final data = await _send('GET', _orders);
    final rows = _transactionRows(data);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(RentalTransaction.fromJson)
        .toList();
  }

  Future<RentalTransaction> detail(String id) => _order('GET', _path(id));

  Future<RentalTransaction> createDraft({
    required int itemId,
    required String draftId,
    required DateTime start,
    required int days,
  }) => _order(
    'POST',
    _orders,
    body: {'barang_id': itemId, 'draft_id': draftId, ..._schedule(start, days)},
  );

  Future<RentalTransaction> edit(String id, DateTime start, int days) =>
      _order('PATCH', _path(id), body: _schedule(start, days));

  Future<void> deleteDraft(String id) async {
    await _send('DELETE', _path(id));
  }

  Future<RentalTransaction> action(String id, String action) =>
      _order('POST', '${_path(id)}$action/');

  Future<Uri> paymentUrl(String id) async {
    final data = await _send('POST', '${_path(id)}pay/');
    final value = data is Map<String, dynamic> ? data['payment_url'] : null;
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'app.sandbox.midtrans.com' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443) {
      throw const ApiException('Tautan pembayaran tidak valid.');
    }
    return uri;
  }

  String _path(String id) => '$_orders${Uri.encodeComponent(id)}/';

  Map<String, dynamic> _schedule(DateTime start, int days) => {
    'mulai': start.toUtc().toIso8601String(),
    'durasi': days,
  };

  Future<RentalTransaction> _order(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final data = await _send(method, path, body: body);
    if (data is! Map<String, dynamic> || data['id'] == null) {
      throw const ApiException(kBadResponseMessage);
    }
    return RentalTransaction.fromJson(data);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(baseUrl).resolve(path);
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';

    await _session.init();
    final cookie = _session.headers['cookie'];
    if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;
    if (method != 'GET') {
      final csrf = _session.cookies['csrftoken']?.value;
      if (csrf != null) request.headers['X-CSRFToken'] = csrf;
      if (!kIsWeb) request.headers['Origin'] = uri.origin;
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    }
    if (SessionExpiredException.matches(response)) {
      throw const SessionExpiredException();
    }
    if (response.statusCode == 204) return null;

    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        throw const ApiException(kBadResponseMessage);
      }
    }
    if (response.statusCode == 403) {
      throw const ApiException('Akses transaksi ditolak.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw ApiException(
        message is String
            ? message
            : switch (response.statusCode) {
                400 => 'Periksa kembali jadwal atau status pesanan.',
                404 => 'Pesanan atau layanan transaksi tidak tersedia.',
                _ => 'Transaksi gagal diproses. Coba lagi.',
              },
      );
    }
    return decoded;
  }

  List<dynamic> _transactionRows(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map<String, dynamic>) {
      if (decoded['status'] == false) {
        final message = decoded['message'];
        throw ApiException(
          message is String ? message : 'Riwayat transaksi gagal dimuat.',
        );
      }
      for (final key in ['results', 'pesanan', 'orders', 'data']) {
        final value = decoded[key];
        if (value is List) return value;
        if (value is Map<String, dynamic>) {
          for (final nestedKey in ['results', 'pesanan', 'orders']) {
            if (value[nestedKey] is List) return value[nestedKey] as List;
          }
        }
      }
    }
    throw const ApiException(kBadResponseMessage);
  }
}
