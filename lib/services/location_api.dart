import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/location.dart';
import 'auth_service.dart';

class LocationApi {
  LocationApi(this._session, {this.baseUrl = kBaseUrl, http.Client? client})
    : _client = client ?? http.Client();

  static const _pickups = '/api/lokasi-penjemputan/';
  static final Map<String, List<PickupLocation>> _cache = {};
  final CookieRequest _session;
  final http.Client _client;
  final String baseUrl;
  bool _lastLoadedFromCache = false;

  List<PickupLocation>? get cachedLocations => _cache[baseUrl];
  bool get lastLoadedFromCache => _lastLoadedFromCache;
  String get _prefsCacheKey => 'pinjemin_saved_locations_$baseUrl';

  Future<void> _persistCache(List<PickupLocation> list) async {
    _cache[baseUrl] = List.unmodifiable(list);
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        list
            .map(
              (item) => {
                'id': item.id,
                'label': item.label,
                'address': item.address,
                'latitude': item.point.latitude,
                'longitude': item.point.longitude,
              },
            )
            .toList(),
      );
      await prefs.setString(_prefsCacheKey, encoded);
    } catch (_) {
      // Abaikan kegagalan penyimpanan lokal agar tidak mengganggu alur utama.
    }
  }

  Future<List<PickupLocation>?> _readPersistentCache() async {
    final memory = _cache[baseUrl];
    if (memory != null) return List.of(memory);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(PickupLocation.fromJson)
          .toList();
      _cache[baseUrl] = List.unmodifiable(list);
      return list;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close();

  Future<String> currentArea(LatLng point) async {
    await _session.init();
    final uri = Uri.parse(baseUrl).resolve('/lokasi/terkini/');
    final request = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'application/json'
      ..body = jsonEncode({
        'latitude': double.parse(point.latitude.toStringAsFixed(3)),
        'longitude': double.parse(point.longitude.toStringAsFixed(3)),
      });
    final token = _session.cookies['csrftoken']?.value;
    if (token != null) request.headers['X-CSRFToken'] = token;
    if (!kIsWeb) {
      final cookie = _session.headers['cookie'];
      if (cookie != null) request.headers['Cookie'] = cookie;
      request.headers['Origin'] = uri.origin;
    }
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>) throw const FormatException();
      if (response.statusCode != 200) {
        throw ApiException(
          data['error'] is String
              ? data['error'] as String
              : 'Nama wilayah belum dapat ditemukan. Coba lagi.',
        );
      }
      final label = data['label'];
      if (label is! String || label.trim().isEmpty || label.length > 120) {
        throw const FormatException();
      }
      return label;
    } on TimeoutException {
      throw const ApiException(
        'Layanan lokasi terlalu lama merespons. Coba lagi.',
      );
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } on FormatException {
      throw const ApiException(kBadResponseMessage);
    }
  }

  Future<List<NearbyItem>> nearby(LatLng point, int radius) => _call(
    'GET',
    '/api/barang-terdekat/',
    (data) => ((data as Map<String, dynamic>)['items'] as List)
        .map((item) => NearbyItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    query: {
      'latitude': point.latitude.toStringAsFixed(6),
      'longitude': point.longitude.toStringAsFixed(6),
      'radius': '$radius',
    },
    authenticated: false,
  );

  Future<List<PickupLocation>> savedLocations() async {
    try {
      final list = await _call(
        'GET',
        _pickups,
        (data) => (data as List)
            .map(
              (location) =>
                  PickupLocation.fromJson(location as Map<String, dynamic>),
            )
            .toList(),
      );
      _lastLoadedFromCache = false;
      await _persistCache(list);
      return list;
    } on ApiException catch (error) {
      if (error.message == kNetworkErrorMessage) {
        final cached = await _readPersistentCache();
        if (cached != null) {
          _lastLoadedFromCache = true;
          return cached;
        }
      }
      rethrow;
    }
  }

  Future<PickupLocation> save({
    required String label,
    required String address,
    required LatLng point,
    int? id,
  }) async {
    final saved = await _call(
      id == null ? 'POST' : 'PATCH',
      id == null ? _pickups : '$_pickups$id/',
      (data) => PickupLocation.fromJson(data as Map<String, dynamic>),
      body: {
        'label': label,
        'address': address,
        'latitude': point.latitude.toStringAsFixed(6),
        'longitude': point.longitude.toStringAsFixed(6),
      },
    );
    final current = _cache[baseUrl];
    if (current != null) {
      final updated = [
        saved,
        ...current.where((item) => item.id != saved.id),
      ];
      await _persistCache(updated);
    }
    return saved;
  }

  Future<void> delete(int id) async {
    await _call('DELETE', '$_pickups$id/', (_) {});
    final current = _cache[baseUrl];
    if (current != null) {
      await _persistCache(
        current.where((item) => item.id != id).toList(),
      );
    }
  }

  Future<T> _call<T>(
    String method,
    String path,
    T Function(dynamic) parse, {
    Map<String, String>? query,
    Map<String, String>? body,
    bool authenticated = true,
  }) async {
    final uri = Uri.parse(baseUrl)
        .resolve(path)
        .replace(queryParameters: query);
    final request = http.Request(method, uri)..followRedirects = false;
    request.headers['Accept'] = 'application/json';
    if (authenticated) {
      await _session.init();
      final cookie = _session.headers['cookie'];
      if (!kIsWeb && cookie != null) request.headers['Cookie'] = cookie;
      if (method != 'GET') {
        final csrf = _session.cookies['csrftoken']?.value;
        if (csrf != null) request.headers['X-CSRFToken'] = csrf;
        if (!kIsWeb) request.headers['Origin'] = uri.origin;
      }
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
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    }

    if (authenticated && SessionExpiredException.matches(response)) {
      throw const SessionExpiredException();
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ApiException('Akses lokasi ditolak. Coba masuk ulang.');
    }
    if (response.statusCode == 400) {
      throw const ApiException('Periksa kembali data atau titik lokasi.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const ApiException(
        'Layanan lokasi belum tersedia. Coba lagi nanti.',
      );
    }
    try {
      return parse(
        response.statusCode == 204
            ? null
            : jsonDecode(utf8.decode(response.bodyBytes)),
      );
    } on FormatException {
      throw const ApiException(kBadResponseMessage);
    } on TypeError {
      throw const ApiException(kBadResponseMessage);
    }
  }
}
