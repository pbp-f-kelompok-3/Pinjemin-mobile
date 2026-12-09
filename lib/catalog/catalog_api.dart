import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../services/auth_service.dart'
    show kBaseUrl, kBadResponseMessage, kNetworkErrorMessage;
import 'catalog_actions.dart';
import 'catalog_models.dart';

class CatalogException implements Exception {
  const CatalogException(this.message, {this.status});

  final String message;
  final int? status;
}

class CatalogFiltersUnavailable extends CatalogException {
  const CatalogFiltersUnavailable()
    : super('Filter katalog belum tersedia di server.');
}

bool _isWidgetTestBinding() {
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {
    return false;
  }
}

class CatalogApi {
  CatalogApi({
    String? baseUrl,
    http.Client? client,
    bool? enableWebPickupFallback,
  }) : _origin = Uri.parse(baseUrl ?? _defaultBaseUrl),
       _client = client ?? http.Client(),
       _ownsClient = client == null,
       supportsWebPickupFallback =
           enableWebPickupFallback ??
           (client == null && !_isWidgetTestBinding());

  static String get _defaultBaseUrl {
    const configured = String.fromEnvironment('PINJEMIN_CATALOG_BASE_URL');
    if (kDebugMode && configured.isNotEmpty) {
      final uri = Uri.tryParse(configured);
      if (uri != null &&
          uri.scheme == 'http' &&
          uri.host == '127.0.0.1' &&
          uri.userInfo.isEmpty &&
          (uri.path.isEmpty || uri.path == '/') &&
          !uri.hasQuery &&
          !uri.hasFragment) {
        return uri.origin;
      }
    }
    return kBaseUrl;
  }

  static const _path = '/barang/api/katalog/';
  static const _timeout = Duration(seconds: 15);
  final Uri _origin;
  final http.Client _client;
  final bool _ownsClient;
  final bool supportsWebPickupFallback;
  final Map<int, Future<CatalogPickupMap?>> _publicPickupCache = {};

  bool get supportsAutoLocation => _ownsClient && !_isWidgetTestBinding();

  Uri get origin => _origin;

  Future<CatalogActions> actions(CookieRequest session, int id) async {
    if (_origin.origin != Uri.parse(kBaseUrl).origin) {
      throw const CatalogException(
        'Aksi akun hanya tersedia untuk katalog PWS.',
      );
    }
    return CatalogActions.load(_client, session, id);
  }

