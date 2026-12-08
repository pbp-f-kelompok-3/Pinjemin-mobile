import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../models/location.dart';

const campusCenter = LatLng(-6.3621, 106.8279);

class LocationMap extends StatelessWidget {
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

    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: initialZoom,
            minZoom: 4,
            maxZoom: 19,
            backgroundColor: colors.surfaceContainer,
            interactionOptions: InteractionOptions(
              flags: preview
                  ? InteractiveFlag.none
                  : InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onTap: (_, selected) => onPointSelected?.call(selected),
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
            if (point case final center?)
              if (radiusMeters case final meters?)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: center,
                      radius: meters,
                      useRadiusInMeter: true,
                      color: colors.primary.withValues(alpha: 0.18),
                      borderColor: colors.primary.withValues(alpha: 0.8),
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
            MarkerLayer(
              markers: [
                for (final item in items)
                  Marker(
                    point: item.point,
                    child: Tooltip(
                      message: item.name,
                      child: Icon(Icons.place, color: colors.error, size: 29),
                    ),
                  ),
                if (point case final selected?)
                  Marker(
                    point: selected,
                    child: preview
                        ? Center(
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              child: const Icon(Icons.location_on, size: 21),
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
      ),
    );
  }
}
