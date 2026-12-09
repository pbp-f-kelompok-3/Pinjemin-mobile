import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../models/location.dart';

const campusCenter = LatLng(-6.3621, 106.8279);
const _routeBlue = Color(0xFF2563EB);

class LocationMap extends StatefulWidget {
  const LocationMap({
    super.key,
    required this.initialCenter,
    this.onPointSelected,
    this.initialZoom = 15,
    this.height = 280,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.preview = false,
    this.point,
    this.radiusMeters,
    this.items = const [],
    this.originPoint,
    this.originLabel,
    this.destinationLabel,
    this.routePoints = const [],
    this.interactiveRoute = false,
  });

  final LatLng initialCenter;
  final ValueChanged<LatLng>? onPointSelected;
  final double initialZoom;
  final double height;
  final BorderRadius borderRadius;
  final bool preview;
  final LatLng? point;
  final double? radiusMeters;
  final List<NearbyItem> items;
  final LatLng? originPoint;
  final String? originLabel;
  final String? destinationLabel;
  final List<LatLng> routePoints;
  final bool interactiveRoute;

  @override
  State<LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends State<LocationMap> {
  final MapController _controller = MapController();

  List<LatLng> get _fitPoints => [
    ...widget.routePoints,
    if (widget.originPoint case final origin?) origin,
    if (widget.point case final dest?) dest,
  ];

  CameraFit? _computeCameraFit() {
    final pts = _fitPoints;
    if (pts.length < 2) return null;
    final bounds = LatLngBounds.fromPoints(pts);
    final latSpan = (bounds.north - bounds.south).abs();
    final lngSpan = (bounds.east - bounds.west).abs();
    if (latSpan < 0.0004 && lngSpan < 0.0004) return null;
    return CameraFit.bounds(
      bounds: bounds,
      padding: const EdgeInsets.fromLTRB(44, 56, 44, 42),
      maxZoom: 17,
    );
  }

  void _zoomBy(double delta) {
    final camera = _controller.camera;
    final targetZoom = (camera.zoom + delta).clamp(4.0, 19.0);
    _controller.move(camera.center, targetZoom);
  }

  void _recenter() {
    final fit = _computeCameraFit();
    if (fit != null) {
      _controller.fitCamera(fit);
    } else {
      _controller.move(widget.point ?? widget.initialCenter, widget.initialZoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tileLayer = TileLayer(
      urlTemplate: const String.fromEnvironment(
        'OSM_TILE_URL',
        defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      ),
      userAgentPackageName: 'id.ac.ui.pbp.pinjemin',
      panBuffer: 0,
    );
    final cameraFit = _computeCameraFit();
    final allowPanZoom = widget.interactiveRoute || !widget.preview;

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: widget.initialCenter,
                initialZoom: widget.initialZoom,
                initialCameraFit: cameraFit,
                minZoom: 4,
                maxZoom: 19,
                backgroundColor: colors.surfaceContainer,
                interactionOptions: InteractionOptions(
                  flags: allowPanZoom
                      ? InteractiveFlag.all & ~InteractiveFlag.rotate
                      : InteractiveFlag.none,
                ),
                onTap: (_, selected) => widget.onPointSelected?.call(selected),
              ),
              children: [
                if (isDark)
                  ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      -0.82, 0, 0, 0, 225,
                      0, -0.82, 0, 0, 225,
                      0, 0, -0.82, 0, 225,
                      0, 0, 0, 1, 0,
                    ]),
                    child: tileLayer,
                  )
                else
                  tileLayer,
                if (widget.point case final center?)
                  if (widget.radiusMeters case final meters?)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: center,
                          radius: meters,
                          useRadiusInMeter: true,
                          color: colors.primary.withValues(alpha: 0.16),
                          borderColor: colors.primary.withValues(alpha: 0.72),
                          borderStrokeWidth: 1.8,
                        ),
                      ],
                    ),
                if (widget.routePoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: widget.routePoints,
                        strokeWidth: 8.0,
                        color: isDark
                            ? const Color(0xFF0F172A).withValues(alpha: 0.9)
                            : Colors.white.withValues(alpha: 0.95),
                      ),
                      Polyline(
                        points: widget.routePoints,
                        strokeWidth: 4.8,
                        color: _routeBlue,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    for (final item in widget.items)
                      Marker(
                        point: item.point,
                        child: Tooltip(
                          message: item.name,
                          child: Icon(
                            Icons.place,
                            color: colors.error,
                            size: 29,
                          ),
                        ),
                      ),
                    if (widget.originPoint case final origin?)
                      Marker(
                        point: origin,
                        width: 112,
                        height: 58,
                        alignment: Alignment.bottomCenter,
                        child: _UserOriginMarker(
                          label: widget.originLabel ?? 'Lokasimu',
                        ),
                      ),
                    if (widget.point case final selected?)
                      if (widget.destinationLabel case final destLabel?)
                        Marker(
                          point: selected,
                          width: 124,
                          height: 64,
                          alignment: Alignment.bottomCenter,
                          child: _DestinationItemMarker(
                            label: destLabel,
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                          ),
                        )
                      else
                        Marker(
                          point: selected,
                          child: widget.preview
                              ? Center(
                                  child: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: colors.primary,
                                    foregroundColor: colors.onPrimary,
                                    child: const Icon(
                                      Icons.location_on,
                                      size: 21,
                                    ),
                                  ),
                                )
                              : Icon(
                                  Icons.my_location,
                                  color: colors.tertiary,
                                  size: 31,
                                ),
                        ),
                  ],
                ),
                RichAttributionWidget(
                  showFlutterMapAttribution: false,
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
            if (widget.interactiveRoute)
              Positioned(
                top: 10,
                right: 10,
                child: Material(
                  color: colors.surface.withValues(alpha: 0.94),
                  elevation: 2,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MapControlButton(
                        icon: Icons.add,
                        tooltip: 'Perbesar peta',
                        onPressed: () => _zoomBy(1),
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.outlineVariant,
                      ),
                      _MapControlButton(
                        icon: Icons.remove,
                        tooltip: 'Perkecil peta',
                        onPressed: () => _zoomBy(-1),
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.outlineVariant,
                      ),
                      _MapControlButton(
                        icon: Icons.fit_screen_outlined,
                        tooltip: 'Sesuaikan rute',
                        onPressed: _recenter,
                      ),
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

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }
}

class _UserOriginMarker extends StatelessWidget {
  const _UserOriginMarker({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: _routeBlue,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _routeBlue.withValues(alpha: 0.24),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: _routeBlue,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _DestinationItemMarker extends StatelessWidget {
  const _DestinationItemMarker({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF141414), width: 2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x38000000),
                blurRadius: 5,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.inventory_2_rounded,
            size: 16,
            color: foregroundColor,
          ),
        ),
      ],
    );
  }
}
