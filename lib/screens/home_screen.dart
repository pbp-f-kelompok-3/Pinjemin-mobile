import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../catalog/catalog_api.dart';
import '../catalog/catalog_section.dart';
import '../main.dart';
import '../services/auth_service.dart';
import '../services/device_location.dart';
import '../services/location_api.dart';
import '../services/private_request.dart';
import '../services/session_provider.dart';
import '../widgets/left_drawer.dart';
import '../widgets/pinjemin_app_bar.dart';
import 'barang/daftar_barang_page.dart';
import 'kategori/browse_page.dart';
import 'login_screen.dart';
import 'lokasi/nearby_items_section.dart';
import 'lokasi/saved_locations_page.dart';
import 'transaksi/daftar_transaksi_page.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.catalogApi});

  final CatalogApi? catalogApi;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final LocationApi _locationApi;
  final _catalog = GlobalKey<CatalogSectionState>();
  LatLng? _position;
  String? _area;
  DateTime? _detectedAt;
  bool _switchingMode = false;

  @override
  void initState() {
    super.initState();
    _locationApi = LocationApi(context.read<CookieRequest>());
  }

  @override
  void dispose() {
    _locationApi.close();
    super.dispose();
  }

  Future<void> _showLocation() async {
    if (_detectedAt != null &&
        DateTime.now().difference(_detectedAt!) >=
            const Duration(minutes: 15)) {
      setState(() {
        _position = null;
        _area = null;
        _detectedAt = null;
      });
    }
    var busy = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, updateSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lokasi kamu',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                      tooltip: 'Tutup',
                    ),
                  ],
                ),
                Text(_area ?? 'Belum ada lokasi dipilih'),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            updateSheet(() {
                              busy = true;
                              error = null;
                            });
                            try {
                              final point = await currentDeviceLocation();
                              if (!mounted || !sheetContext.mounted) return;
                              final area = await _locationApi.currentArea(
                                point,
                              );
                              if (!mounted || !sheetContext.mounted) return;
                              setState(() {
                                _position = point;
                                _area = area;
                                _detectedAt = DateTime.now();
                              });
                              Navigator.pop(sheetContext);
                            } on ApiException catch (e) {
                              error = e.message;
                            } catch (_) {
                              error = 'Lokasi belum dapat dideteksi. Pastikan layanan lokasi aktif, lalu coba lagi.';
                            } finally {
                              if (sheetContext.mounted) {
                                updateSheet(() => busy = false);
                              }
                            }
                          },
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      busy
                          ? 'Mendeteksi lokasi…'
                          : _area == null
                          ? 'Gunakan lokasi saat ini'
                          : 'Perbarui lokasi',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  error ??
                      'Izinkan lokasi perangkat untuk menemukan wilayahmu.',
                  style: TextStyle(
                    color: error == null
                        ? null
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Lokasi perkiraan diproses melalui OpenStreetMap. © OpenStreetMap contributors',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _syncPosition(LatLng point) async {
    if (_position == point) return;
    setState(() {
      _position = point;
      _detectedAt = DateTime.now();
    });
    try {
      final area = await _locationApi.currentArea(point);
      if (mounted && _position == point) {
        setState(() => _area = area);
      }
    } catch (_) {
      // Top location bar stays optional if reverse-geocoding fails.
    }
  }

  void _openPage(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openPrivatePage(Widget page) {
    requireSession(context, () => _openPage(page));
  }

  Future<void> _toggleMode() async {
    if (_switchingMode) return;
    setState(() => _switchingMode = true);
    final session = context.read<SessionProvider>();
    final auth = AuthService(context.read<CookieRequest>());
    try {
      final updated = await privateRequest(context, auth.toggleMode);
      if (!mounted) return;
      session.setProfile(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil beralih ke mode ${updated.modeLabel}.'),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _switchingMode = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = theme.extension<PinjeminColors>() ?? PinjeminColors.light;
    final firstName = session.profile?.firstName.trim() ?? '';

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: const PinjeminAppBar(),
      drawer: const LeftDrawer(current: 'Beranda'),
      body: RefreshIndicator(
        onRefresh: () async {
          await _catalog.currentState?.refresh();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            _LocationBar(
              area: _area,
              onTap: _showLocation,
              brand: brand,
            ),
            const SizedBox(height: 20),
            if (session.isLoggedIn) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      firstName.isEmpty ? 'Halo!' : 'Halo, $firstName',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Material(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      onTap: _switchingMode ? null : _toggleMode,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_switchingMode)
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.onPrimary,
                                ),
                              )
                            else
                              Icon(
                                Icons.swap_horiz_rounded,
                                size: 15,
                                color: colors.onPrimary,
                              ),
                            const SizedBox(width: 5),
                            Text(
                              session.isSeller ? 'Mode Minjemin' : 'Mode Minjem',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                session.isSeller
                    ? 'Kamu sedang di mode Minjemin.'
                    : 'Kamu sedang di mode Minjem.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: brand.mutedText,
                ),
              ),
            ] else ...[
              Text(
                'Pinjam & pinjamkan di UI',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Cari barang sewaan atau bagikan barangmu ke sesama mahasiswa.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: brand.mutedText,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ShortcutPill(
                    icon: Icons.search_rounded,
                    label: 'Jelajahi barang',
                    onTap: () => _openPage(const BrowsePage()),
                  ),
                  const SizedBox(width: 8),
                  _ShortcutPill(
                    icon: Icons.location_on_outlined,
                    label: 'Lokasi saya',
                    onTap: () => _openPrivatePage(const SavedLocationsPage()),
                  ),
                  const SizedBox(width: 8),
                  _ShortcutPill(
                    icon: Icons.inventory_2_outlined,
                    label: 'Barang saya',
                    onTap: () => _openPrivatePage(const DaftarBarangPage()),
                  ),
                  const SizedBox(width: 8),
                  _ShortcutPill(
                    icon: Icons.receipt_long_outlined,
                    label: 'Transaksi',
                    onTap: () => _openPrivatePage(const DaftarTransaksiPage()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final nearby = NearbyItemsSection(
                  api: _locationApi,
                  position: _position,
                  onPositionUpdated: _syncPosition,
                );
                final catalog = CatalogSection(
                  key: _catalog,
                  api: widget.catalogApi,
                );
                if (constraints.maxWidth >= 720) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: nearby),
                      const SizedBox(width: 20),
                      Expanded(flex: 6, child: catalog),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    nearby,
                    const SizedBox(height: 20),
                    catalog,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationBar extends StatelessWidget {
  const _LocationBar({
    required this.area,
    required this.onTap,
    required this.brand,
  });

  final String? area;
  final VoidCallback onTap;
  final PinjeminColors brand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasArea = area != null;

    return Material(
      color: brand.fieldFill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                hasArea ? Icons.location_on : Icons.location_on_outlined,
                size: 20,
                color: colors.onSurface,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  area ?? 'Pilih lokasi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: hasArea ? FontWeight.w600 : FontWeight.w500,
                    color: hasArea ? colors.onSurface : brand.mutedText,
                  ),
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: brand.mutedText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutPill extends StatelessWidget {
  const _ShortcutPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: colors.onSurface),
              const SizedBox(width: 7),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
