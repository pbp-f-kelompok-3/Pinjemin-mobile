// Generated with quicktype from the /akun/api/me/ response, then trimmed by hand.
import 'dart:convert';

Profile profileFromJson(String str) => Profile.fromJson(json.decode(str));

String profileToJson(Profile data) => json.encode(data.toJson());

class Profile {
  Profile({
    required this.id,
    required this.username,
    required this.npm,
    required this.fullName,
    required this.kodeOrg,
    required this.angkatan,
    required this.phone,
    required this.bio,
    required this.location,
    required this.photoUrl,
    this.showPhotoInPublicCatalog,
    required this.mode,
    required this.modeLabel,
    required this.isSeller,
    required this.isOnboarded,
    required this.completeness,
    required this.createdAt,
    this.reputation = const Reputation(),
    this.reviews = const [],
  });

  final int id;
  final String username;
  final String npm;
  final String fullName;
  final String kodeOrg;
  final int? angkatan;
  final String phone;
  final String bio;
  final String location;
  final String? photoUrl;

  final bool? showPhotoInPublicCatalog;
  final String mode;
  final String modeLabel;
  final bool isSeller;
  final bool isOnboarded;
  final Completeness completeness;
  final DateTime createdAt;
  final Reputation reputation;
  final List<ProfileReview> reviews;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'],
        username: json['username'],
        npm: json['npm'],
        fullName: json['full_name'],
        kodeOrg: json['kode_org'],
        angkatan: json['angkatan'],
        phone: json['phone'],
        bio: json['bio'],
        location: json['location'],
        photoUrl: json['photo_url'],
        showPhotoInPublicCatalog: switch (json['show_photo_in_public_catalog']) {
          final bool enabled => enabled,
          _ => null,
        },
        mode: json['mode'],
        modeLabel: json['mode_label'],
        isSeller: json['is_seller'],
        isOnboarded: json['is_onboarded'],
        completeness: Completeness.fromJson(json['completeness']),
        createdAt: DateTime.parse(json['created_at']),
        reputation: Reputation.fromJson(json['reputation']),
        reviews: switch (json['reviews']) {
          final List<dynamic> list => list
              .map(ProfileReview.fromJson)
              .whereType<ProfileReview>()
              .toList(growable: false),
          _ => const [],
        },
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'npm': npm,
        'full_name': fullName,
        'kode_org': kodeOrg,
        'angkatan': angkatan,
        'phone': phone,
        'bio': bio,
        'location': location,
        'photo_url': photoUrl,
        'show_photo_in_public_catalog': ?showPhotoInPublicCatalog,
        'mode': mode,
        'mode_label': modeLabel,
        'is_seller': isSeller,
        'is_onboarded': isOnboarded,
        'completeness': completeness.toJson(),
        'created_at': createdAt.toIso8601String(),
        'reputation': reputation.toJson(),
        'reviews': reviews.map((r) => r.toJson()).toList(),
      };

  /// Name shown in the UI; SSO accounts always have a username, not always a full name.
  String get displayName => fullName.trim().isEmpty ? username : fullName.trim();

  String get firstName => displayName.split(RegExp(r'\s+')).first;
}

class Completeness {
  Completeness({required this.percent, required this.checks});

  final int percent;
  final List<CompletenessCheck> checks;

  factory Completeness.fromJson(Map<String, dynamic> json) => Completeness(
        percent: json['percent'],
        checks: List<CompletenessCheck>.from(
          (json['checks'] as List).map((x) => CompletenessCheck.fromJson(x)),
        ),
      );

  Map<String, dynamic> toJson() => {
        'percent': percent,
        'checks': checks.map((x) => x.toJson()).toList(),
      };
}

/// Owner reputation from reviews on finished rentals, computed by the server.
class Reputation {
  const Reputation({this.rating, this.reviewCount = 0, this.doneCount = 0});

  /// Average stars, already rounded half up to one decimal by the server.
  /// Null before the first review.
  final double? rating;
  final int reviewCount;
  final int doneCount;

  /// False for a new account, which shows an empty state instead of zeros.
  bool get hasActivity => reviewCount > 0 || doneCount > 0;

  /// Accepts a missing object too, as sent by a server older than this field.
  factory Reputation.fromJson(Map<String, dynamic>? json) => json == null
      ? const Reputation()
      : Reputation(
          rating: (json['rating'] as num?)?.toDouble(),
          reviewCount: json['review_count'] as int? ?? 0,
          doneCount: json['done_count'] as int? ?? 0,
        );

  Map<String, dynamic> toJson() => {
        'rating': rating,
        'review_count': reviewCount,
        'done_count': doneCount,
      };
}

class CompletenessCheck {
  CompletenessCheck({required this.label, required this.done});

  final String label;
  final bool done;

