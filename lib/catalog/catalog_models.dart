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
       pemilikNama = detail && data['pemilik_nama'] is String
           ? (data['pemilik_nama'] as String).trim()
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
  final String? pemilikNama;

  String get pemilikLabel =>
      (pemilikNama ?? '').isEmpty ? 'Pemilik barang' : pemilikNama!;
  final Uri? foto;
  final CatalogAvailability ketersediaan;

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
