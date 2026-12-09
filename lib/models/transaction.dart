class TransactionReview {
  const TransactionReview({
    required this.rating,
    required this.komentar,
    this.createdAt,
  });

  static TransactionReview? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final rawRating = value['rating'];
    final rating = rawRating is num ? rawRating.toInt() : null;
    final komentar = _stringOrNull(value['komentar'] ?? value['comment']);
    if (rating == null || rating < 1 || rating > 5 || komentar == null) {
      return null;
    }
    return TransactionReview(
      rating: rating,
      komentar: komentar,
      createdAt: _dateTimeOrNull(value['created_at']),
    );
  }

  final int rating;
  final String komentar;
  final DateTime? createdAt;
}

class RentalTransaction {
  const RentalTransaction({
    required this.id,
    required this.itemName,
    required this.status,
    this.paymentStatus,
    this.createdAt,
    this.startDate,
    this.endDate,
    this.total,
    this.pickupLocation,
    this.whatsappUrl,
    this.review,
    this.partnerName,
    this.role,
    this.stage,
    this.days,
    this.dailyRate,
    this.paymentDeadline,
    this.receivedAt,
    this.cancellationReason,
    this.refundStatus,
    this.warning,
    this.actions = const {},
  });

  factory RentalTransaction.fromJson(Map<String, dynamic> json) {
    final item = _asMap(_first(json, ['item', 'barang', 'product']));
    final owner = _asMap(_first(json, ['owner', 'pemilik']));
    final renter = _asMap(_first(json, ['renter', 'peminjam']));
    final partner =
        _first(json, ['partner_name', 'nama_lawan_transaksi']) ??
        item?['owner_name'] ??
        owner?['name'] ??
        renter?['name'];

    return RentalTransaction(
      id: '${_first(json, ['id', 'order_id', 'kode_pesanan']) ?? '-'}',
      itemName:
          '${_first(json, ['item_name', 'barang_nama', 'nama_barang', 'title', 'name']) ?? item?['name'] ?? item?['nama'] ?? 'Barang Pinjemin'}',
      status:
          '${_first(json, ['status', 'order_status', 'status_pesanan']) ?? 'menunggu'}',
      paymentStatus: _stringOrNull(
        _first(json, [
          'payment_status',
          'status_pembayaran',
          'pembayaran_status',
        ]),
      ),
      createdAt: _dateTimeOrNull(
        _first(json, ['created_at', 'tanggal_pesan', 'ordered_at']),
      ),
      startDate: _dateTimeOrNull(
        _first(json, [
          'mulai',
          'start_date',
          'tanggal_mulai',
          'tanggal_pinjam',
        ]),
      ),
      endDate: _dateTimeOrNull(
        _first(json, [
          'selesai',
          'end_date',
          'tanggal_selesai',
          'tanggal_kembali',
        ]),
      ),
      total: _numberOrNull(
        _first(json, ['total', 'total_price', 'total_harga', 'biaya_total']),
      ),
      pickupLocation: _stringOrNull(
        _first(json, [
              'pickup_location',
              'pickup_name',
              'lokasi_penjemputan',
            ]) ??
            _asMap(json['pickup'])?['label'],
      ),
      whatsappUrl: parseWhatsAppUri(
        _first(json, ['whatsapp_url', 'wa_link', 'whatsapp_link']),
      ),
      review: TransactionReview.fromJson(_first(json, ['review', 'ulasan'])),
      partnerName: partner == null ? null : '$partner',
      role: _stringOrNull(json['role']),
      stage: _stringOrNull(json['stage']),
      days: _numberOrNull(json['durasi'])?.toInt(),
      dailyRate: _numberOrNull(json['tarif_per_hari']),
      paymentDeadline: _dateTimeOrNull(json['batas_bayar']),
      receivedAt: _dateTimeOrNull(json['diterima_at']),
      cancellationReason: _stringOrNull(json['alasan_pembatalan']),
      refundStatus: _stringOrNull(json['refund_status']),
      warning: _stringOrNull(json['warning']),
      actions: switch (json['actions']) {
        List<dynamic> values => values.whereType<String>().toSet(),
        _ => const {},
      },
    );
  }