  factory CompletenessCheck.fromJson(Map<String, dynamic> json) =>
      CompletenessCheck(label: json['label'], done: json['done']);

  Map<String, dynamic> toJson() => {'label': label, 'done': done};
}

class ProfileReview {
  const ProfileReview({
    required this.reviewerName,
    required this.itemName,
    required this.rating,
    required this.komentar,
    this.createdAt,
    this.createdAtLabel,
  });

  final String reviewerName;
  final String itemName;
  final int rating;
  final String komentar;
  final DateTime? createdAt;
  final String? createdAtLabel;

  String get formattedDate {
    if (createdAtLabel != null && createdAtLabel!.trim().isNotEmpty) {
      return createdAtLabel!.trim();
    }
    final instant = createdAt;
    if (instant == null) return '';
    final wib = instant.toUtc().add(const Duration(hours: 7));
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    String two(int value) => value.toString().padLeft(2, '0');
    return '${wib.day} ${months[wib.month - 1]} ${wib.year} '
        '${two(wib.hour)}:${two(wib.minute)} WIB';
  }

  static ProfileReview? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final reviewer = (value['reviewer_name'] as String? ?? '').trim();
    final item = (value['item_name'] as String? ?? '').trim();
    final komentar = (value['komentar'] as String? ?? '').trim();
    final rawRating = value['rating'];
    final rating = rawRating is num ? rawRating.toInt() : null;
    if (reviewer.isEmpty ||
        komentar.isEmpty ||
        rating == null ||
        rating < 1 ||
        rating > 5) {
      return null;
    }
    final rawCreated = value['created_at'];
    return ProfileReview(
      reviewerName: reviewer,
      itemName: item.isEmpty ? 'Barang Pinjemin' : item,
      rating: rating,
      komentar: komentar,
      createdAt: rawCreated is String ? DateTime.tryParse(rawCreated) : null,
      createdAtLabel: value['created_at_label'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'reviewer_name': reviewerName,
        'item_name': itemName,
        'rating': rating,
        'komentar': komentar,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
        if (createdAtLabel != null) 'created_at_label': createdAtLabel,
      };
}

final _reviewCardPattern = RegExp(
  r'''<article\b[^>]*class=["'][^"']*pf-review-card[^"']*["'][^>]*>([\s\S]*?)</article>''',
  caseSensitive: false,
);
final _reviewerNamePattern = RegExp(
  r'''class=["']pf-reviewer-name["'][^>]*>([\s\S]*?)</div>''',
  caseSensitive: false,
);
final _reviewItemPattern = RegExp(
  r'''class=["']pf-review-item-tag["'][^>]*>[\s\S]*?<strong>([\s\S]*?)</strong>''',
  caseSensitive: false,
);
final _reviewRatingPattern = RegExp(
  r'''class=["']pf-rating-pill__num["'][^>]*>\s*(\d)''',
  caseSensitive: false,
);
final _reviewCommentPattern = RegExp(
  r'''class=["']pf-review-comment["'][^>]*>([\s\S]*?)</p>''',
  caseSensitive: false,
);
final _reviewTimePattern = RegExp(
  r'''class=["']pf-review-time["'][^>]*>([\s\S]*?)</div>''',
  caseSensitive: false,
);

String _decodeHtmlEntities(String text) => text
    .replaceAll('&quot;', '"')
    .replaceAll('&#x27;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .trim();

List<ProfileReview> extractProfileReviewsFromHtml(String html) {
  final results = <ProfileReview>[];
  for (final match in _reviewCardPattern.allMatches(html)) {
    final block = match.group(1) ?? '';
    final reviewer = _decodeHtmlEntities(
      _reviewerNamePattern.firstMatch(block)?.group(1) ?? '',
    );
    final itemName = _decodeHtmlEntities(
      _reviewItemPattern.firstMatch(block)?.group(1) ?? '',
    );
    final rating = int.tryParse(
      _reviewRatingPattern.firstMatch(block)?.group(1) ?? '',
    );
    var comment = _decodeHtmlEntities(
      _reviewCommentPattern.firstMatch(block)?.group(1) ?? '',
    );
    if (comment.startsWith('"') &&
        comment.endsWith('"') &&
        comment.length >= 2) {
      comment = comment.substring(1, comment.length - 1).trim();
    }
    final timeLabel = _decodeHtmlEntities(
      _reviewTimePattern.firstMatch(block)?.group(1) ?? '',
    );
    if (reviewer.isEmpty ||
        comment.isEmpty ||
        rating == null ||
        rating < 1 ||
        rating > 5) {
      continue;
    }
    results.add(
      ProfileReview(
        reviewerName: reviewer,
        itemName: itemName.isEmpty ? 'Barang Pinjemin' : itemName,
        rating: rating,
        komentar: comment,
        createdAtLabel: timeLabel.isEmpty ? null : timeLabel,
      ),
    );
  }
  return results;
}
