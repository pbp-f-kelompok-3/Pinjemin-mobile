import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/private_request.dart';
import '../services/session_provider.dart';
import '../widgets/left_drawer.dart';
import '../widgets/pinjemin_app_bar.dart';

/// The logged-in user's own profile, read from [SessionProvider] and
/// refreshed from the server each time the screen opens.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Picks up reviews that arrived since login. The cached profile stays on
  /// screen if this fails; an expired session is handled by [privateRequest].
  Future<void> _refresh() async {
    final session = context.read<SessionProvider>();
    if (!session.isLoggedIn) return;
    final auth = AuthService(context.read<CookieRequest>());
    try {
      final profile = await privateRequest(context, auth.fetchProfile);
      if (mounted) session.setProfile(profile);
    } catch (_) {
      // Keep the cached profile
    }
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    final session = context.read<SessionProvider>();
    final navigator = Navigator.of(context);
    try {
      await AuthService(context.read<CookieRequest>()).logout();
      session.clear();
      if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal keluar. Periksa koneksi dan coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<SessionProvider>().profile;

    return Scaffold(
      appBar: const PinjeminAppBar(title: 'Profil'),
      drawer: const LeftDrawer(current: 'Profil'),
      body: profile == null
          ? const Center(child: Text('Profil belum dimuat. Coba buka lagi.'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                _ProfileHeader(profile: profile),
                const SizedBox(height: 24),
                _CompletenessCard(completeness: profile.completeness),
                const SizedBox(height: 16),
                _ReputationCard(reputation: profile.reputation),
                const SizedBox(height: 16),
                _AboutCard(profile: profile),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _loggingOut ? null : _logout,
                  icon: const Icon(Icons.logout),
                  label: Text(_loggingOut ? 'Sedang keluar…' : 'Keluar'),
                ),
              ],
            ),
    );
  }
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.profile, this.radius = 44});

  final Profile profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photoUrl = profile.photoUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: theme.colorScheme.primary,
      foregroundColor: theme.colorScheme.onPrimary,
      foregroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
      onForegroundImageError: photoUrl != null ? (_, _) {} : null,
      child: Text(
        profile.displayName[0].toUpperCase(),
        style: theme.textTheme.headlineMedium,
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final details = [
      if (profile.npm.isNotEmpty) profile.npm,
      if (profile.angkatan != null) 'Angkatan ${profile.angkatan}',
    ].join(' · ');

    return Column(
      children: [
        ProfileAvatar(profile: profile),
        const SizedBox(height: 12),
        Text(
          profile.displayName,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            details,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: colors.mutedText,
            ),
          ),
        ],
      ],
    );
  }
}

class _CompletenessCard extends StatelessWidget {
  const _CompletenessCard({required this.completeness});

  final Completeness completeness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kelengkapan profil',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${completeness.percent}%',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: completeness.percent / 100,
                minHeight: 8,
                backgroundColor: colors.panelFill,
                semanticsLabel: 'Kelengkapan profil',
              ),
            ),
            const SizedBox(height: 12),
            for (final check in completeness.checks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      check.done
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: check.done ? colors.positive : colors.mutedText,
                      semanticLabel: check.done ? 'Sudah' : 'Belum',
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        check.label,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReputationCard extends StatelessWidget {
  const _ReputationCard({required this.reputation});

  final Reputation reputation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final rating = reputation.rating;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reputasi', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (reputation.hasActivity)
              Row(
                children: [
                  _ReputationStat(
                    value: rating == null ? '-' : rating.toStringAsFixed(1),
                    label: 'Rating',
                    icon: Icons.star_outline_rounded,
                  ),
                  _ReputationStat(
                    value: '${reputation.reviewCount}',
                    label: 'Ulasan',
                  ),
                  _ReputationStat(
                    value: '${reputation.doneCount}',
                    label: 'Transaksi selesai',
                  ),
                ],
              )
            else
              Text(
                'Belum ada ulasan. Reputasi muncul setelah transaksi pertama.',
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: colors.mutedText,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReputationStat extends StatelessWidget {
  const _ReputationStat({required this.value, required this.label, this.icon});

  final String value;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Expanded(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: theme.colorScheme.onSurface),
                  const SizedBox(width: 4),
                ],
                Text(value, style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 2),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tentang kamu', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.phone_outlined,
              label: 'WhatsApp',
              value: profile.phone,
            ),
            _InfoRow(
              icon: Icons.place_outlined,
              label: 'Titik temu favorit',
              value: profile.location,
            ),
            _InfoRow(
              icon: Icons.notes_outlined,
              label: 'Bio',
              value: profile.bio,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final empty = value.trim().isEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.mutedText),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  empty ? 'Belum diisi' : value,
                  style: empty
                      ? theme.textTheme.bodyMedium!.copyWith(
                          color: colors.mutedText,
                        )
                      : theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
