import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/models/barang.dart';
import 'package:pinjemin_mobile/screens/barang/daftar_barang_page.dart';
import 'package:pinjemin_mobile/screens/barang/tambah_barang_page.dart';
import 'package:pinjemin_mobile/screens/lokasi/location_map.dart';
import 'package:pinjemin_mobile/services/barang_api.dart';
import 'package:pinjemin_mobile/services/location_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

const _item = {
  'id': 7,
  'nama_barang': 'Kamera film',
  'deskripsi': 'Kondisi baik.',
  'jenis_penawaran': 'sewa',
  'tarif_per_hari': 25000,
  'status_penawaran': 'aktif',
  'kategori': 4,
  'kategori_nama': 'Elektronik',
  'lokasi': 2,
  'lokasi_label': 'Pocin',
  'bisa_edit': true,
  'bisa_hapus': true,
};

http.Response _json(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => mockStoredSession());

  Future<void> openInventory(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) respond,
  ) async {
    final session = FakeCookieRequest();
    final client = MockClient(respond);
    addTearDown(client.close);
    await tester.pumpWidget(
      wrapWithApp(
        DaftarBarangPage(api: BarangApi(session, client: client)),
        request: session,
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );
  }

  testWidgets(
    'inventory handles loading, service error, retry and empty data',
    (tester) async {
      final pending = Completer<http.Response>();
      var reads = 0;
      await openInventory(tester, (_) async {
        return ++reads == 1 ? pending.future : _json([]);
      });
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(_json({'detail': 'Layanan gagal.'}, 500));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada barang'), findsNothing);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada barang'), findsOneWidget);
      expect(reads, 2);
    },
  );

  testWidgets('detail back and delete cancel do not refresh inventory', (
    tester,
  ) async {
    var reads = 0;
    var deletes = 0;
    await openInventory(tester, (request) async {
      if (request.method == 'DELETE') {
        deletes++;
        return http.Response('', 204);
      }
      if (request.url.path == '/barang/api/7/') return _json(_item);
      reads++;
      return _json([_item]);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kamera film'));
    await tester.pumpAndSettle();
    expect(find.text('Detail Barang'), findsOneWidget);
    expect(find.text('Kondisi baik.'), findsOneWidget);
    await tester.ensureVisible(find.text('Hapus Barang'));
    await tester.tap(find.text('Hapus Barang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Kamera film'), findsOneWidget);
    expect(deletes, 0);
    expect(reads, 1);
  });

  testWidgets('confirmed deletion reloads the inventory once', (tester) async {
    var reads = 0;
    var deleted = false;
    await openInventory(tester, (request) async {
      if (request.method == 'DELETE') {
        expect(request.url.path, '/barang/api/7/');
        expect(deleted, isFalse);
        deleted = true;
        return http.Response('', 204);
      }
      if (request.url.path == '/barang/api/7/') return _json(_item);
      reads++;
      return _json(deleted ? [] : [_item]);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kamera film'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hapus Barang'));
    await tester.tap(find.text('Hapus Barang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada barang'), findsOneWidget);
    expect(reads, 2);
  });

  Future<void> openForm(
    WidgetTester tester,
    List<http.Request> writes, {
    Barang? barang,
    Map<String, Object>? savedResponse,
    ValueChanged<Barang?>? onResult,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final session = FakeCookieRequest();
    final client = MockClient((request) async {
      if (request.method != 'GET') {
        writes.add(request);
        return savedResponse == null
            ? _json({'detail': 'Unexpected save'}, 500)
            : _json(savedResponse);
      }
      return switch (request.url.path) {
        '/barang/api/pilihan/' => _json([
          {'id': 4, 'nama': 'Elektronik'},
        ]),
        '/api/lokasi-penjemputan/' => _json([
          {
            'id': 5,
            'label': 'Stasiun UI',
            'address': 'Depok',
            'latitude': -6.36,
            'longitude': 106.83,
          },
        ]),
        _ => _json({'detail': 'Unexpected request'}, 404),
      };
    });
    addTearDown(client.close);
    final barangApi = BarangApi(session, client: client);
    final locationApi = LocationApi(session, client: client);
    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await Navigator.of(context).push<Barang>(
                  MaterialPageRoute(
                    builder: (_) => TambahBarangPage(
                      barang: barang,
                      api: barangApi,
                      locationApi: locationApi,
                    ),
                  ),
                );
                onResult?.call(result);
              },
              child: const Text('Buka formulir'),
            ),
          ),
        ),
        request: session,
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );
    await tester.tap(find.text('Buka formulir'));
    await tester.pumpAndSettle();
  }

  Finder textField(String label) => find.widgetWithText(TextFormField, label);

  Future<void> selectOption(
    WidgetTester tester,
    String label,
    String option,
  ) async {
    await tester.tap(find.widgetWithText(DropdownButtonFormField<int>, label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'create validates required fields and blocks saving without a photo',
    (tester) async {
      final writes = <http.Request>[];
      await openForm(tester, writes);
      final save = find.text('Simpan barang');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Isi nama barang.'), findsOneWidget);
      expect(find.text('Pilih kategori barang.'), findsOneWidget);
      expect(find.text('Pilih lokasi penjemputan.'), findsOneWidget);
      expect(writes, isEmpty);

      await tester.enterText(textField('Nama barang'), 'Kamera film');
      await tester.enterText(textField('Deskripsi'), 'Kondisi baik.');
      await tester.enterText(textField('Tarif sewa per hari (Rp)'), '25000');
      await selectOption(tester, 'Kategori', 'Elektronik');
      await selectOption(tester, 'Lokasi penjemputan', 'Stasiun UI');
      expect(find.byType(LocationMap), findsOneWidget);
      expect(find.text('Depok'), findsOneWidget);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Isi nama barang.'), findsNothing);
      expect(find.text('Pilih kategori barang.'), findsNothing);
      expect(find.text('Pilih lokasi penjemputan.'), findsNothing);
      expect(find.text('Pilih foto utama barang.'), findsOneWidget);
      expect(writes, isEmpty);
      expect(find.byType(TambahBarangPage), findsOneWidget);
    },
  );

  testWidgets('edit keeps the photo and location and returns the saved item', (
    tester,
  ) async {
    final writes = <http.Request>[];
    final existing = {..._item, 'foto_utama': '/media/kamera.jpg'};
    final barang = Barang.fromJson(existing, Uri.parse(api('/')));
    Barang? result;
    await openForm(
      tester,
      writes,
      barang: barang,
      savedResponse: {...existing, 'nama_barang': 'Kamera analog'},
      onResult: (value) => result = value,
    );
    expect(find.text('Lokasi saat ini: Pocin'), findsOneWidget);
    expect(find.text('Pertahankan lokasi saat ini'), findsOneWidget);
    expect(find.text('Ganti foto'), findsOneWidget);
    await tester.enterText(textField('Nama barang'), 'Kamera analog');
    await tester.tap(find.text('Simpan barang'));
    await tester.pumpAndSettle();

    final request = writes.single;
    expect(request.method, 'PATCH');
    expect(request.url.path, '/barang/api/7/');
    expect(request.headers['content-type'], startsWith('multipart/form-data;'));
    expect(
      request.body,
      contains('name="nama_barang"\r\n\r\nKamera analog\r\n'),
    );
    expect(request.body, isNot(contains('name="pickup_location"')));
    expect(request.body, isNot(contains('name="foto_utama"')));
    expect(find.text('Buka formulir'), findsOneWidget);
    expect(result?.id, barang.id);
    expect(result?.nama, 'Kamera analog');
    expect(result?.lokasi, barang.lokasi);
    expect(result?.foto, barang.foto);
  });

  testWidgets('adding a new location auto-selects it and shows map preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final savedLocations = [
      {
        'id': 5,
        'label': 'Stasiun UI',
        'address': 'Depok',
        'latitude': -6.36,
        'longitude': 106.83,
      },
    ];
    final session = FakeCookieRequest();
    final client = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path == '/api/lokasi-penjemputan/') {
        final created = {
          'id': 99,
          'label': 'Perpusat UI',
          'address': 'Kampus UI Depok',
          'latitude': -6.3621,
          'longitude': 106.8279,
        };
        savedLocations.add(created);
        return _json(created, 201);
      }
      return switch (request.url.path) {
        '/barang/api/pilihan/' => _json([
          {'id': 4, 'nama': 'Elektronik'},
        ]),
        '/api/lokasi-penjemputan/' => _json(savedLocations),
        _ => _json({'detail': 'Unexpected'}, 404),
      };
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      wrapWithApp(
        TambahBarangPage(
          api: BarangApi(session, client: client),
          locationApi: LocationApi(session, client: client),
        ),
        request: session,
        session: SessionProvider()..setProfile(sampleProfile()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tambah lokasi baru'));
    await tester.tap(find.text('Tambah lokasi baru'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Label lokasi'),
      'Perpusat UI',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat penjemputan'),
      'Kampus UI Depok',
    );
    await tester.tap(find.byType(LocationMap));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan lokasi'));
    await tester.tap(find.text('Simpan lokasi'));
    await tester.pumpAndSettle();

    // Auto-selected in dropdown and map preview rendered immediately.
    expect(find.byType(TambahBarangPage), findsOneWidget);
    expect(find.text('Perpusat UI'), findsWidgets);
    expect(find.text('Kampus UI Depok'), findsOneWidget);
    expect(find.byType(LocationMap), findsOneWidget);
  });
}
