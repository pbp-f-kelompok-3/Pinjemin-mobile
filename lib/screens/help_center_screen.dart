import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../models/help_content.dart';
import '../services/help_center_api.dart';
import '../widgets/left_drawer.dart';
import '../widgets/pinjemin_app_bar.dart';
import '../widgets/privacy_policy.dart';

/// Opens [uri] outside the app. Returns false when nothing could open it.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _openExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Help Center: tutorial, privacy policy and FAQ in three tabs. Each tab ends
/// with the Customer Care card once the admin has set a WhatsApp number.
class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({
    super.key,
    this.api,
    this.openUrl = _openExternally,
  });

  /// Injected in tests; by default built from the app's [CookieRequest].
  final HelpCenterApi? api;
  final UrlOpener openUrl;

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  /// Null while loading, when the admin has not set a number, or when the
  /// request fails; the card stays hidden in all three cases.
  Uri? _careLink;

  @override
  void initState() {
    super.initState();
    final api = widget.api ?? HelpCenterApi(context.read<CookieRequest>());
    api.fetchWhatsAppUrl().then(
      (link) {
        if (mounted) setState(() => _careLink = link);
      },
      // The card is optional, so a failure only keeps it hidden
      onError: (Object _) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final link = _careLink;
    final Widget care = link == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 24),
            child: _CustomerCareCard(link: link, openUrl: widget.openUrl),
          );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: const PinjeminAppBar(title: 'Bantuan'),
        drawer: const LeftDrawer(current: 'Bantuan'),
        body: Column(
          children: [
            Material(
              color: theme.colorScheme.surface,
              child: TabBar(
                labelColor: theme.colorScheme.onSurface,
                unselectedLabelColor: colors.mutedText,
                labelStyle: theme.textTheme.labelLarge,
                indicatorColor: theme.colorScheme.primary,
                indicatorWeight: 3,
                dividerColor: colors.hairline,
                tabs: const [
                  Tab(text: 'Tutorial'),
                  Tab(text: 'Privasi'),
                  Tab(text: 'FAQ'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _TutorialTab(footer: care),
                  _PolicyTab(footer: care),
                  _FaqTab(footer: care),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _tabPadding = EdgeInsets.fromLTRB(20, 24, 20, 24);

class _TutorialTab extends StatelessWidget {
  const _TutorialTab({required this.footer});

  final Widget footer;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _tabPadding,
      children: [
        const _SectionTitle('Cara meminjam barang', subtitle: 'Mode Minjem'),
        const _StepList(steps: borrowSteps),
        const SizedBox(height: 24),
        const _SectionTitle(
          'Cara meminjamkan barang',
          subtitle: 'Mode Minjemin',
        ),
        const _StepList(steps: lendSteps),
        footer,
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle != null)
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall!.copyWith(
                color: colors.mutedText,
              ),
            ),
          Text(title, style: theme.textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _StepList extends StatelessWidget {
  const _StepList({required this.steps});

  final List<HelpStep> steps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      child: Text(
                        '${i + 1}',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            steps[i].title,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            steps[i].body,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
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

class _PolicyTab extends StatelessWidget {
  const _PolicyTab({required this.footer});

  final Widget footer;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _tabPadding,
      children: [
        Text(
          'Kebijakan privasi',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        const PrivacyPolicy(),
        footer,
      ],
    );
  }
}

class _FaqTab extends StatelessWidget {
  const _FaqTab({required this.footer});

  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: _tabPadding,
      children: [
        Text('Pertanyaan umum', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        for (var i = 0; i < faqItems.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: theme.colorScheme.onSurface,
              collapsedIconColor: theme.colorScheme.onSurface,
              textColor: theme.colorScheme.onSurface,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedAlignment: Alignment.centerLeft,
              title: Text(
                faqItems[i].question,
                style: theme.textTheme.titleMedium,
              ),
              children: [
                Text(faqItems[i].answer, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
        footer,
      ],
    );
  }
}

class _CustomerCareCard extends StatelessWidget {
  const _CustomerCareCard({required this.link, required this.openUrl});

  final Uri link;
  final UrlOpener openUrl;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    bool opened;
    try {
      opened = await openUrl(link);
    } on Exception {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('WhatsApp tidak bisa dibuka. Coba lagi nanti.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ada masalah dengan transaksi?',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Barang rusak, telat dikembalikan, atau pembayaran bermasalah? '
              'Ceritakan ke Customer Care, kami bantu cari jalan keluarnya.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.fieldFill,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Customer Care Pinjemin',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Lewat WhatsApp', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.whatsapp,
              ),
              onPressed: () => _open(context),
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Mulai chat'),
            ),
          ],
        ),
      ),
    );
  }
}
