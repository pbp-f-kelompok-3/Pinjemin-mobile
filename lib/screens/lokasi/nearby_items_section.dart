import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../models/location.dart';
import '../../services/auth_service.dart';
import '../../services/device_location.dart';
import '../../services/location_api.dart';
import 'location_map.dart';

class NearbyItemsSection extends StatefulWidget {
  const NearbyItemsSection({super.key, required this.api});

  final LocationApi api;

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

  @override
  bool get wantKeepAlive => true;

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
    final items = _items;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Barang di dekatmu', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              _position == null
                  ? 'Aktifkan lokasi untuk melihat jarak barang.'
                  : 'Posisi perangkat digunakan untuk menghitung jarak.',
            ),
            const SizedBox(height: 12),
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
                        if (_position != null) _search();
                      },
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _loading ? null : () => _search(refreshPosition: true),
              icon: const Icon(Icons.my_location),
              label: Text(
                _position == null ? 'Gunakan lokasi saya' : 'Perbarui lokasi',
              ),
            ),
            const SizedBox(height: 12),
            LocationMap(
              key: ValueKey(_position),
              initialCenter: _position ?? campusCenter,
              initialZoom: 14,
              point: _position,
              items: items ?? const [],
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error case final error?)
              Text(error, style: TextStyle(color: theme.colorScheme.error)),
            if (items != null) ...[
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text('Belum ada barang dalam radius $_radius km.')
              else ...[
                Text(
                  'Lokasi barang di peta hanya perkiraan.',
                  style: theme.textTheme.bodySmall,
                ),
                for (final item in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(item.name),
                    subtitle: Text(
                      '${item.area} · ${item.distanceKm.toStringAsFixed(2)} km',
                    ),
                    trailing: Text(item.price),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
