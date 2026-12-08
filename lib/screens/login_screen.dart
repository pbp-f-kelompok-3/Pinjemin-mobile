import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../services/auth_service.dart';
import '../services/session_provider.dart';
import 'sso_webview_screen.dart';

/// Opens the SSO UI page and resolves with the ticket, or null if cancelled.
typedef SsoLauncher = Future<String?> Function(
  BuildContext context,
  String loginUrl,
  String callbackPrefix,
);

Future<String?> openSsoWebView(
  BuildContext context,
  String loginUrl,
  String callbackPrefix,
) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) =>
          SsoWebViewScreen(loginUrl: loginUrl, callbackPrefix: callbackPrefix),
    ),
  );
}

Future<void> openLogin(BuildContext context) async {
  if (ModalRoute.of(context)?.isCurrent != true) return;
  context.read<SessionProvider>().invalidatePendingAuth();
  await Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => const LoginScreen()));
}

void requireSession(BuildContext context, VoidCallback action) {
  if (context.read<SessionProvider>().isLoggedIn) {
    action();
  } else {
    openLogin(context);
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.launchSso = openSsoWebView});

  final SsoLauncher launchSso;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _login() async {
    final auth = AuthService(context.read<CookieRequest>());
    final session = context.read<SessionProvider>();
    if (_loading) return;
    session.invalidatePendingAuth();
    final revision = session.revision;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final loginUrl = await auth.fetchLoginUrl();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final ticket = await widget.launchSso(
        context,
        loginUrl,
        auth.callbackPrefix,
      );
      if (ticket == null || !mounted || revision != session.revision) return;
      final profile = await auth.exchangeTicket(ticket);
      if (!mounted ||
          revision != session.revision ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      session.setProfile(profile);
      final navigator = Navigator.of(context);
      if (!profile.isOnboarded) {
        // The first route, AuthGate, shows onboarding for a new account
        navigator.popUntil((route) => route.isFirst);
      } else if (navigator.canPop()) {
        navigator.pop();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.extension<PinjeminColors>()!.mutedText;
    // Content stays 420 wide on tablets. Padding, not a max-width box, so
    // IntrinsicHeight measures the text at the width it is laid out at.
    final side = math.max(20.0, (MediaQuery.sizeOf(context).width - 420) / 2);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons on the dark top panel
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: viewport.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _Hero(
                        canGoBack: Navigator.canPop(context),
                        side: side,
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, 28, side, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Masuk ke Pinjemin',
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 16),
                            if (_error != null) ...[
                              _ErrorBanner(message: _error!),
                              const SizedBox(height: 16),
                            ],
                            SizedBox(
                              height: 56,
                              child: ElevatedButton.icon(
                                onPressed: _loading ? null : _login,
                                icon: _loading
                                    ? const SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.login_outlined),
                                label: Text(
                                  _loading
                                      ? 'Menghubungkan...'
                                      : 'Masuk dengan SSO UI',
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    Icons.lock_outline,
                                    size: 18,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Kata sandimu hanya diketik di halaman '
                                    'SSO UI, tidak pernah di aplikasi ini.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Khusus mahasiswa Universitas Indonesia. '
                              'Akunmu dibuat otomatis saat pertama kali '
                              'masuk.',
                              style: theme.textTheme.bodySmall!.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dark top panel: back button, logo and the promise, with the logo's
/// slash drawn large behind it.
class _Hero extends StatelessWidget {
  const _Hero({required this.canGoBack, required this.side});

  final bool canGoBack;
  final double side;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final topInset = MediaQuery.paddingOf(context).top;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: ColoredBox(
        color: PinjeminTheme.ink,
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, topInset + 12, side, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 48,
                child: canGoBack
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: IconButton.filled(
                          // Same label as every other back button in the app
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          onPressed: () => Navigator.maybePop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: colors.surface,
                            foregroundColor: PinjeminTheme.ink,
                            fixedSize: const Size.square(48),
                            shape: const CircleBorder(),
                          ),
                          icon: const Icon(Icons.arrow_back),
                        ),
                      )
                    : null,
              ),
              // The slash fills whatever height is left above the logo and
              // runs on up past the top edge, so it never meets the text
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 88),
                  child: ExcludeSemantics(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 520),
                      curve: Curves.easeOutCubic,
                      builder: (context, progress, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _SlashPainter(
                          color: colors.primary,
                          progress: progress,
                          above: topInset + 12 + 48,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Image.asset(
                'assets/images/logo_on_dark.png',
                height: 30,
                semanticLabel: 'Pinjemin',
              ),
              const SizedBox(height: 20),
              Semantics(
                header: true,
                child: Text(
                  'Pinjam barang dari teman sekampus.',
                  style: theme.textTheme.headlineMedium!.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Dari kalkulator sampai tenda, cukup ketemuan di kampus. '
                'Barangmu yang jarang dipakai juga bisa dipinjamkan.',
                style: theme.textTheme.bodyLarge!.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo's slash as one wide yellow band. It ends just above the logo
/// and runs [above] pixels past the top of its box, to the panel's edge.
/// [progress] slides it down into place.
class _SlashPainter extends CustomPainter {
  const _SlashPainter({
    required this.color,
    required this.progress,
    required this.above,
  });

  final Color color;
  final double progress;
  final double above;

  static final double _lean = math.tan(22 * math.pi / 180);

  @override
  void paint(Canvas canvas, Size size) {
    final band = math.min(56.0, size.width * 0.14);
    final top = -above - 8;
    final bottom = size.height;
    final length = bottom - top;
    final right = size.width - 8;
    canvas.translate(0, (1 - progress) * -length);

    final path = Path()
      ..moveTo(right - band, top)
      ..lineTo(right, top)
      ..lineTo(right - length * _lean, bottom)
      ..lineTo(right - band - length * _lean, bottom)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SlashPainter old) =>
      old.color != color || old.progress != progress || old.above != above;
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: error),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium!.copyWith(color: error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
