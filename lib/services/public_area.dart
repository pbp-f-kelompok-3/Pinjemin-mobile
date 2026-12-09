import 'package:latlong2/latlong.dart';

import 'route_service.dart';

class _PublicZone {
  const _PublicZone(this.label, this.center, this.radiusMeters);

  final String label;
  final LatLng center;
  final double radiusMeters;
}

const _campusOrigin = LatLng(-6.3621, 106.8279);

/// Zona publik di sekitar Kampus UI Depok & sekitarnya.
/// Hanya memetakan koordinat perkiraan (3 desimal) ke nama kawasan/kelurahan
/// publik tanpa pernah menampilkan nama kost atau alamat privat pemilik.
const _publicZones = <_PublicZone>[
  _PublicZone('Kutek UI', LatLng(-6.3646, 106.8235), 750),
  _PublicZone('Barel UI', LatLng(-6.3708, 106.8339), 650),
  _PublicZone('Kukusan, Beji', LatLng(-6.3688, 106.8206), 1000),
  _PublicZone('Pondok Cina', LatLng(-6.3690, 106.8323), 950),
  _PublicZone('Kampus UI Depok', LatLng(-6.3645, 106.8286), 1300),
  _PublicZone('Srengseng Sawah', LatLng(-6.3568, 106.8229), 1500),
  _PublicZone('Margonda, Depok', LatLng(-6.3730, 106.8345), 2200),
  _PublicZone('Beji, Depok', LatLng(-6.3750, 106.8180), 2600),
  _PublicZone('Jagakarsa, Jakarta Selatan', LatLng(-6.3350, 106.8230), 3000),
];

/// Mengonversi titik koordinat perkiraan menjadi nama area publik yang aman.
String resolvePublicAreaFromPoint(LatLng point) {
  String? bestLabel;
  var bestDistance = double.infinity;
  for (final zone in _publicZones) {
    final dist = haversineMeters(point, zone.center);
    if (dist <= zone.radiusMeters && dist < bestDistance) {
      bestDistance = dist;
      bestLabel = zone.label;
    }
  }
  if (bestLabel != null) return bestLabel;
  if (haversineMeters(point, _campusOrigin) <= 6500) {
    return 'Sekitar Kampus UI';
  }
  return 'Area perkiraan tersedia';
}
