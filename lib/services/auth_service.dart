import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../models/profile.dart';

const String kBaseUrl = 'https://roisul-umam-pinjemin.pws.cs.ui.ac.id';

/// Error with a message that is safe to show to the user as-is.
class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  bool get sessionExpired => false;

  @override
  String toString() => message;
}

class SessionExpiredException extends ApiException {
  const SessionExpiredException()
    : super('Sesi kamu berakhir. Silakan masuk kembali.');

  static bool matches(http.Response response) {
    if (response.statusCode == 401) return true;
    if (response.statusCode != 403) return false;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) return false;
      final detail = data['detail']?.toString().trim().toLowerCase();
      if (detail?.contains('csrf') == true) return false;
      return data['code'] == 'not_authenticated' ||
          detail == 'authentication credentials were not provided.' ||
          detail == 'authentication credentials were not provided';
    } on FormatException {
      return false;
    }
  }

  @override
  bool get sessionExpired => true;
}

const String kNetworkErrorMessage =
    'Tidak bisa terhubung ke server. Cek koneksimu lalu coba lagi.';
const String kBadResponseMessage =
    'Server memberi jawaban yang tidak dikenali. Coba lagi beberapa saat.';

/// Returns the SSO ticket when [url] is the mobile callback URL, otherwise null.
String? ticketFromCallbackUrl(String url, String callbackPrefix) {
  if (!url.startsWith(callbackPrefix)) return null;
  final ticket = Uri.parse(url).queryParameters['ticket'];
  if (ticket == null || ticket.isEmpty) return null;
  return ticket;
}

/// Wraps [CookieRequest] for the /akun/api/ endpoints.
///
/// Every POST carries the X-CSRFToken header (copied from the csrftoken cookie)
/// and an Origin header, because Django checks the origin on HTTPS requests and
/// Dart's http client, unlike a browser, does not send one by itself.
class AuthService {
  AuthService(this.request, {this.baseUrl = kBaseUrl});

  final CookieRequest request;
  final String baseUrl;

  String get callbackPrefix => '$baseUrl/akun/api/sso/callback/';

  void syncCsrfHeaders() {
    final token = request.cookies['csrftoken']?.value;
    if (token != null) {
      request.headers['X-CSRFToken'] = token;
    }
    request.headers['Origin'] = baseUrl;
  }

  /// Runs a CookieRequest call and turns transport and format failures into [ApiException].
  Future<Map<String, dynamic>> _call(Future<dynamic> Function() send) async {
    final dynamic data;
    try {
      data = await send();
    } on FormatException {
      // An HTML page (404, server error) instead of the API's JSON
      throw const ApiException(kBadResponseMessage);
    } on Exception {
      throw const ApiException(kNetworkErrorMessage);
    }
    if (data is! Map<String, dynamic>) {
      throw const ApiException(kNetworkErrorMessage);
    }
    return data;
  }

  Map<String, dynamic> _requireSuccess(Map<String, dynamic> data) {
    if (data['status'] != true) {
      throw ApiException(
        data['message'] as String? ?? 'Terjadi kesalahan. Coba lagi.',
      );
    }
    return data;
  }

  /// Step 1 of login: asks the server for the SSO UI URL (this also sets csrftoken).
  Future<String> fetchLoginUrl() async {
    final data = _requireSuccess(
      await _call(() => request.get('$baseUrl/akun/api/sso/start/')),
    );
    return data['login_url'] as String;
  }

  /// Step 2 of login: trades the SSO ticket for a Django session.
  Future<Profile> exchangeTicket(String ticket) async {
    syncCsrfHeaders();
    final data = _requireSuccess(
      await _call(
        () => request.login('$baseUrl/akun/api/sso/exchange/', {
          'ticket': ticket,
        }),
      ),
    );
    // Django rotates the CSRF token on login, so copy the new one
    syncCsrfHeaders();
    return Profile.fromJson(data['profile']);
  }

  /// Checks the session stored on the device. Returns null when there is none
  /// or the server says it has expired.
  Future<Profile?> restoreSession({bool Function()? isCurrent}) async {
    await request.init();
    if (!request.loggedIn || isCurrent?.call() == false) return null;

    final data = await _call(() => request.get('$baseUrl/akun/api/me/'));
    if (isCurrent?.call() == false) return null;
    if (data['status'] != true) {
      await clearLocalSession();
      return null;
    }
    syncCsrfHeaders();
    return Profile.fromJson(data['profile']);
  }

  /// Reads the profile again, for example to pick up new reviews.
  Future<Profile> fetchProfile() async {
    final data = await _call(() => request.get('$baseUrl/akun/api/me/'));
    // The endpoint only answers false when the session is gone
    if (data['status'] != true) throw const SessionExpiredException();
    return Profile.fromJson(data['profile']);
  }

