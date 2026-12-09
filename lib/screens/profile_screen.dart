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
import 'deactivate_account_screen.dart';
import 'edit_profile_page.dart';

/// The logged-in user's own profile, read from [SessionProvider] and
/// refreshed from the server each time the screen opens.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loggingOut = false;
  bool _switchingMode = false;
  List<ProfileReview>? _fallbackReviews;
  bool _loadingReviews = false;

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
    Profile? latest = session.profile;
    try {
      final profile = await privateRequest(context, auth.fetchProfile);
      if (mounted) {
        session.setProfile(profile);
        latest = profile;
      }
    } catch (_) {
      // Keep the cached profile
    }
    if (!mounted || latest == null) return;
    if (latest.reviews.isEmpty && latest.reputation.reviewCount > 0) {
      await _loadFallbackReviews(auth);
    }
  }

  Future<void> _loadFallbackReviews(AuthService auth) async {
    if (_loadingReviews) return;
    setState(() => _loadingReviews = true);
    try {
      final reviews = await auth.fetchProfileReviews();
      if (mounted) {
        setState(() {
          _fallbackReviews = reviews;
          _loadingReviews = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingReviews = false);
    }
  }

  Future<void> _openEditProfile(Profile profile) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfilePage(profile: profile)),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil berhasil diperbarui.')),
      );
    }
  }

  Future<void> _switchMode(String targetMode) async {
    final session = context.read<SessionProvider>();
    final currentMode = session.profile?.mode;
    if (_switchingMode || currentMode == targetMode) return;
    setState(() => _switchingMode = true);
    final auth = AuthService(context.read<CookieRequest>());
    try {
      final updated = await privateRequest(
        context,
        () => auth.toggleMode(mode: targetMode),
      );
      if (!mounted) return;
      session.setProfile(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil beralih ke mode ${updated.modeLabel}.'),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _switchingMode = false);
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
                _ProfileHeader(
                  profile: profile,
                  onEdit: () => _openEditProfile(profile),
                ),
                const SizedBox(height: 20),
                _ModeCard(
                  profile: profile,
                  switching: _switchingMode,
                  onChanged: _switchMode,
                ),
                const SizedBox(height: 16),
                _CompletenessCard(completeness: profile.completeness),
                const SizedBox(height: 16),
                _ReputationCard(reputation: profile.reputation),
                if (profile.reviews.isNotEmpty ||
                    (_fallbackReviews?.isNotEmpty ?? false) ||
                    _loadingReviews) ...[
                  const SizedBox(height: 16),
                  _ReviewsCard(
                    reviews: profile.reviews.isNotEmpty
                        ? profile.reviews
                        : (_fallbackReviews ?? const []),
                    loading: _loadingReviews,
                  ),
                ],
                const SizedBox(height: 16),
                _AboutCard(
                  profile: profile,
                  onEdit: () => _openEditProfile(profile),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _loggingOut ? null : _logout,
                  icon: const Icon(Icons.logout),
                  label: Text(_loggingOut ? 'Sedang keluar…' : 'Keluar'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: _loggingOut
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DeactivateAccountScreen(),
                          ),
                        ),
                  child: const Text('Nonaktifkan akun'),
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
  const _ProfileHeader({required this.profile, required this.onEdit});

  final Profile profile;
  final VoidCallback onEdit;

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
        GestureDetector(
          onTap: onEdit,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ProfileAvatar(profile: profile),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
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
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: const Text('Edit profil'),
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.profile,
    required this.switching,
    required this.onChanged,
  });

  final Profile profile;
  final bool switching;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final selected = profile.isSeller ? 'seller' : 'renter';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Mode akun', style: theme.textTheme.titleMedium),
                ),
                Text(
                  profile.modeLabel,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.warmText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              profile.isSeller
                  ? 'Kamu sedang menawarkan atau menyewakan barang.'
                  : 'Kamu sedang mencari atau meminjam barang.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.mutedText,
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'renter',
                  icon: Icon(Icons.shopping_bag_outlined, size: 18),
                  label: Text('Minjem'),
                ),
                ButtonSegment(
                  value: 'seller',
                  icon: Icon(Icons.storefront_outlined, size: 18),
                  label: Text('Minjemin'),
                ),
              ],
              selected: {selected},
              onSelectionChanged: switching
                  ? null
                  : (selection) => onChanged(selection.single),
            ),
            if (switching) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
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
  const _AboutCard({required this.profile, required this.onEdit});

  final Profile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tentang kamu',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
              ],
            ),
            const SizedBox(height: 4),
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

class _ReviewsCard extends StatelessWidget {
  const _ReviewsCard({required this.reviews, required this.loading});

  static const _previewLimit = 1;
  final List<ProfileReview> reviews;
  final bool loading;

  void _showAllReviews(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = theme.extension<PinjeminColors>()!;
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, controller) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Semua ulasan (${reviews.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                itemCount: reviews.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) => _ReviewTile(
                  review: reviews[index],
                  colors: colors,
                  brand: brand,
                  isDark: isDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = theme.extension<PinjeminColors>()!;
    final isDark = theme.brightness == Brightness.dark;
    final preview = reviews.take(_previewLimit).toList(growable: false);
    final hasMore = reviews.length > _previewLimit;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Ulasan', style: theme.textTheme.titleMedium),
                ),
                if (reviews.isNotEmpty)
                  Text(
                    '${reviews.length} ulasan',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: brand.mutedText,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (loading && reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              )
            else ...[
              for (var i = 0; i < preview.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _ReviewTile(
                  review: preview[i],
                  colors: colors,
                  brand: brand,
                  isDark: isDark,
                ),
              ],
              if (hasMore) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _showAllReviews(context),
                  icon: const Icon(Icons.reviews_outlined, size: 18),
                  label: Text('Lihat semua ulasan (${reviews.length})'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({
    required this.review,
    required this.colors,
    required this.brand,
    required this.isDark,
  });

  final ProfileReview review;
  final ColorScheme colors;
  final PinjeminColors brand;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pillBg = isDark
        ? const Color(0xFF2B2616)
        : const Color(0xFFFFFBEB);
    final pillBorder = isDark
        ? const Color(0xFF53451A)
        : const Color(0xFFFDE68A);
    final dateText = review.formattedDate;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.reviewerName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        text: 'Meminjam: ',
                        children: [
                          TextSpan(
                            text: review.itemName,
                            style: TextStyle(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: brand.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: pillBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var s = 1; s <= 5; s++)
                      Icon(
                        s <= review.rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 13,
                        color: s <= review.rating
                            ? const Color(0xFFFFC400)
                            : colors.outline,
                      ),
                    const SizedBox(width: 4),
                    Text(
                      '${review.rating}.0',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFFF3D43B)
                            : const Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '"${review.komentar}"',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface,
            ),
          ),
          if (dateText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              dateText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: brand.mutedText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
