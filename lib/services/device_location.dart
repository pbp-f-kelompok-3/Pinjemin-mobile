import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'auth_service.dart';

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
    return LatLng(position.latitude, position.longitude);
  } on TimeoutException {
    throw const ApiException('Deteksi lokasi terlalu lama. Coba lagi.');
  }
}
