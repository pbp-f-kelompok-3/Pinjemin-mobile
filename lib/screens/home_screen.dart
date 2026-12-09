import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../catalog/catalog_api.dart';
import '../catalog/catalog_section.dart';
import '../main.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/device_location.dart';
import '../services/location_api.dart';
import '../services/private_request.dart';
import '../services/session_provider.dart';
import '../widgets/left_drawer.dart';
import '../widgets/pinjemin_app_bar.dart';
import 'barang/daftar_barang_page.dart';
import 'barang/tambah_barang_page.dart';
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
    deviceLocationNotifier.addListener(_onSharedLocationChanged);
    final cached = cachedDeviceLocation;
    if (cached != null) {
      _position = cached;
      _detectedAt = DateTime.now();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncPosition(cached);
      });
    }
  }

  @override
  void dispose() {
    deviceLocationNotifier.removeListener(_onSharedLocationChanged);
    _locationApi.close();
    super.dispose();
  }

  void _onSharedLocationChanged() {
    final shared = deviceLocationNotifier.value;
    if (!mounted || shared == null || shared == _position) return;
    _syncPosition(shared);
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

    final isSeller = session.isLoggedIn && session.isSeller;
    final badgeBg = isSeller ? colors.secondary : colors.primary;
    final badgeFg = isSeller ? colors.primary : colors.onPrimary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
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
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      onTap: _switchingMode ? null : _toggleMode,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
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
                                  color: badgeFg,
                                ),
                              )
                            else
                              Icon(
                                isSeller
                                    ? Icons.storefront_outlined
                                    : Icons.shopping_bag_outlined,
                                size: 15,
                                color: badgeFg,
                              ),
                            const SizedBox(width: 5),
                            Text(
                              isSeller ? 'Mode Minjemin' : 'Mode Minjem',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: badgeFg,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 15,
                              color: badgeFg,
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
                isSeller
                    ? 'Kelola barang sewaan, titik jemput, dan pesanan masuk.'
                    : 'Temukan barang sewaan di sekitar kampus atau pantau pesananmu.',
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
                children: isSeller
                    ? [
                        _ShortcutPill(
                          icon: Icons.move_to_inbox_outlined,
                          label: 'Pesanan masuk',
                          onTap: () => _openPrivatePage(
                            const DaftarTransaksiPage(initialIncoming: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.inventory_2_outlined,
                          label: 'Barang saya',
                          onTap: () =>
                              _openPrivatePage(const DaftarBarangPage()),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.location_on_outlined,
                          label: 'Lokasi jemput',
                          onTap: () =>
                              _openPrivatePage(const SavedLocationsPage()),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.search_rounded,
                          label: 'Jelajahi barang',
                          onTap: () => _openPage(const BrowsePage()),
                        ),
                      ]
                    : [
                        _ShortcutPill(
                          icon: Icons.search_rounded,
                          label: 'Jelajahi barang',
                          onTap: () => _openPage(const BrowsePage()),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.receipt_long_outlined,
                          label: 'Pesanan saya',
                          onTap: () => _openPrivatePage(
                            const DaftarTransaksiPage(initialIncoming: false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.location_on_outlined,
                          label: 'Lokasi saya',
                          onTap: () =>
                              _openPrivatePage(const SavedLocationsPage()),
                        ),
                        const SizedBox(width: 8),
                        _ShortcutPill(
                          icon: Icons.inventory_2_outlined,
                          label: 'Barang saya',
                          onTap: () =>
                              _openPrivatePage(const DaftarBarangPage()),
                        ),
                      ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: isSeller && session.profile != null
                    ? Padding(
                        key: const ValueKey('seller-workspace'),
                        padding: const EdgeInsets.only(top: 18),
                        child: _SellerWorkspaceCard(
                          profile: session.profile!,
                          brand: brand,
                          onAddItem: () =>
                              _openPrivatePage(const TambahBarangPage()),
                          onMyItems: () =>
                              _openPrivatePage(const DaftarBarangPage()),
                          onIncomingOrders: () => _openPrivatePage(
                            const DaftarTransaksiPage(initialIncoming: true),
                          ),
                          onLocations: () =>
                              _openPrivatePage(const SavedLocationsPage()),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('renter-workspace')),
              ),
            ),
            const SizedBox(height: 20),
            if (isSeller) ...[
              Text(
                'Katalog & sekitar kampus',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final nearby = NearbyItemsSection(
                  api: _locationApi,
                  catalogApi: widget.catalogApi,
                  position: _position,
                  onPositionUpdated: _syncPosition,
                );
                final catalog = CatalogSection(
                  key: _catalog,
                  api: widget.catalogApi,
                );
                if (constraints.maxWidth >= 840) {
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

class _SellerWorkspaceCard extends StatelessWidget {
  const _SellerWorkspaceCard({
    required this.profile,
    required this.brand,
    required this.onAddItem,
    required this.onMyItems,
    required this.onIncomingOrders,
    required this.onLocations,
  });

  final Profile profile;
  final PinjeminColors brand;
  final VoidCallback onAddItem;
  final VoidCallback onMyItems;
  final VoidCallback onIncomingOrders;
  final VoidCallback onLocations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rep = profile.reputation;
    final repText = rep.hasActivity
        ? 'Rating ${rep.rating?.toStringAsFixed(1) ?? '-'} · ${rep.doneCount} selesai'
        : 'Siap menerima penyewa di sekitar UI';

    return Container(
      decoration: BoxDecoration(
        color: brand.softYellow.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 19,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dasbor Minjemin',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      repText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: brand.warmText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SellerActionTile(
                  icon: Icons.add_circle_outline,
                  label: 'Sewakan',
                  onTap: onAddItem,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SellerActionTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Inventaris',
                  onTap: onMyItems,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SellerActionTile(
                  icon: Icons.move_to_inbox_outlined,
                  label: 'Pesanan',
                  onTap: onIncomingOrders,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onLocations,
            icon: const Icon(Icons.location_on_outlined, size: 18),
            label: const Text('Kelola titik penjemputan'),
          ),
        ],
      ),
    );
  }
}

class _SellerActionTile extends StatelessWidget {
  const _SellerActionTile({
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
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: colors.onSurface),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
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

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: hasArea ? colors.secondary : brand.softYellow,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    hasArea ? Icons.location_on : Icons.my_location_outlined,
                    size: 19,
                    color: hasArea ? colors.primary : colors.onSurface,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LOKASI KAMU',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: brand.mutedText,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        area ?? 'Pilih lokasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: brand.fieldFill,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hasArea ? 'Ubah' : 'Atur',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: colors.onSurface,
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
