import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../catalog/catalog_api.dart';
import '../../catalog/catalog_detail.dart';
import '../../models/location.dart';
import '../../services/auth_service.dart';
import '../../services/device_location.dart';
import '../../services/location_api.dart';
import 'location_map.dart';

class NearbyItemsSection extends StatefulWidget {
  const NearbyItemsSection({
    super.key,
    required this.api,
    this.catalogApi,
    this.position,
    this.onPositionUpdated,
  });

  final LocationApi api;
  final CatalogApi? catalogApi;
  final LatLng? position;
  final ValueChanged<LatLng>? onPositionUpdated;

  @override
  State<NearbyItemsSection> createState() => _NearbyItemsSectionState();
}

class _NearbyItemsSectionState extends State<NearbyItemsSection>
    with AutomaticKeepAliveClientMixin {
  LatLng? _position;
  int _radius = 1;
  bool _loading = false;
  List<NearbyItem>? _items;
  String? _error;

  late final CatalogApi _catalogApi;
  late final bool _ownsCatalogApi;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _ownsCatalogApi = widget.catalogApi == null;
    _catalogApi = widget.catalogApi ?? CatalogApi();
    _position = widget.position;
    if (_position != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search();
      });
    }
  }

  @override
  void dispose() {
    if (_ownsCatalogApi) _catalogApi.close();
    super.dispose();
  }

  @override
  void didUpdateWidget(NearbyItemsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.position != oldWidget.position && widget.position != _position) {
      _position = widget.position;
      if (_position != null) {
        _search();
      } else {
        setState(() {
          _items = null;
          _error = null;
        });
      }
    }
  }

  Future<void> _search({bool refreshPosition = false}) async {
    setState(() {
      _loading = true;
      _items = null;
      _error = null;
    });
    try {
      final point = refreshPosition || _position == null
          ? await currentDeviceLocation()
          : _position!;
      if (!mounted) return;
      setState(() => _position = point);
      widget.onPositionUpdated?.call(point);
      final items = await widget.api.nearby(point, _radius);
      if (mounted) setState(() => _items = items);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Lokasi belum dapat dideteksi. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = _items;
    final unlocked = _position != null;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Barang di dekatmu',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unlocked
                          ? 'Menampilkan barang dalam radius $_radius km.'
                          : 'Nyalakan lokasi untuk membuka peta sekitar.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (unlocked)
                IconButton(
                  onPressed:
                      _loading ? null : () => _search(refreshPosition: true),
                  icon: const Icon(Icons.my_location, size: 20),
                  tooltip: 'Perbarui lokasi',
                ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              child: !unlocked
                  ? Column(
                      key: const ValueKey('locked'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LockedMapPreview(
                          loading: _loading,
                          onUnlock: () => _search(refreshPosition: true),
                        ),
                        if (_error case final error?) ...[
                          const SizedBox(height: 10),
                          Text(
                            error,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.error,
                            ),
                          ),
                        ],
                      ],
                    )
                  : Column(
                      key: const ValueKey('unlocked'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(value: 1, label: Text('1 km')),
                              ButtonSegment(value: 2, label: Text('2 km')),
                            ],
                            selected: {_radius},
                            onSelectionChanged: _loading
                                ? null
                                : (selection) {
                                    setState(() => _radius = selection.single);
                                    _search();
                                  },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.my_location,
                                  size: 14,
                                  color: colors.tertiary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Lokasimu',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.place,
                                  size: 15,
                                  color: colors.error,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Barang terdekat',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LocationMap(
                          key: ValueKey((_position, _radius)),
                          initialCenter: _position!,
                          initialZoom: _radius >= 2 ? 13 : 14,
                          point: _position,
                          radiusMeters: _radius * 1000.0,
                          items: items ?? const [],
                          height: 240,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(14),
                          ),
                        ),
                        if (_loading) ...[
                          const SizedBox(height: 8),
                          const LinearProgressIndicator(),
                        ],
                        if (_error case final error?) ...[
                          const SizedBox(height: 8),
                          Text(error, style: TextStyle(color: colors.error)),
                        ],
                        if (items != null) ...[
                          const SizedBox(height: 10),
                          if (items.isEmpty)
                            Text(
                              'Belum ada barang dalam radius $_radius km.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            )
                          else ...[
                            Text(
                              'Lokasi barang di peta hanya perkiraan.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            for (final item in items)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                onTap: item.id == null
                                    ? null
                                    : () => Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (_) => CatalogDetail(
                                            api: _catalogApi,
                                            id: item.id!,
                                          ),
                                        ),
                                      ),
                                leading: const Icon(Icons.place_outlined),
                                title: Text(item.name),
                                subtitle: Text(
                                  '${item.area} · ${item.distanceKm.toStringAsFixed(2)} km',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      item.price,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (item.id != null) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.chevron_right,
                                        size: 18,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ],
                    ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

class _LockedMapPreview extends StatelessWidget {
  const _LockedMapPreview({
    required this.loading,
    required this.onUnlock,
  });

  final bool loading;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.28,
              child: IgnorePointer(
                child: const LocationMap(
                  initialCenter: campusCenter,
                  initialZoom: 14,
                  height: 220,
                  borderRadius: BorderRadius.zero,
                  preview: true,
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 204),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.72),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 21,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Lokasi belum aktif',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Aktifkan lokasi untuk melihat jarak barang terdekat.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: loading ? null : onUnlock,
                    icon: loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location, size: 18),
                    label: Text(
                      loading ? 'Mendeteksi lokasi…' : 'Gunakan lokasi saya',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
