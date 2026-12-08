import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';

import '../models/profile.dart';
import 'auth_service.dart';

/// Largest profile photo the server accepts (accounts/forms.py).
const int kMaxProfilePhotoBytes = 10 * 1024 * 1024;

/// A profile photo picked on the device, already read into memory.
class PickedPhoto {
  const PickedPhoto({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// Opens the device's file picker for a photo. Resolves with null when the
/// user cancels.
typedef PhotoPicker = Future<PickedPhoto?> Function();

Future<PickedPhoto?> pickPhotoFromDevice() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png'],
  );
  if (file == null) return null;
  return PickedPhoto(name: file.name, bytes: await file.readAsBytes());
}

/// Same rules as the server: JPG or PNG, at most 10 MB. The file header is
/// checked too, so a renamed file is caught before the upload.
String? validateProfilePhoto(PickedPhoto photo) {
  final bytes = photo.bytes;
  if (bytes.isEmpty) return 'Foto tidak dapat dibaca. Pilih foto lain.';
  if (bytes.length > kMaxProfilePhotoBytes) {
    return 'Ukuran foto maksimal 10 MB.';
  }

  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      listEquals(bytes.sublist(0, signature.length), signature);

  final valid = switch (photo.extension) {
    'jpg' || 'jpeg' => startsWith(const [0xff, 0xd8, 0xff]),
    'png' => startsWith(const [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]),
    _ => false,
  };
  return valid ? null : 'Format foto harus JPG, JPEG, atau PNG.';
}

/// The server refused the form. [fieldErrors] holds the first message for
/// each field it named, keyed by the form field (phone, location, bio, photo,
/// mode, accept_privacy).
class OnboardingException extends ApiException {
  const OnboardingException(super.message, {this.fieldErrors = const {}});

  final Map<String, String> fieldErrors;
}

/// Sends the onboarding form to POST /akun/api/onboarding/ as multipart, so
/// the optional photo travels in the same request.
class OnboardingApi {
  OnboardingApi(this.request, {this.baseUrl = kBaseUrl, this.client});

  final CookieRequest request;
  final String baseUrl;

  /// Injected in tests; by default each call opens and closes its own.
  final http.Client? client;

  /// Saves the profile and returns it with isOnboarded set. An account that
  /// is already onboarded (409, for example finished on the web) also counts
  /// as done, using the profile the server sends back.
  Future<Profile> submit({
    required String phone,
    required String location,
    required String bio,
    required String mode,
    PickedPhoto? photo,
  }) async {
    await request.init();
    final url = Uri.parse('$baseUrl/akun/api/onboarding/');
    final outgoing = http.MultipartRequest('POST', url)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json'
      ..fields.addAll({
        'phone': phone,
        'location': location,
        'bio': bio,
        'mode': mode,
        'accept_privacy': 'true',
      });
    final csrf = request.cookies['csrftoken']?.value;
    if (csrf != null) outgoing.headers['X-CSRFToken'] = csrf;
    if (!kIsWeb) {
      // Django checks the origin on HTTPS posts; a browser would send it itself
      outgoing.headers['Origin'] = url.origin;
      final cookie = request.headers['cookie'];
      if (cookie != null) outgoing.headers['Cookie'] = cookie;
    }
    if (photo != null) {
      outgoing.files.add(
        http.MultipartFile.fromBytes(
          'photo',
          photo.bytes,
          filename: photo.name,
          contentType: MediaType(
            'image',
            photo.extension == 'png' ? 'png' : 'jpeg',
          ),
        ),
      );
    }

    final httpClient = client ?? http.Client();
    final http.Response response;
    try {
      // A 10 MB photo on a slow connection needs more than the usual 12 s
      response = await httpClient
          .send(outgoing)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const ApiException(kNetworkErrorMessage);
    } on http.ClientException {
      throw const ApiException(kNetworkErrorMessage);
    } finally {
      if (client == null) httpClient.close();
    }
    return _read(response);
  }

  Profile _read(http.Response response) {
    if (SessionExpiredException.matches(response)) {
      throw const SessionExpiredException();
    }
    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } on FormatException {
      throw const ApiException(kBadResponseMessage);
    }

    final profile = data['profile'];
    final done = data['status'] == true || response.statusCode == 409;
    if (done && profile is Map<String, dynamic>) {
      try {
        return Profile.fromJson(profile);
      } on TypeError {
        throw const ApiException(kBadResponseMessage);
      }
    }

    final message = data['message'];
    throw OnboardingException(
      message is String ? message : 'Profil belum bisa disimpan. Coba lagi.',
      fieldErrors: _firstErrors(data['errors']),
    );
  }

  static Map<String, String> _firstErrors(Object? errors) {
    if (errors is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in errors.entries)
        if (value is List && value.isNotEmpty) '$key': '${value.first}',
    };
  }
}
