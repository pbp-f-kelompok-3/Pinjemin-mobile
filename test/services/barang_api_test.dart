import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/models/barang.dart';
import 'package:pinjemin_mobile/services/barang_api.dart';

import '../helpers/fakes.dart';

const _baseUrl = 'https://pinjemin.test';
const _collection = '/barang/api/';
const _detail = '/barang/api/42/';
const _choices = '/barang/api/pilihan/';
const _nama = 'Kamera café & lensa + tas';
const _deskripsi = 'Kondisi 95% − siap dipakai.\nHubungi pemilik = Rani.';
const _barang = {
  'id': 42,
  'nama_barang': _nama,
  'deskripsi': _deskripsi,
  'kategori': 3,
  'kategori_nama': 'Elektronik',
  'lokasi': 17,
  'lokasi_label': 'Kos Kukusan',
  'jenis_penawaran': 'sewa',
  'status_penawaran': 'aktif',
  'tarif_per_hari': 12500,
  'foto_utama': '/media/barang/kamera.png',
  'bisa_edit': true,
  'bisa_hapus': false,
};
const _writeFields = {
  'nama_barang': _nama,
  'deskripsi': _deskripsi,
  'kategori': '3',
  'jenis_penawaran': 'sewa',
  'tarif_per_hari': '12500',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => mockStoredSession());

  test(
    'loads the owner list, detail, and category arrays with a session',
    () async {
      final paths = <String>[];
      final api = _api((request) async {
        expect(request.method, 'GET');
        expect(request.headers['cookie'], contains('sessionid=abc'));
        paths.add(request.url.path);
        return switch (request.url.path) {
          _collection => _json([_barang], 200),
          _detail => _json({..._barang, 'bisa_edit': false}, 200),
          _choices => _json([
            {'id': 3, 'nama': 'Elektronik'},
          ], 200),
          _ => throw StateError('Unexpected route: ${request.url.path}'),
        };
      });

      final item = (await api.list()).single;
      expect(item.id, 42);
      expect(item.nama, _nama);
      expect(item.deskripsi, _deskripsi);
      expect(item.kategori, 3);
      expect(item.kategoriNama, 'Elektronik');
      expect(item.lokasi, 17);
      expect(item.lokasiLabel, 'Kos Kukusan');
      expect(item.jenis, 'sewa');
      expect(item.status, 'aktif');
      expect(item.tarifPerHari, 12500);
      expect(item.tarifLabel, 'Rp 12.500/hari');
      expect(item.foto, Uri.parse('$_baseUrl/media/barang/kamera.png'));
      expect(item.bisaEdit, isTrue);
      expect(item.bisaHapus, isFalse);
      expect((await api.detail(42)).bisaEdit, isFalse);

      final category = (await api.categories()).single;
      expect(category.id, 3);
      expect(category.nama, 'Elektronik');
      expect(paths, [_collection, _detail, _choices]);
    },
  );

  test('preserves same-origin absolute photo URLs and accepts null', () {
    final base = Uri.parse(_baseUrl);
    const absolute = '$_baseUrl/media/kamera%20lama.png?size=large';
    final withPhoto = Barang.fromJson({
      ..._barang,
      'foto_utama': absolute,
    }, base);
    final free = Barang.fromJson({
      ..._barang,
      'foto_utama': null,
      'jenis_penawaran': 'gratis',
      'tarif_per_hari': 0,
    }, base);

    expect(withPhoto.foto, Uri.parse(absolute));
    expect(free.foto, isNull);
    expect(free.tarifLabel, 'Gratis');
  });

  test(
    'POST sends exact UTF-8 fields and a typed photo in multipart',
    () async {
      final bytes = Uint8List.fromList([
        0x89,
        0x50,
        0x4e,
        0x47,
        0x0d,
        0x0a,
        0xff,
      ]);
      const filename = 'kamera lama.png';
      final api = _api((request) async {
        _expectWrite(request, 'POST', _collection);
        final parts = _multipartParts(request);
        final photo = parts.remove('foto_utama');
        expect(photo, isNotNull);
        expect(photo!.headers, contains('filename="$filename"'));
        expect(
          photo.headers.toLowerCase(),
          contains('content-type: image/png'),
        );
        expect(photo.bytes, orderedEquals(bytes));
        expect(_textFields(parts), {..._writeFields, 'pickup_location': '17'});
        return _json(_barang, 201);
      });

      final created = await _save(
        api,
        pickupLocation: 17,
        foto: _MemoryPhoto(filename, bytes),
      );
      expect(created.id, 42);
    },
  );

  test('PATCH omits the photo and pickup location when keeping them', () async {
    final api = _api((request) async {
      _expectWrite(request, 'PATCH', _detail);
      expect(_textFields(_multipartParts(request)), {
        ..._writeFields,
        'status_penawaran': 'nonaktif',
      });
      return _json({..._barang, 'status_penawaran': 'nonaktif'}, 200);
    });

    final updated = await _save(api, id: 42, status: 'nonaktif');
    expect(updated.status, 'nonaktif');
    expect(updated.foto, Uri.parse('$_baseUrl/media/barang/kamera.png'));
  });

  test('DELETE authenticates and accepts an empty 204 response', () async {
    final api = _api((request) async {
      _expectWrite(request, 'DELETE', _detail);
      return http.Response('', 204);
    });

    await api.delete(42);
  });

  test('400 exposes Django field error lists as readable strings', () async {
    const detail = 'Periksa kembali data barang.';
    const errors = {
      'nama_barang': ['Nama tidak valid.', 'Nama terlalu panjang.'],
      'pickup_location': ['Pilih lokasi penjemputan.'],
      '__all__': ['Data barang tidak valid.'],
    };
    final api = _api(
      (_) async => _json({'detail': detail, 'errors': errors}, 400),
    );

    await expectLater(
      _save(api),
      throwsA(
        _error(400, detail: detail).having(
          (error) => error.errors,
          'field errors',
          {
            'nama_barang': allOf(
              contains('Nama tidak valid.'),
              contains('Nama terlalu panjang.'),
            ),
            'pickup_location': 'Pilih lokasi penjemputan.',
            '__all__': 'Data barang tidak valid.',
          },
        ),
      ),
    );
  });

  for (final (method, code, detail) in const [
    (
      'PATCH',
      'barang_terkunci',
      'Barang memiliki pesanan yang sudah dikonfirmasi.',
    ),
    (
      'DELETE',
      'ada_riwayat_pesanan',
      'Barang sudah memiliki draft atau riwayat pesanan.',
    ),
  ]) {
    test('$method preserves the 409 conflict detail', () async {
      final api = _api((request) async {
        _expectWrite(request, method, _detail);
        return _json({'code': code, 'detail': detail}, 409);
      });

      await expectLater(
        method == 'PATCH' ? _save(api, id: 42) : api.delete(42),
        throwsA(_error(409, detail: detail)),
      );
    });
  }

  test('does not follow a redirect or parse its HTML as barang data', () async {
    final api = _api((request) async {
      expect(request.followRedirects, isFalse);
      return http.Response(
        '<html>Redirecting</html>',
        302,
        headers: {'location': '/akun/login/', 'content-type': 'text/html'},
      );
    });

    await expectLater(api.list(), throwsA(_error(302)));
  });

  test('distinguishes an unauthenticated 403 from a CSRF failure', () async {
    final unauthenticated = _api(
      (_) async => _json({
        'detail': 'Authentication credentials were not provided.',
      }, 403),
    );
    final invalidCsrf = _api(
      (_) async => _json({'detail': 'CSRF Failed: CSRF token incorrect.'}, 403),
    );

    await expectLater(
      unauthenticated.list(),
      throwsA(_error(403, sessionExpired: true)),
    );
    await expectLater(_save(invalidCsrf), throwsA(_error(403)));
  });
}

