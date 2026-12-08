import 'dart:convert';

import 'package:http/http.dart' as http;

const origin = 'https://catalog.example';
const catalogPath = '/barang/api/katalog/';

Map<String, Object?> row(int id) => {
  'id': id,
  'nama': 'Barang $id',
  'kategori': {'id': 3, 'nama': 'Alat'},
  'deskripsi_ringkas': 'Ringkasan',
  'jenis_penawaran': 'sewa',
  'tarif_per_hari': 10500.5,
  'foto_url': null,
  'ketersediaan': 'tersedia',
};

http.Response page(
  List<int> ids, {
  String? next,
  String? previous,
  int? count,
  Map<int, Map<String, Object?>> overrides = const {},
}) => http.Response(
  jsonEncode({
    'count': count ?? ids.length,
    'next': next,
    'previous': previous,
    'results': ids.map((id) => {...row(id), ...?overrides[id]}).toList(),
  }),
  200,
);

http.Response detail(int id, {Map<String, Object?> overrides = const {}}) =>
    http.Response(
      jsonEncode({
        ...row(id),
        'deskripsi': 'Deskripsi barang $id',
        ...overrides,
      }),
      200,
    );
