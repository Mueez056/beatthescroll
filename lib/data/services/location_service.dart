import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/errors/app_exception.dart';

/// Wraps geolocator and converts every failure mode into a typed
/// [AppException] the UI can react to with the right recovery action.
class LocationService {
  Future<Position> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const AppException(
        'Location services are turned off. Turn on GPS to find study places near you.',
        kind: FailureKind.locationServiceDisabled,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const AppException(
        'Location permission was denied. We only use your location to find nearby study places.',
        kind: FailureKind.locationDenied,
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const AppException(
        'Location permission is permanently denied. Enable it from app settings to see nearby places.',
        kind: FailureKind.locationDeniedForever,
      );
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      // Indoors the GPS fix can time out — fall back to the last known fix.
      final last = kIsWeb ? null : await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      throw const AppException(
        'Couldn\'t get a GPS fix. Move near a window or try again.',
        kind: FailureKind.locationServiceDisabled,
      );
    }
  }

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
  Future<void> openAppSettings() => Geolocator.openAppSettings();
}