  /// Switches the active account mode ('renter' or 'seller') and returns the
  /// refreshed profile.
  Future<Profile> toggleMode({String? mode, http.Client? client}) async {
    await request.init();
    syncCsrfHeaders();
    final ownClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final url = Uri.parse('$baseUrl/akun/mode/toggle/');
      final outgoing = http.Request('POST', url)
        ..followRedirects = false
        ..headers['Accept'] = 'application/json'
        ..headers['X-Requested-With'] = 'XMLHttpRequest'
        ..headers['X-CSRFToken'] = request.cookies['csrftoken']?.value ?? '';
      if (mode != null) {
        outgoing.bodyFields = {'mode': mode};
      }
      if (!kIsWeb) {
        outgoing.headers['Origin'] = url.origin;
        final cookie = request.headers['cookie'];
        if (cookie != null) outgoing.headers['Cookie'] = cookie;
      }
      final streamed = await httpClient
          .send(outgoing)
          .timeout(const Duration(seconds: 12));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 302 ||
          SessionExpiredException.matches(response)) {
        throw const SessionExpiredException();
      }
      if (response.statusCode != 200) {
        throw const ApiException('Mode akun belum dapat diubah. Coba lagi.');
      }
      return await fetchProfile();
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  /// Updates the user's profile fields (and optional photo) via
  /// POST /akun/profil/edit/ and returns the refreshed profile.
  Future<Profile> updateProfile({
    required String phone,
    required String location,
    required String bio,
    String? photoName,
    Uint8List? photoBytes,
    bool removePhoto = false,
    bool? showPhotoInPublicCatalog,
    http.Client? client,
  }) async {
    await request.init();
    syncCsrfHeaders();
    final ownClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final url = Uri.parse('$baseUrl/akun/profil/edit/');
      final outgoing = http.MultipartRequest('POST', url)
        ..followRedirects = false
        ..headers['X-CSRFToken'] = request.cookies['csrftoken']?.value ?? ''
        ..fields.addAll({
          'phone': phone,
          'location': location,
          'bio': bio,
          if (showPhotoInPublicCatalog case final enabled?)
            'show_photo_in_public_catalog': enabled.toString(),
          if (removePhoto && photoBytes == null) 'remove_photo': 'on',
        });
      if (!kIsWeb) {
        outgoing.headers['Origin'] = url.origin;
        final cookie = request.headers['cookie'];
        if (cookie != null) outgoing.headers['Cookie'] = cookie;
      }
      if (photoBytes != null && photoName != null) {
        final ext = photoName.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
        outgoing.files.add(
          http.MultipartFile.fromBytes(
            'photo',
            photoBytes,
            filename: photoName,
            contentType: MediaType('image', ext),
          ),
        );
      }
      final streamed = await httpClient
          .send(outgoing)
          .timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      if (SessionExpiredException.matches(response)) {
        throw const SessionExpiredException();
      }
      if (response.statusCode == 302 || response.statusCode == 303) {
        final redirectTarget = response.headers['location'] ?? '';
        if (redirectTarget.contains('login')) {
          throw const SessionExpiredException();
        }
        return await fetchProfile();
      }
      if (response.statusCode == 200) {
        throw const ApiException(
          'Periksa kembali format nomor WhatsApp, foto, atau bio yang diisi.',
        );
      }
      throw const ApiException('Profil belum dapat diperbarui. Coba lagi.');
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  /// Membaca daftar ulasan diterima dari halaman aktivitas profil web
  /// `/akun/profil/aktivitas/?tab=reviews` sebagai fallback bila server PWS
  /// belum menyertakan array `reviews` di `/akun/api/me/`.
  Future<List<ProfileReview>> fetchProfileReviews({http.Client? client}) async {
    await request.init();
    final ownClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final uri = Uri.parse('$baseUrl/akun/profil/aktivitas/?tab=reviews');
      final outgoing = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Accept'] = 'text/html';
      if (!kIsWeb) {
        final cookie = request.headers['cookie'];
        if (cookie != null) outgoing.headers['Cookie'] = cookie;
      }
      final response = await httpClient
          .send(outgoing)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return const [];
      final html = utf8.decode(response.bodyBytes, allowMalformed: true);
      return extractProfileReviewsFromHtml(html);
    } on Exception {
      return const [];
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  /// Ends the Django session before clearing its local copy.
  Future<void> logout({http.Client? client}) async {
    await request.init();
    syncCsrfHeaders();
    final ownClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final url = Uri.parse('$baseUrl/akun/logout/');
      final outgoing = http.Request('POST', url)
        ..followRedirects = false
        ..headers['X-CSRFToken'] = request.cookies['csrftoken']?.value ?? '';
      if (!kIsWeb) {
        outgoing.headers['Origin'] = url.origin;
        final cookie = request.headers['cookie'];
        if (cookie != null) outgoing.headers['Cookie'] = cookie;
      }
      final response = await httpClient
          .send(outgoing)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 302 &&
          response.statusCode != 303 &&
          response.statusCode != 200) {
        throw const ApiException('Gagal keluar. Coba lagi.');
      }
      await clearLocalSession();
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  /// Forgets the session on this device, including the copy in SharedPreferences.
  Future<void> clearLocalSession() async {
    request.cookies = {};
    request.headers.remove('cookie');
    request.headers.remove('X-CSRFToken');
    request.loggedIn = false;
    request.jsonData = {};
    await request.persist('{}');
  }
}
