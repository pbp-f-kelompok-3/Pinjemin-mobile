import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../catalog/catalog_models.dart';
import '../models/transaction.dart';
import 'auth_service.dart';

bool _isWidgetTestBinding() {
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {
    return false;
  }
}

class TransactionApi {
  TransactionApi(
    this._session, {
    this.baseUrl = kBaseUrl,
    http.Client? client,
    bool? enableWebPickupFallback,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       supportsWebPickupFallback =
           enableWebPickupFallback ??
           (client == null && !_isWidgetTestBinding());

  static const _orders = '/api/pesanan/';
  final CookieRequest _session;
  final http.Client _client;
  final bool _ownsClient;
  final bool supportsWebPickupFallback;
  final String baseUrl;

  bool get supportsAutoLocation => _ownsClient && !_isWidgetTestBinding();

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

  /// Membaca koordinat titik temu lengkap (`order-pickup-data`), tautan
  /// WhatsApp (`https://wa.me/...`), dan ulasan tersimpan dari halaman detail
  /// transaksi web `/transaksi/<id>/` untuk pemilik & peminjam terkait.
  Future<
    ({
      CatalogPickupMap? pickupMap,
      Uri? whatsappUrl,
      TransactionReview? review,
    })
  >
  orderWebExtras(String id) async {
    if (!supportsWebPickupFallback) {
      return (pickupMap: null, whatsappUrl: null, review: null);
    }
    final uri = Uri.parse(baseUrl).resolve(
      '/transaksi/${Uri.encodeComponent(id)}/',
    );
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'text/html';
    await _session.init();
    final cookie = _session.headers['cookie'];
    if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;
    try {
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        response.stream.listen(null).cancel().ignore();
        return (pickupMap: null, whatsappUrl: null, review: null);
      }
      final bytes = BytesBuilder(copy: false);
      const limit = 2 * 1024 * 1024;
      await response.stream
          .forEach((chunk) {
            if (bytes.length + chunk.length > limit) {
              throw const FormatException('html too large');
            }
            bytes.add(chunk);
          })
          .timeout(const Duration(seconds: 15));
      final html = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      return (
        pickupMap: CatalogPickupMap.fromOrderHtml(html),
        whatsappUrl: extractWhatsAppUriFromHtml(html),
        review: extractReviewFromHtml(html),
      );
    } on Exception {
      return (pickupMap: null, whatsappUrl: null, review: null);
    }
  }

  Future<CatalogPickupMap?> pickupRouteMap(String id) async =>
      (await orderWebExtras(id)).pickupMap;

  /// Mengirim rating & ulasan untuk pesanan selesai melalui API DRF, dengan
  /// fallback otomatis ke form web `/transaksi/<id>/ulasan/` bila endpoint API
  /// belum ter-deploy di server PWS.
  Future<RentalTransaction> submitReview(
    String id, {
    required int rating,
    required String comment,
  }) async {
    try {
      return await _order(
        'POST',
        '${_path(id)}review/',
        body: {'rating': rating, 'komentar': comment.trim()},
      );
    } on ApiException catch (error) {
      if (error.message != 'Pesanan atau layanan transaksi tidak tersedia.') {
        rethrow;
      }
    }
    final uri = Uri.parse(baseUrl).resolve(
      '/transaksi/${Uri.encodeComponent(id)}/ulasan/',
    );
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'text/html'
      ..headers['Content-Type'] = 'application/x-www-form-urlencoded';
    await _session.init();
    final cookie = _session.headers['cookie'];
    if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;
    final csrf = _session.cookies['csrftoken']?.value;
    if (csrf != null) request.headers['X-CSRFToken'] = csrf;
    if (!kIsWeb) {
      request.headers['Origin'] = uri.origin;
      request.headers['Referer'] = uri.toString();
    }
    request.bodyFields = {
      'rating': '$rating',
      'komentar': comment.trim(),
      if (csrf != null) 'csrfmiddlewaretoken': csrf,
    };
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    }
    if (response.statusCode != 302 && response.statusCode != 200) {
      throw const ApiException('Ulasan gagal disimpan. Coba lagi.');
    }
    return detail(id);
  }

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
