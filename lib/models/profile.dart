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
