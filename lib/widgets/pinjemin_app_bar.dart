import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../screens/barang/tambah_barang_page.dart';
import '../screens/login_screen.dart';
import '../services/session_provider.dart';

/// App bar with the Pinjemin logo and a small chip showing the active mode.
class PinjeminAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PinjeminAppBar({super.key, this.title, this.onSewakan});

  /// Optional page name; the logo is shown when null.
  final String? title;
  final VoidCallback? onSewakan;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<SessionProvider>().isLoggedIn;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppBar(
      title: title != null
          ? Text(title!)
          : Image.asset(
              isDark
                  ? 'assets/images/logo_on_dark.png'
                  : 'assets/images/logo.png',
              height: 28,
              semanticLabel: 'Pinjemin',
            ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton.icon(
            onPressed: !signedIn
                ? () => openLogin(context)
                : () => requireSession(
                    context,
                    onSewakan ??
                        () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const TambahBarangPage(),
                            ),
                          );
                        },
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: PinjeminTheme.brandYellow,
              foregroundColor: PinjeminTheme.ink,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size(48, 40),
            ),
            icon: Icon(signedIn ? Icons.add : Icons.login, size: 20),
            label: Text(signedIn ? 'Sewakan' : 'Masuk'),
          ),
        ),
      ],
    );
  }
}

class ModeChip extends StatelessWidget {
  const ModeChip({super.key});

  @override
  Widget build(BuildContext context) {
    final label = context.watch<SessionProvider>().modeLabel;
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    return Semantics(
      label: 'Mode aktif: $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: colors.softYellow,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelLarge!.copyWith(fontSize: 13),
        ),
      ),
    );
  }
}