  Future<CatalogPage> list({
    int page = 1,
    CatalogFilter filter = const CatalogFilter(),
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page');
    final query = filter.query.trim();
    final parameters = {
      if (query.isNotEmpty) 'q': query,
      if (filter.categoryId case final id?) 'kategori': '$id',
      if (filter.priceType case final type?) 'price_type': type.value,
      if (filter.minPrice case final min?) 'min_price': '$min',
      if (filter.maxPrice case final max?) 'max_price': '$max',
      if (filter.sort != CatalogSort.terbaru) 'sort': filter.sort.value,
      if (page != 1) 'page': '$page',
    };
    final uri = _origin
        .resolve(_path)
        .replace(queryParameters: parameters.isEmpty ? null : parameters);
    return _json(uri, (json) {
      final data = json as Map<String, dynamic>;
      return CatalogPage(
        count: data['count'] as int,
        next: _pageNumber(data['next'], uri),
        previous: _pageNumber(data['previous'], uri),
        results: (data['results'] as List)
            .map(
              (row) =>
                  CatalogItem.fromJson(row as Map<String, dynamic>, _origin),
            )
            .toList(growable: false),
      );
    }, requireFilters: filter.isActive);
  }

  Future<List<CatalogCategory>> categories() async {
    try {
      return await _json(_origin.resolve('${_path}kategori/'), (json) {
        final seen = <int>{};
        return List<CatalogCategory>.unmodifiable(
          (json as List).map((entry) {
            final data = entry as Map<String, dynamic>;
            final id = data['id'] as int;
            final nama = (data['nama'] as String).trim();
            if (id <= 0 || nama.isEmpty || !seen.add(id)) {
              throw const FormatException('kategori');
            }
            return CatalogCategory(id: id, nama: nama);
          }),
        );
      });
    } on CatalogException catch (error) {
      if (error.status == 404 || error.status == 405) {
        throw const CatalogFiltersUnavailable();
      }
      rethrow;
    }
  }

  int? _pageNumber(Object? ref, Uri current) {
    if (ref is int) return ref > 0 ? ref : null;
    if (ref is! String || ref.isEmpty) return null;
    final uri = catalogPhotoUri(ref, current);
    if (uri == null || uri.path != _path) return null;
    final number = int.tryParse(uri.queryParameters['page'] ?? '1');
    return number != null && number > 0 ? number : null;
  }

  Future<CatalogItem> detail(int id) => _json(
    _origin.resolve('$_path$id/'),
    (data) => CatalogItem.fromJson(
      data as Map<String, dynamic>,
      _origin,
      detail: true,
    ),
  );

  /// Fallback untuk membaca titik peta (`pickup-detail-data`) dari halaman
  /// detail web `/barang/<id>/` ketika endpoint JSON publik belum menyediakan
  /// koordinat atau label lokasi penjemputan. Untuk panggilan anonim, hasilnya
  /// di-cache per `CatalogApi` agar katalog Home dan halaman Detail tidak
  /// melakukan request ganda.
  Future<CatalogPickupMap?> pickupMap(int id, {CookieRequest? session}) {
    if (!supportsWebPickupFallback) return Future.value(null);
    if (session == null) {
      return _publicPickupCache.putIfAbsent(id, () => _fetchPickupMap(id));
    }
    return _fetchPickupMap(id, session: session);
  }

  Future<CatalogPickupMap?> _fetchPickupMap(
    int id, {
    CookieRequest? session,
  }) async {
    final uri = _origin.resolve('/barang/$id/');
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'text/html';
    if (session != null &&
        !kIsWeb &&
        _origin.origin == Uri.parse(kBaseUrl).origin) {
      await session.init();
      final cookie = session.headers['cookie'];
      if (cookie != null) request.headers['Cookie'] = cookie;
    }
    try {
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode != 200) {
        response.stream.listen(null).cancel().ignore();
        return null;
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
          .timeout(_timeout);
      final html = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      return CatalogPickupMap.fromDetailHtml(html);
    } on Exception {
      return null;
    }
  }

  Future<T> _json<T>(
    Uri uri,
    T Function(Object?) parse, {
    bool requireFilters = false,
  }) async {
    final bytes = await _get(
      uri,
      'application/json',
      2 * 1024 * 1024,
      requireFilters: requireFilters,
    );
    try {
      return parse(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      throw const CatalogException(kBadResponseMessage);
    } on TypeError {
      throw const CatalogException(kBadResponseMessage);
    } on NoSuchMethodError {
      throw const CatalogException(kBadResponseMessage);
    }
  }

  Future<Uint8List> photo(Uri uri) {
    if (catalogPhotoUri(uri.toString(), _origin) != uri) {
      throw const CatalogException(kBadResponseMessage);
    }
    return _get(uri, 'image/*', 6 * 1024 * 1024);
  }

  Future<Uint8List> _get(
    Uri uri,
    String accept,
    int limit, {
    bool requireFilters = false,
  }) async {
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = accept;
    try {
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode != 200) {
        response.stream.listen(null).cancel().ignore();
        throw CatalogException(
          'Gagal memuat data dari server.',
          status: response.statusCode,
        );
      }
      if (requireFilters && response.headers['x-catalog-filters'] != '1') {
        response.stream.listen(null).cancel().ignore();
        throw const CatalogFiltersUnavailable();
      }
      final bytes = BytesBuilder(copy: false);
      await response.stream
          .forEach((chunk) {
            if (bytes.length + chunk.length > limit) {
              throw const CatalogException(kBadResponseMessage);
            }
            bytes.add(chunk);
          })
          .timeout(_timeout);
      return bytes.takeBytes();
    } on CatalogException {
      rethrow;
    } on Exception {
      throw const CatalogException(kNetworkErrorMessage);
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
