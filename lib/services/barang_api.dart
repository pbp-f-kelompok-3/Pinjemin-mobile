import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../models/barang.dart';
import 'auth_service.dart';

class BarangApiException extends ApiException {
  const BarangApiException(
    super.message, {
    this.statusCode,
    this.errors = const {},
    this._unauthenticated = false,
  });

  final int? statusCode;
  final Map<String, String> errors;
  final bool _unauthenticated;

  bool get sessionExpired =>
      statusCode == 401 || (statusCode == 403 && _unauthenticated);
}

class BarangApi {
  BarangApi(
    CookieRequest session, {
    String baseUrl = kBaseUrl,
    http.Client? client,
  }) : _session = session,
       _baseUrl = Uri.parse(baseUrl),
       _client = client ?? http.Client();

  static const _items = '/barang/api/';
  final CookieRequest _session;
  final Uri _baseUrl;
  final http.Client _client;

  Future<List<Barang>> list() => _read(
    _request('GET', _items),
    (data) => (data as List<dynamic>).map(_parseBarang).toList(),
  );

  Future<Barang> detail(int id) =>
      _read(_request('GET', '$_items$id/'), _parseBarang);

  Future<List<BarangCategory>> categories() => _read(
    _request('GET', '${_items}pilihan/'),
    (data) => (data as List<dynamic>).map((row) {
      final json = row as Map<String, dynamic>;
      return BarangCategory(
        id: json['id'] as int,
        nama: json['nama'] as String,
      );
    }).toList(),
  );

  Future<Barang> save({
    int? id,
    required String nama,
    required String deskripsi,
    required int kategori,
    required String jenis,
    required int tarifPerHari,
    String? status,
    int? pickupLocation,
    PlatformFile? foto,
  }) async {
    final request = http.MultipartRequest(
      id == null ? 'POST' : 'PATCH',
      _baseUrl.resolve(id == null ? _items : '$_items$id/'),
    );
    request.fields.addAll({
      'nama_barang': nama,
      'deskripsi': deskripsi,
      'kategori': kategori.toString(),
      'jenis_penawaran': jenis,
      'tarif_per_hari': tarifPerHari.toString(),
      if (id != null && status != null) 'status_penawaran': status,
      if (pickupLocation != null) 'pickup_location': pickupLocation.toString(),
    });
    if (foto != null) request.files.add(await _photoPart(foto));
    return _read(request, _parseBarang);
  }

  Future<void> delete(int id) async {
    final response = await _send(_request('DELETE', '$_items$id/'));
    if (response.statusCode != 204) throw _badResponse(response);
  }

  void close() => _client.close();

  Barang _parseBarang(dynamic data) =>
      Barang.fromJson(data as Map<String, dynamic>, _baseUrl);

  http.Request _request(String method, String path) =>
      http.Request(method, _baseUrl.resolve(path));

  static Future<http.MultipartFile> _photoPart(PlatformFile foto) async {
    final subtype = switch (foto.extension?.toLowerCase()) {
      'jpg' || 'jpeg' => 'jpeg',
      'png' => 'png',
      'webp' => 'webp',
      _ => null,
    };
    if (subtype == null) {
      const message = 'Gunakan foto dalam format JPG, PNG, atau WebP.';
      throw const BarangApiException(message, errors: {'foto_utama': message});
    }
    const message = 'Foto tidak dapat dibaca. Pilih kembali foto barang.';
    const readError = BarangApiException(
      message,
      errors: {'foto_utama': message},
    );
    final List<int> bytes;
    try {
      bytes = await foto.readAsBytes();
    } on Exception {
      throw readError;
    }
    if (bytes.isEmpty) throw readError;
    return http.MultipartFile.fromBytes(
      'foto_utama',
      bytes,
      filename: foto.name,
      contentType: MediaType('image', subtype),
    );
  }

  Future<T> _read<T>(
    http.BaseRequest request,
    T Function(dynamic) parse,
  ) async {
    final response = await _send(request);
    try {
      return parse(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      throw _badResponse(response);
    } on TypeError {
      throw _badResponse(response);
    }
  }

  static BarangApiException _badResponse(http.Response response) =>
      BarangApiException(kBadResponseMessage, statusCode: response.statusCode);

  Future<http.Response> _send(http.BaseRequest request) async {
    request.followRedirects = false;
    request.headers['Accept'] = 'application/json';
    await _session.init();
    final cookie = _session.headers['cookie'];
    if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;
    if (request.method != 'GET') {
      final csrf = _session.cookies['csrftoken']?.value;
      if (csrf != null) request.headers['X-CSRFToken'] = csrf;
      if (!kIsWeb) request.headers['Origin'] = request.url.origin;
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const BarangApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const BarangApiException(kNetworkErrorMessage);
    }

    final status = response.statusCode;
    if (status >= 300 && status < 400) throw _badResponse(response);
    if (status < 200 || status >= 300) throw _failure(response);
    return response;
  }

  static BarangApiException _failure(http.Response response) {
    final status = response.statusCode;
    final data = _errorJson(response);
    final detail = data?['detail'];
    final message = detail is String && detail.trim().isNotEmpty
        ? detail.trim()
        : null;
    final normalized = message?.toLowerCase();
    final csrfFailure = normalized?.contains('csrf') ?? false;
    final unauthenticated =
        status == 403 &&
        !csrfFailure &&
        (data?['code'] == 'not_authenticated' ||
            normalized == 'authentication credentials were not provided.' ||
            normalized == 'authentication credentials were not provided');

    return BarangApiException(
      switch (status) {
        400 => message ?? 'Periksa kembali data barang.',
        401 => 'Sesi kamu berakhir. Silakan masuk kembali.',
        403 when unauthenticated =>
          'Sesi kamu berakhir. Silakan masuk kembali.',
        403 when csrfFailure =>
          'Verifikasi keamanan gagal. Muat ulang lalu coba lagi.',
        403 => 'Akses barang ditolak.',
        404 => 'Barang tidak ditemukan.',
        409 => message ?? 'Barang tidak dapat diubah atau dihapus saat ini.',
        _ => 'Layanan barang belum tersedia. Coba lagi nanti.',
      },
      statusCode: status,
      errors: status == 400 ? _fieldErrors(data?['errors']) : const {},
      unauthenticated: unauthenticated,
    );
  }

  static Map<String, dynamic>? _errorJson(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static Map<String, String> _fieldErrors(Object? data) {
    if (data is! Map<String, dynamic>) return const {};
    final errors = <String, String>{};
    for (final entry in data.entries) {
      final value = entry.value;
      if (value is String) {
        errors[entry.key] = value;
      } else if (value is List) {
        final messages = value.whereType<String>().join('\n');
        if (messages.isNotEmpty) errors[entry.key] = messages;
      }
    }
    return Map.unmodifiable(errors);
  }
}
