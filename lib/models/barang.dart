class Barang {
  const Barang({
    required this.id,
    required this.kategori,
    required this.lokasi,
    required this.tarifPerHari,
    required this.nama,
    required this.deskripsi,
    required this.jenis,
    required this.status,
    required this.kategoriNama,
    required this.lokasiLabel,
    this.foto,
    this.bisaEdit = false,
    this.bisaHapus = false,
  });

  factory Barang.fromJson(Map<String, dynamic> json, Uri baseUrl) => Barang(
    id: json['id'] as int,
    kategori: json['kategori'] as int,
    lokasi: json['lokasi'] as int,
    tarifPerHari: json['tarif_per_hari'] as int,
    nama: json['nama_barang'] as String,
    deskripsi: json['deskripsi'] as String,
    jenis: json['jenis_penawaran'] as String,
    status: json['status_penawaran'] as String,
    kategoriNama: _label(
      json['kategori_nama'],
      "Kategori #${json['kategori']}",
    ),
    lokasiLabel: _label(json['lokasi_label'], "Lokasi #${json['lokasi']}"),
    foto: _photoFromJson(json['foto_utama'], baseUrl),
    bisaEdit: json['bisa_edit'] == true,
    bisaHapus: json['bisa_hapus'] == true,
  );

  final int id, kategori, lokasi, tarifPerHari;
  final String nama, deskripsi, jenis, status, kategoriNama, lokasiLabel;
  final Uri? foto;
  final bool bisaEdit, bisaHapus;

  String get tarifLabel {
    if (jenis == 'gratis') return 'Gratis';
    if (jenis != 'sewa') return 'Tarif tidak diketahui';
    final grouped = tarifPerHari.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'Rp $grouped/hari';
  }

  static String _label(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value : fallback;

  static Uri? _photoFromJson(Object? value, Uri baseUrl) {
    if (value is! String || value.trim().isEmpty) return null;
    final reference = Uri.tryParse(value.trim());
    if (reference == null) return null;
    final uri = baseUrl.resolveUri(reference);
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.scheme != baseUrl.scheme ||
        uri.host.isEmpty ||
        uri.host != baseUrl.host ||
        uri.port != baseUrl.port ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }
}

class BarangCategory {
  const BarangCategory({required this.id, required this.nama});

  final int id;
  final String nama;
}
