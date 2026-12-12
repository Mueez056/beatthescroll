import 'dart:math' as math;

/// Great-circle distance between two coordinates using the Haversine formula.
///
///   a = sin²(Δφ/2) + cos φ1 · cos φ2 · sin²(Δλ/2)
///   c = 2 · atan2(√a, √(1−a))
///   d = R · c
///
/// Returns metres.
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadius = 6371000.0; // metres
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadius * c;
}

double _rad(double deg) => deg * math.pi / 180;

/// "350 m" / "1.4 km"
String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0)} km';
}

/// Rough walking time at 5 km/h.
String walkingTime(double meters) {
  final minutes = (meters / 83.3).ceil();
  if (minutes < 60) return '$minutes min walk';
  return '${(minutes / 60).toStringAsFixed(1)} h walk';
}
