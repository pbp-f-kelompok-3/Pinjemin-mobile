import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../services/auth_service.dart';
import '../services/deactivate_api.dart';
import '../services/private_request.dart';
import '../services/session_provider.dart';

const _consequences = [
  'Profilmu disembunyikan dari pengguna lain, dan barang yang kamu pinjamkan '
      'tidak tampil lagi di katalog.',
  'Kamu keluar dari akun ini.',
  'Riwayat transaksi tetap tersimpan. Namamu tetap terlihat di riwayat '
      'pengguna lain dengan penanda "Akun nonaktif".',
  'Kamu bisa mengaktifkan akun lagi kapan saja dengan login lewat SSO UI.',
];

/// Explains what deactivation does, lists running transactions that block
/// it, and deactivates once the user ticks the confirmation.
class DeactivateAccountScreen extends StatefulWidget {
  const DeactivateAccountScreen({super.key, this.api});

  /// Injected in tests; by default built from the app's [CookieRequest].
  final DeactivateApi? api;

  @override
  State<DeactivateAccountScreen> createState() =>
      _DeactivateAccountScreenState();
}

class _DeactivateAccountScreenState extends State<DeactivateAccountScreen> {
  late final DeactivateApi _api;

  List<BlockingTransaction>? _blocking;
  String? _loadError;
  String? _error;
  bool _confirmed = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? DeactivateApi(context.read<CookieRequest>());
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _blocking = null;
      _loadError = null;
    });
    try {
      final blocking = await privateRequest(context, _api.fetchBlocking);
      if (mounted) setState(() => _blocking = blocking);
    } on ApiException catch (error) {
      if (mounted && !error.sessionExpired) {
        setState(() => _loadError = error.message);
      }
    }
  }

  Future<void> _deactivate() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final session = context.read<SessionProvider>();
    final navigator = Navigator.of(context);
    try {
      final message = await privateRequest(context, _api.deactivate);
      session.clear();
      if (!navigator.mounted) return;
      navigator.popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(navigator.context)
          .showSnackBar(SnackBar(content: Text(message)));
    } on DeactivationBlockedException catch (error) {
      // A transaction started after the screen loaded
      if (mounted) {
        setState(() {
          _blocking = error.blocking;
          _confirmed = false;
          _error = error.message;
        });
      }
    } on ApiException catch (error) {
      if (mounted && !error.sessionExpired) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocking = _blocking;
    return Scaffold(
      appBar: AppBar(title: const Text('Nonaktifkan akun')),
      body: SafeArea(
        child: switch ((blocking, _loadError)) {
          (_, final String message) => _LoadError(
            message: message,
            onRetry: _load,
          ),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final List<BlockingTransaction> items, _) => _body(items),
        },
      ),
    );
  }

  Widget _body(List<BlockingTransaction> blocking) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final blocked = blocking.isNotEmpty;
    final canSubmit = !blocked && _confirmed && !_submitting;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        if (blocked) ...[
          _BlockingCard(blocking: blocking),
          const SizedBox(height: 16),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Yang akan terjadi', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final line in _consequences) _Bullet(line),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _confirmed,
          onChanged: blocked || _submitting
              ? null
              : (value) => setState(() => _confirmed = value ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text('Saya mengerti dan ingin menonaktifkan akun saya.'),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          Text(
            error,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          onPressed: canSubmit ? _deactivate : null,
          child: _submitting
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onError,
                  ),
                )
              : const Text('Nonaktifkan akun'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
      ],
    );
  }
}

class _BlockingCard extends StatelessWidget {
  const _BlockingCard({required this.blocking});

  final List<BlockingTransaction> blocking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      liveRegion: true,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.error),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kamu belum bisa menonaktifkan akun',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Masih ada transaksi yang berjalan. Selesaikan atau batalkan '
                'dulu di halaman transaksi supaya pihak lain tidak '
                'terkatung-katung:',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              for (final item in blocking) _Bullet(item.label),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.extension<PinjeminColors>()!.mutedText;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 10),
            child: Icon(Icons.circle, size: 6, color: muted),
          ),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}
