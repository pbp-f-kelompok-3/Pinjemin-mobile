import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pinjemin_mobile/models/profile.dart';

import '../helpers/fakes.dart';

void main() {
  group('Profile', () {
    test('fromJson reads every field', () {
      final profile = Profile.fromJson(profileJson(mode: 'seller'));

      expect(profile.id, 7);
      expect(profile.username, 'roisul.umam');
      expect(profile.npm, '2506620210');
      expect(profile.kodeOrg, '01.00.12.01');
      expect(profile.angkatan, 2025);
      expect(profile.photoUrl, isNull);
      expect(profile.mode, 'seller');
      expect(profile.modeLabel, 'Minjemin');
      expect(profile.isSeller, isTrue);
      expect(profile.isOnboarded, isTrue);
      expect(profile.completeness.percent, 75);
      expect(profile.completeness.checks, hasLength(4));
      expect(profile.completeness.checks.first.label, 'Foto profil');
      expect(profile.completeness.checks.first.done, isFalse);
      expect(profile.createdAt.toUtc(), DateTime.utc(2026, 11, 1, 1));
    });

    test('toJson and fromJson round trip', () {
      final source = jsonEncode(profileJson());
      final profile = profileFromJson(source);
      final again = profileFromJson(profileToJson(profile));

      expect(again.toJson(), profile.toJson());
      expect(again.completeness.checks[1].toJson(), {
        'label': 'Nomor WhatsApp',
        'done': true,
      });
    });

    test('the optional catalog photo setting preserves true and false', () {
      const key = 'show_photo_in_public_catalog';
      for (final enabled in [true, false]) {
        final profile = Profile.fromJson(profileJson()..[key] = enabled);
        expect(profile.showPhotoInPublicCatalog, enabled);
        expect(profile.toJson()[key], enabled);
      }
      for (final json in [profileJson(), profileJson()..[key] = 'false']) {
        final profile = Profile.fromJson(json);
        expect(profile.showPhotoInPublicCatalog, isNull);
        expect(profile.toJson(), isNot(contains(key)));
      }
    });

    test('fromJson reads the reputation', () {
      final profile = Profile.fromJson(
        profileJson(reputation: {'rating': 4.3, 'review_count': 12, 'done_count': 8}),
      );

      expect(profile.reputation.rating, 4.3);
      expect(profile.reputation.reviewCount, 12);
      expect(profile.reputation.doneCount, 8);
      expect(profile.reputation.hasActivity, isTrue);
    });

    test('a new account has an empty reputation', () {
      final reputation = sampleProfile().reputation;

      expect(reputation.rating, isNull);
      expect(reputation.reviewCount, 0);
      expect(reputation.doneCount, 0);
      expect(reputation.hasActivity, isFalse);
    });

    test('a finished rental without a review still counts as activity', () {
      final profile = Profile.fromJson(
        profileJson(reputation: {'rating': null, 'review_count': 0, 'done_count': 1}),
      );

      expect(profile.reputation.rating, isNull);
      expect(profile.reputation.hasActivity, isTrue);
    });

    test('a whole-number rating is read as a double', () {
      final profile = Profile.fromJson(
        profileJson(reputation: {'rating': 4, 'review_count': 1, 'done_count': 1}),
      );

      expect(profile.reputation.rating, 4.0);
    });

    test('a server without the reputation field gives an empty one', () {
      final profile = Profile.fromJson(profileJson()..remove('reputation'));

      expect(profile.reputation.hasActivity, isFalse);
      expect(profile.toJson()['reputation'], {
        'rating': null,
        'review_count': 0,
        'done_count': 0,
      });
    });

    test('displayName and firstName use the full name', () {
      final profile = sampleProfile(fullName: '  Roisul   Umam ');
      expect(profile.displayName, 'Roisul   Umam');
      expect(profile.firstName, 'Roisul');
    });

    test('displayName falls back to the username', () {
      final profile = sampleProfile(fullName: '');
      expect(profile.displayName, 'roisul.umam');
      expect(profile.firstName, 'roisul.umam');
    });
  });
}