BarangApi _api(Future<http.Response> Function(http.Request) handler) {
  final api = BarangApi(
    FakeCookieRequest(),
    baseUrl: _baseUrl,
    client: MockClient(handler),
  );
  addTearDown(api.close);
  return api;
}

Future<Barang> _save(
  BarangApi api, {
  int? id,
  String? status,
  int? pickupLocation,
  PlatformFile? foto,
}) => api.save(
  id: id,
  nama: _nama,
  deskripsi: _deskripsi,
  kategori: 3,
  jenis: 'sewa',
  tarifPerHari: 12500,
  status: status,
  pickupLocation: pickupLocation,
  foto: foto,
);

http.Response _json(Object data, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

TypeMatcher<BarangApiException> _error(
  int status, {
  String? detail,
  bool sessionExpired = false,
}) {
  final error = isA<BarangApiException>()
      .having((e) => e.statusCode, 'status code', status)
      .having((e) => e.sessionExpired, 'session expired', sessionExpired);
  return detail == null
      ? error
      : error.having((e) => e.message, 'message', detail);
}

void _expectWrite(http.Request request, String method, String path) {
  expect(request.method, method);
  expect(request.url, Uri.parse('$_baseUrl$path'));
  expect(
    request.headers['cookie'],
    allOf(contains('sessionid=abc'), contains('csrftoken=stored-token')),
  );
  expect(request.headers['X-CSRFToken'], 'stored-token');
  expect(request.headers['Origin'], _baseUrl);
}

final class _MemoryPhoto extends PlatformFile {
  _MemoryPhoto(this.name, this._bytes);

  @override
  final String name;
  final Uint8List _bytes;

  @override
  Uri get uri => Uri.dataFromBytes(_bytes, mimeType: 'image/png');

  @override
  Never get xFile => throw UnsupportedError('Use the in-memory file readers');

  @override
  int lengthSync() => _bytes.length;

  @override
  Future<int> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

typedef _Part = ({String headers, List<int> bytes});

// Latin-1 keeps every byte intact while splitting the wire body on its boundary.
Map<String, _Part> _multipartParts(http.Request request) {
  final contentType = request.headers['content-type'] ?? '';
  expect(contentType, startsWith('multipart/form-data;'));
  final boundary = RegExp(r'boundary="?([^";]+)').firstMatch(contentType);
  expect(boundary, isNotNull);
  final delimiter = '--${boundary!.group(1)}';
  final sections = latin1.decode(request.bodyBytes).split(delimiter);
  expect(sections.first, isEmpty);
  expect(sections.last.trim(), '--');

  final parts = <String, _Part>{};
  for (final section in sections.skip(1).take(sections.length - 2)) {
    final separator = section.indexOf('\r\n\r\n');
    final headers = section.substring(2, separator);
    final name = RegExp(r'; name="([^"]+)"').firstMatch(headers)!.group(1)!;
    expect(parts, isNot(contains(name)), reason: 'Duplicate multipart field');
    parts[name] = (
      headers: headers,
      bytes: latin1.encode(
        section.substring(separator + 4, section.length - 2),
      ),
    );
  }
  return parts;
}

Map<String, String> _textFields(Map<String, _Part> parts) =>
    parts.map((name, part) => MapEntry(name, utf8.decode(part.bytes)));
