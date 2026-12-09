import 'dart:convert';

import 'package:latlong2/latlong.dart';

Uri? catalogPhotoUri(Object? value, Uri origin) {
  if (value is! String || value.trim().isEmpty) return null;
  final ref = Uri.tryParse(value.trim());
  if (ref == null) return null;
  final uri = origin.resolveUri(ref);
  if ((uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.userInfo.isNotEmpty ||
      uri.host.isEmpty ||
      uri.origin != origin.origin) {
    return null;
  }
  return uri;
}

enum CatalogPriceType {
  gratis('gratis', 'Gratis'),
  sewa('sewa', 'Sewa');

  const CatalogPriceType(this.value, this.label);

  final String value;
  final String label;
}

enum CatalogSort {
  terbaru('terbaru', 'Terbaru'),
  namaAsc('nama_asc', 'Nama A–Z'),
  namaDesc('nama_desc', 'Nama Z–A'),
  hargaAsc('harga_asc', 'Harga terendah'),
  hargaDesc('harga_desc', 'Harga tertinggi'),
  seringDipinjam('sering_dipinjam', 'Sering dipinjam');

  const CatalogSort(this.value, this.label);

  final String value;
  final String label;
}

final class CatalogFilter {
  const CatalogFilter({
    this.query = '',
    this.categoryId,
    this.priceType,
    this.minPrice,
    this.maxPrice,
    this.sort = CatalogSort.terbaru,
  });

  final String query;
  final int? categoryId;
  final CatalogPriceType? priceType;
  final int? minPrice;
  final int? maxPrice;
  final CatalogSort sort;

  bool get isActive => _values != const CatalogFilter()._values;

  (String, int?, CatalogPriceType?, int?, int?, CatalogSort) get _values =>
      (query.trim(), categoryId, priceType, minPrice, maxPrice, sort);

  @override
  bool operator ==(Object other) =>
      other is CatalogFilter && _values == other._values;

  @override
  int get hashCode => _values.hashCode;
}

final class CatalogCategory {
  const CatalogCategory({required this.id, required this.nama});

  final int id;
  final String nama;
}

enum CatalogAvailability {
  tersedia('Tersedia'),
  sedangDipinjam('Sedang dipinjam');

  const CatalogAvailability(this.label);
  final String label;
}

class CatalogOwnerSummary {
  const CatalogOwnerSummary._({
    this.nama,
    this.foto,
    this.rating,
    this.jumlahUlasan,
  });

  final String? nama;
  final Uri? foto;
  final double? rating;
  final int? jumlahUlasan;

  static CatalogOwnerSummary? fromJson(Object? value, Uri origin) {
    if (value is! Map<String, dynamic>) return null;
    return CatalogOwnerSummary._(
      nama: _nonBlank(value['nama']),
      foto: _ownerPhotoUri(value['foto_url'], origin),
      rating: switch (value['rating']) {
        final num rating when rating.isFinite && rating >= 1 && rating <= 5 =>
          rating.toDouble(),
        _ => null,
      },
      jumlahUlasan: switch (value['jumlah_ulasan']) {
        final int count when count >= 0 => count,
        _ => null,
      },
    );
  }
}

Uri? _ownerPhotoUri(Object? value, Uri origin) {
  if (value is! String ||
      !value.startsWith('/') ||
      value.length < 2 ||
      value.contains('?') ||
      value.contains('#')) {
    return null;
  }
  final String decoded;
  try {
    decoded = Uri.decodeComponent(value);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
  if (decoded.startsWith('//') ||
      decoded.contains('\\') ||
      decoded.codeUnits.any((unit) => unit < 32 || unit == 127) ||
      decoded.split('/').any((part) => part == '.' || part == '..')) {
    return null;
  }
  return catalogPhotoUri(value, origin);
}

class CatalogPickupMap {
  const CatalogPickupMap._({
    this.label,
    required this.point,
    required this.isApproximate,
  });

  static final _scriptPattern = RegExp(
    r'''<script\b[^>]*\bid=["']pickup-detail-data["'][^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  );
  static final _orderScriptPattern = RegExp(
    r'''<script\b[^>]*\bid=["']order-pickup-data["'][^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  );

  final String? label;
  final LatLng point;
  final bool isApproximate;

  static CatalogPickupMap? fromJson(
    Object? value, {
    bool defaultApproximate = true,
  }) {
    if (value is! Map<String, dynamic>) return null;
    final lat = value['latitude'];
    final lng = value['longitude'];
    if (lat is! num || lng is! num || !lat.isFinite || !lng.isFinite) {
      return null;
    }
    final latitude = lat.toDouble();
    final longitude = lng.toDouble();
    if (latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }
    final approx = value['is_approximate'] ?? value['isApproximate'];
    return CatalogPickupMap._(
      label: _nonBlank(value['label']),
      point: LatLng(latitude, longitude),
      isApproximate: approx is bool ? approx : defaultApproximate,
    );
  }

  static CatalogPickupMap? fromDetailHtml(String html) {
    final match = _scriptPattern.firstMatch(html);
    if (match == null) return null;
    final raw = match.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      return fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  static CatalogPickupMap? fromOrderHtml(String html) {
    final match = _orderScriptPattern.firstMatch(html);
    if (match == null) return null;
    final raw = match.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      return fromJson(jsonDecode(raw), defaultApproximate: false);
    } on FormatException {
      return null;
    }
  }
}

String? _nonBlank(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

class CatalogItem {
  CatalogItem.fromJson(
    Map<String, dynamic> data,
    Uri origin, {
    bool detail = false,
  }) : id = data['id'] as int,
       nama = data['nama'] as String,
       ringkasan = data['deskripsi_ringkas'] as String,
       deskripsi = detail ? data['deskripsi'] as String : null,
       kategoriId = data['kategori']['id'] as int,
       kategoriNama = data['kategori']['nama'] as String,
       jenisPenawaran = data['jenis_penawaran'] as String,
       tarifPerHari = data['tarif_per_hari'] as num,
       areaPenjemputan = switch (data['area_penjemputan']) {
         final String area when area.trim().isNotEmpty => area.trim(),
         _ => null,
       },
       pemilikNamaSingkat = detail
           ? null
           : _nonBlank(data['pemilik_nama_singkat']),
       pemilikNama = detail ? _nonBlank(data['pemilik_nama']) : null,
       pemilik = detail
           ? CatalogOwnerSummary.fromJson(data['pemilik'], origin)
           : null,
       lokasiPeta = detail
           ? CatalogPickupMap.fromJson(data['lokasi_peta'])
           : null,
       foto = catalogPhotoUri(data['foto_url'], origin),
       ketersediaan = switch (data['ketersediaan']) {
         'tersedia' => CatalogAvailability.tersedia,
         'sedang_dipinjam' => CatalogAvailability.sedangDipinjam,
         _ => throw const FormatException('ketersediaan'),
       };

  final int id;
  final String nama;
  final String ringkasan;
  final String? deskripsi;
  final int kategoriId;
  final String kategoriNama;
  final String jenisPenawaran;
  final num tarifPerHari;
  final String? areaPenjemputan;
  final String? pemilikNamaSingkat;
  final String? pemilikNama;
  final CatalogOwnerSummary? pemilik;
  final CatalogPickupMap? lokasiPeta;
  final Uri? foto;
  final CatalogAvailability ketersediaan;

  String? get namaPemilikPublik => pemilik?.nama ?? pemilikNama;

  String get areaLabel => areaPenjemputan ?? 'Area belum tersedia';

  String get jenisLabel => jenisPenawaran == 'gratis' ? 'Pinjam' : 'Sewa';

  String get loginLabel =>
      jenisPenawaran == 'gratis' ? 'Masuk untuk pinjam' : 'Masuk untuk sewa';

  String get tarifLabel {
    if (jenisPenawaran == 'gratis') return 'Gratis';
    final parts = tarifPerHari.toString().split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final decimal = parts.length == 2
        ? parts.last.replaceFirst(RegExp(r'0+$'), '')
        : '';
    return 'Rp $whole${decimal.isEmpty ? '' : ',$decimal'}/hari';
  }
}

class CatalogPage {
  const CatalogPage({
    required this.count,
    required this.next,
    required this.previous,
    required this.results,
  });

  final int count;
  final int? next;
  final int? previous;
  final List<CatalogItem> results;
}
