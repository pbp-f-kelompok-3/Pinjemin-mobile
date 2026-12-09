import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'auth_service.dart';

const _locationCacheTtl = Duration(minutes: 15);
LatLng? _cachedPoint;
DateTime? _cachedAt;

/// Notifier bersama agar aktivasi lokasi di satu halaman (Home, Nearby, atau
/// Detail Barang) otomatis tersinkron ke seluruh layar lain.
final ValueNotifier<LatLng?> deviceLocationNotifier = ValueNotifier<LatLng?>(
  null,
);

LatLng? get cachedDeviceLocation {
  final point = _cachedPoint;
  final at = _cachedAt;
  if (point == null || at == null) return null;
  if (DateTime.now().difference(at) >= _locationCacheTtl) {
    _cachedPoint = null;
    _cachedAt = null;
    deviceLocationNotifier.value = null;
    return null;
  }
  return point;
}

void cacheDeviceLocation(LatLng point) {
  _cachedPoint = point;
  _cachedAt = DateTime.now();
  if (deviceLocationNotifier.value != point) {
    deviceLocationNotifier.value = point;
  }
}

void clearCachedDeviceLocation() {
  _cachedPoint = null;
  _cachedAt = null;
  if (deviceLocationNotifier.value != null) {
    deviceLocationNotifier.value = null;
  }
}

Future<bool> openDeviceLocationSettings() =>
    Geolocator.openLocationSettings();

Future<LatLng> currentDeviceLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const ApiException(
      'Aktifkan layanan lokasi perangkat dan coba lagi.',
    );
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const ApiException(
      'Izin lokasi ditolak. Izinkan lokasi di pengaturan aplikasi, lalu coba lagi.',
    );
  }
  try {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    );
    final point = LatLng(position.latitude, position.longitude);
    cacheDeviceLocation(point);
    return point;
  } on TimeoutException {
    throw const ApiException('Deteksi lokasi terlalu lama. Coba lagi.');
  }
}
