import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../catalog/catalog_models.dart';
import '../../services/auth_service.dart';
import '../../services/device_location.dart';
import '../../services/route_service.dart';
import 'location_map.dart';

/// Kartu peta titik lokasi penjemputan lengkap dengan aktivasi lokasi otomatis,
/// penanda Lokasimu vs Lokasi Barang, garis shortest path (OSRM + Dijkstra),
/// dan petunjuk arah langkah demi langkah. Dipakai di Detail Barang dan
/// Detail Transaksi.
class PickupRouteCard extends StatefulWidget {
  const PickupRouteCard({
    super.key,
    required this.pickupMap,
    this.areaTitle,
    this.title = 'Titik Lokasi Penjemputan',
    required this.autoActivateLocation,
    this.locateUser,
    this.loadRoute,
  });

  final CatalogPickupMap pickupMap;
  final String? areaTitle;
  final String title;
  final bool autoActivateLocation;
  final Future<LatLng> Function()? locateUser;
  final Future<ShortestRoute> Function(LatLng origin, LatLng destination)?
  loadRoute;

  @override
  State<PickupRouteCard> createState() => _PickupRouteCardState();
}

class _PickupRouteCardState extends State<PickupRouteCard> {
  static const _routeBlue = Color(0xFF2563EB);
  late final RouteService _routeService = RouteService();
  LatLng? _userLocation;
  ShortestRoute? _route;
  bool _locating = false;
  bool _routing = false;
  String? _locationError;
  bool _gpsDisabled = false;
  bool _stepsExpanded = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.autoActivateLocation) {
      final cached = widget.locateUser == null ? cachedDeviceLocation : null;
      if (cached != null) {
        _userLocation = cached;
        _computeRoute(cached, widget.pickupMap.point);
      } else {
        _activateLocationAndRoute();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PickupRouteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickupMap.point != widget.pickupMap.point) {
      final current = _userLocation;
      if (current != null) {
        _computeRoute(current, widget.pickupMap.point);
      } else if (widget.autoActivateLocation) {
        _activateLocationAndRoute();
      }
    }
  }

  @override
  void dispose() {
    _routeService.close();
    super.dispose();
  }

  Future<void> _activateLocationAndRoute() async {
    final requestId = ++_requestId;
    setState(() {
      _locating = true;
      _locationError = null;
      _gpsDisabled = false;
    });
    try {
      final point = await (widget.locateUser ?? currentDeviceLocation)();
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _userLocation = point;
        _locating = false;
      });
      await _computeRoute(point, widget.pickupMap.point, requestId: requestId);
    } on ApiException catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _locating = false;
        _locationError = error.message;
        _gpsDisabled = error.message.toLowerCase().contains('layanan lokasi');
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _locating = false;
        _locationError =
            'Lokasi belum dapat dideteksi. Pastikan izin lokasi aktif, lalu coba lagi.';
      });
    }
  }

  Future<void> _computeRoute(
    LatLng origin,
    LatLng destination, {
    int? requestId,
  }) async {
    final activeId = requestId ?? ++_requestId;
    setState(() {
      _routing = true;
    });
    try {
      final route = await (widget.loadRoute ?? _routeService.findShortestPath)(
        origin,
        destination,
      );
      if (!mounted || activeId != _requestId) return;
      setState(() {
        _route = route;
        _routing = false;
      });
    } catch (_) {
      if (!mounted || activeId != _requestId) return;
      final fallback = RouteService.computeLocalDijkstraRoute(
        origin,
        destination,
      );
      setState(() {
        _route = fallback;
        _routing = false;
      });
    }
  }

  Future<void> _openGoogleMaps() async {
    final lat = widget.pickupMap.point.latitude;
    final lng = widget.pickupMap.point.longitude;
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$lat,$lng',
    });
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pickupMap = widget.pickupMap;
    final areaName = widget.areaTitle ?? 'Area perkiraan penjemputan';
    final route = _route;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 20,
                  color: colors.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              areaName,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MapLegendItem(
                  indicator: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: _routeBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                  label: 'Lokasimu',
                ),
                _MapLegendItem(
                  indicator: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF141414),
                        width: 1.5,
                      ),
                    ),
                  ),
                  label: 'Lokasi Barang',
                ),
                if (route != null)
                  _MapLegendItem(
                    indicator: Container(
                      width: 16,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: _routeBlue,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    label: 'Rute terpendek',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LocationMap(
              key: ValueKey(
                '${pickupMap.point.latitude},${pickupMap.point.longitude}_'
                '${_userLocation?.latitude},${_userLocation?.longitude}_'
                '${route?.points.length ?? 0}',
              ),
              initialCenter: pickupMap.point,
              initialZoom: 15,
              point: pickupMap.point,
              destinationLabel: 'Lokasi Barang',
              originPoint: _userLocation,
              originLabel: 'Lokasimu',
              routePoints: route?.points ?? const [],
              radiusMeters: pickupMap.isApproximate ? 250 : null,
              height: 250,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              interactiveRoute: true,
            ),
            const SizedBox(height: 12),
            if (_locating || _routing)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _locating
                            ? 'Mengaktifkan lokasimu untuk rute terpendek...'
                            : 'Menghitung rute terpendek menuju lokasi barang...',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (route != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _RouteMetricChip(
                                icon: Icons.route_outlined,
                                text: 'Jarak ${route.formattedDistance}',
                              ),
                              _RouteMetricChip(
                                icon: Icons.schedule_outlined,
                                text: route.formattedDuration,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _activateLocationAndRoute,
                          tooltip: 'Perbarui lokasi & rute',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.my_location, size: 18),
                        ),
                      ],
                    ),
                    if (route.steps.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () =>
                            setState(() => _stepsExpanded = !_stepsExpanded),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                _stepsExpanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _stepsExpanded
                                      ? 'Sembunyikan petunjuk arah'
                                      : 'Lihat petunjuk arah (${route.steps.length} langkah)',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_stepsExpanded) ...[
                        const Divider(height: 12),
                        for (var i = 0; i < route.steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: route.steps[i].isArrival
                                        ? colors.primary
                                        : colors.surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    route.steps[i].isArrival
                                        ? '●'
                                        : '${i + 1}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: route.steps[i].isArrival
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    route.steps[i].instruction,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                                if (route.steps[i].distanceMeters > 0) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    formatRouteDistance(
                                      route.steps[i].distanceMeters,
                                    ),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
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
            ] else if (_locationError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _locationError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _activateLocationAndRoute,
                          icon: const Icon(Icons.my_location, size: 16),
                          label: const Text('Aktifkan Lokasi & Rute'),
                        ),
                        if (_gpsDisabled)
                          OutlinedButton.icon(
                            onPressed: () async {
                              await openDeviceLocationSettings();
                            },
                            icon: const Icon(Icons.settings_outlined, size: 16),
                            label: const Text('Pengaturan Lokasi'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _activateLocationAndRoute,
                  icon: const Icon(Icons.alt_route, size: 18),
                  label: const Text('Tampilkan rute dari lokasimu'),
                ),
              ),
            const SizedBox(height: 10),
            if (pickupMap.isApproximate)
              Text(
                'Peta menampilkan area perkiraan barang. Titik dan alamat '
                'lengkap tersedia setelah pesanan dikonfirmasi, hanya untuk '
                'pemilik dan peminjam terkait.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'Titik lokasi lengkap tersedia untuk pemilik dan peminjam '
                'dengan pesanan terkonfirmasi.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _openGoogleMaps,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Buka di Google Maps'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapLegendItem extends StatelessWidget {
  const _MapLegendItem({required this.indicator, required this.label});

  final Widget indicator;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        indicator,
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RouteMetricChip extends StatelessWidget {
  const _RouteMetricChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.onSurface),
          const SizedBox(width: 5),
          Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
