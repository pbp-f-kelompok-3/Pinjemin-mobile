import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../catalog/catalog_api.dart';
import '../catalog/catalog_section.dart';
import '../services/auth_service.dart';
import '../services/device_location.dart';
import '../services/location_api.dart';
import '../services/session_provider.dart';
import '../widgets/left_drawer.dart';
import '../widgets/pinjemin_app_bar.dart';
import 'lokasi/nearby_items_section.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.catalogApi});

  final CatalogApi? catalogApi;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final LocationApi _locationApi;
  final _catalog = GlobalKey<CatalogSectionState>();
  String? _area;
  DateTime? _detectedAt;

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

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: const PinjeminAppBar(),
      drawer: const LeftDrawer(current: 'Beranda'),
      body: RefreshIndicator(
        onRefresh: () async {
          await _catalog.currentState?.refresh();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: Text(
                  _area ?? 'Pilih lokasi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.keyboard_arrow_down),
                onTap: _showLocation,
              ),
            ),
            const SizedBox(height: 24),
            if (session.isLoggedIn) ...[
              Text(
                'Halo, ${session.profile?.firstName ?? ''}',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                session.isSeller
                    ? 'Kamu sedang di mode Minjemin.'
                    : 'Kamu sedang di mode Minjem.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
            ],
            NearbyItemsSection(api: _locationApi),
            const SizedBox(height: 24),
            CatalogSection(key: _catalog, api: widget.catalogApi),
          ],
        ),
      ),
    );
  }
}
