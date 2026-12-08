import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../screens/barang/daftar_barang_page.dart';
import '../screens/barang/tambah_barang_page.dart';
import '../screens/help_center_screen.dart';
import '../screens/kategori/browse_page.dart';
import '../screens/lokasi/saved_locations_page.dart';
import '../screens/login_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/transaksi/daftar_transaksi_page.dart';
import '../services/session_provider.dart';

class LeftDrawer extends StatelessWidget {
  const LeftDrawer({super.key, this.current, this.onTambahBarang});

  final String? current;
  final VoidCallback? onTambahBarang;

  /// Opens [page] on top of the home screen, so drawer pages never pile up.
  static void _openFromHome(BuildContext context, Widget page) {
    final navigator = _backToHome(context);
    navigator.push(MaterialPageRoute(builder: (_) => page));
  }

  /// Closes the drawer and pops back to the home screen, the first route
  /// (shown by AuthGate).
  static NavigatorState _backToHome(BuildContext context) {
    Scaffold.maybeOf(context)?.closeDrawer();
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    return navigator;
  }

  static void _openPrivate(BuildContext context, Widget page) {
    if (!context.read<SessionProvider>().isLoggedIn) {
      Scaffold.of(context).closeDrawer();
    }
    requireSession(context, () => _openFromHome(context, page));
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<SessionProvider>().profile;
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;

    return Drawer(
      child: SafeArea(
        child: ListTileTheme(
          selectedColor: theme.colorScheme.onPrimaryContainer,
          selectedTileColor: theme.colorScheme.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      child: Text(
                        (profile?.displayName ?? 'T')[0].toUpperCase(),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile?.displayName ?? 'Tamu',
                            style: theme.textTheme.titleMedium,
                          ),
                          if (profile != null && profile.npm.isNotEmpty)
                            Text(
                              profile.npm,
                              style: theme.textTheme.bodySmall!.copyWith(
                                color: colors.mutedText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                selected: current == 'Beranda',
                leading: const Icon(Icons.home_outlined),
                title: const Text('Beranda'),
                onTap: () => _backToHome(context),
              ),
              ListTile(
                selected: current == 'Jelajahi Barang',
                leading: const Icon(Icons.search),
                title: const Text('Jelajahi Barang'),
                onTap: () => _openFromHome(context, const BrowsePage()),
              ),
              if (profile == null)
                ListTile(
                  leading: const Icon(Icons.login),
                  title: const Text('Masuk'),
                  onTap: () {
                    Scaffold.of(context).closeDrawer();
                    openLogin(context);
                  },
                ),
              if (profile != null) ...[
                ListTile(
                  selected: current == 'Barang Saya',
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: const Text('Barang Saya'),
                  onTap: () => _openPrivate(context, const DaftarBarangPage()),
                ),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Tambah Barang'),
                  onTap: () {
                    if (onTambahBarang case final callback?) {
                      Scaffold.of(context).closeDrawer();
                      requireSession(context, callback);
                    } else {
                      _openPrivate(context, const TambahBarangPage());
                    }
                  },
                ),
                ListTile(
                  selected: current == 'Transaksi',
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Transaksi'),
                  onTap: () =>
                      _openPrivate(context, const DaftarTransaksiPage()),
                ),
                ListTile(
                  selected: current == 'Lokasi Saya',
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Lokasi Saya'),
                  onTap: () =>
                      _openPrivate(context, const SavedLocationsPage()),
                ),
                const Divider(),
                ListTile(
                  selected: current == 'Profil',
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Profil'),
                  onTap: () => _openPrivate(context, const ProfileScreen()),
                ),
              ],
              ListTile(
                selected: current == 'Bantuan',
                leading: const Icon(Icons.help_outline),
                title: const Text('Bantuan'),
                onTap: () => _openFromHome(context, const HelpCenterScreen()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
