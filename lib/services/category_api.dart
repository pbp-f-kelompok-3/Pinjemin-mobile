import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import '../models/category.dart';

import 'package:pbp_django_auth/pbp_django_auth.dart';

class ApiClient {
  ApiClient({http.Client? client, this.baseUrl = kBaseUrl})
      : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<List<Category>> getCategories() async {
    final response = await _client.get(
      _uri('/api/v1/categories/'),
      headers: const {'Accept': 'application/json'},
    );

    _ensureSuccess(response);

    final decoded = jsonDecode(response.body) as List<dynamic>;
    return decoded
        .map((item) => Category.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<Category> createCategory(
      Category category, {
        required String token,
      }) async {
      final response = await _client.post(
        _uri('/api/v1/categories/'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=UTF-8',
          'Authorization': 'Token $token',
        },
        body: jsonEncode({
          'name': category.name,
          'icon_url': category.iconUrl,
        }),
      );
    _ensureSuccess(response);

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    return Category.fromJson(decoded);
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }
    throw ApiException('Kategori belum tersedia.');
  }

}