  final String id;
  final String itemName;
  final String status;
  final String? paymentStatus;
  final DateTime? createdAt;
  final DateTime? startDate;
  final DateTime? endDate;
  final num? total;
  final String? pickupLocation;
  final Uri? whatsappUrl;
  final TransactionReview? review;
  final String? partnerName;
  final String? role;
  final String? stage;
  final int? days;
  final num? dailyRate;
  final DateTime? paymentDeadline;
  final DateTime? receivedAt;
  final String? cancellationReason;
  final String? refundStatus;
  final String? warning;
  final Set<String> actions;

  String get normalizedStatus => _normalize(status);

  String get statusLabel =>
      stage ??
      switch (normalizedStatus) {
        'pending' || 'waiting' => 'Menunggu',
        'approved' => 'Disetujui',
        'active' => 'Berlangsung',
        'completed' => 'Selesai',
        'cancelled' => 'Dibatalkan',
        'rejected' => 'Ditolak',
        _ => status.isEmpty ? 'Menunggu' : status,
      };

  bool get isOngoing => const {
    'pending',
    'waiting',
    'approved',
    'active',
  }.contains(normalizedStatus);
  bool get isCompleted => normalizedStatus == 'completed';
  bool get isCancelled =>
      const {'cancelled', 'rejected'}.contains(normalizedStatus);
}

Object? _first(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value != null && value != '') return value;
  }
  return null;
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map<String, dynamic> ? value : null;

String? _stringOrNull(Object? value) =>
    value == null || value.toString().trim().isEmpty ? null : value.toString();

DateTime? _dateTimeOrNull(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

num? _numberOrNull(Object? value) {
  if (value is num) return value;
  if (value is String) {
    final normalized = value
        .replaceAll(RegExp(r'[^0-9,.-]'), '')
        .replaceAll(',', '.');
    return num.tryParse(normalized);
  }
  return null;
}

String _normalize(String value) {
  final status = value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  return switch (status) {
    'menunggu' ||
    'pending' ||
    'requested' ||
    'menunggu_pembayaran' => 'pending',
    'waiting' || 'menunggu_persetujuan' => 'waiting',
    'dikonfirmasi' ||
    'disetujui' ||
    'approved' ||
    'accepted' ||
    'confirmed' => 'approved',
    'berlangsung' || 'active' || 'ongoing' || 'dipinjam' => 'active',
    'selesai' || 'completed' || 'returned' => 'completed',
    'dibatalkan' || 'cancelled' || 'canceled' => 'cancelled',
    'ditolak' || 'rejected' => 'rejected',
    _ => status,
  };
}

Uri? parseWhatsAppUri(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim().replaceAll('&amp;', '&');
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.toLowerCase() != 'wa.me' ||
      uri.userInfo.isNotEmpty ||
      uri.pathSegments.isEmpty) {
    return null;
  }
  return uri;
}

final _waHrefPattern = RegExp(
  r'''href=["'](https://wa\.me/[^"'\s]+)["']''',
  caseSensitive: false,
);

Uri? extractWhatsAppUriFromHtml(String html) {
  final match = _waHrefPattern.firstMatch(html);
  if (match == null) return null;
  return parseWhatsAppUri(match.group(1));
}

final _reviewScorePattern = RegExp(
  r'''class=["']tr-review-score["'][^>]*>\s*\((\d)/5\)''',
  caseSensitive: false,
);
final _reviewTextPattern = RegExp(
  r'''class=["']tr-review-text["'][^>]*>([\s\S]*?)</p>''',
  caseSensitive: false,
);

TransactionReview? extractReviewFromHtml(String html) {
  final scoreMatch = _reviewScorePattern.firstMatch(html);
  final textMatch = _reviewTextPattern.firstMatch(html);
  if (scoreMatch == null || textMatch == null) return null;
  final rating = int.tryParse(scoreMatch.group(1) ?? '');
  if (rating == null || rating < 1 || rating > 5) return null;
  var comment = (textMatch.group(1) ?? '')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
  if (comment.startsWith('"') && comment.endsWith('"') && comment.length >= 2) {
    comment = comment.substring(1, comment.length - 1).trim();
  }
  if (comment.isEmpty) return null;
  return TransactionReview(rating: rating, komentar: comment);
}
