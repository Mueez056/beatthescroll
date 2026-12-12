import 'package:flutter/material.dart';

import '../../core/utils/geo.dart';

enum PlaceCategory {
  library('Libraries', Icons.local_library_rounded),
  studyCentre('Study centres', Icons.school_rounded),
  cafe('Cafés', Icons.local_cafe_rounded);

  const PlaceCategory(this.label, this.icon);
  final String label;
  final IconData icon;

  String get singular => switch (this) {
        PlaceCategory.library => 'Library',
        PlaceCategory.studyCentre => 'Study centre',
        PlaceCategory.cafe => 'Café',
      };
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.lat,
    required this.lon,
    this.address,
    this.openingHours,
    this.website,
    this.phone,
    this.hasWifi,
    this.wheelchair,
    this.distanceMeters,
  });

  final String id;
  final String name;
  final PlaceCategory category;
  final double lat;
  final double lon;
  final String? address;
  final String? openingHours;
  final String? website;
  final String? phone;
  final bool? hasWifi;
  final bool? wheelchair;
  final double? distanceMeters;

  /// Distance is always computed locally with the Haversine formula so it is
  /// consistent across providers (some APIs don't return a distance).
  Place withDistanceFrom(double userLat, double userLon) => copyWith(
        distanceMeters: haversineMeters(userLat, userLon, lat, lon),
      );

  Place copyWith({double? distanceMeters}) => Place(
        id: id,
        name: name,
        category: category,
        lat: lat,
        lon: lon,
        address: address,
        openingHours: openingHours,
        website: website,
        phone: phone,
        hasWifi: hasWifi,
        wheelchair: wheelchair,
        distanceMeters: distanceMeters ?? this.distanceMeters,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'category': category.name,
        'lat': lat,
        'lon': lon,
        'address': address,
        'openingHours': openingHours,
        'website': website,
        'phone': phone,
        'hasWifi': hasWifi,
        'wheelchair': wheelchair,
      };

  factory Place.fromMap(String id, Map<String, dynamic> m) => Place(
        id: id,
        name: m['name'] as String? ?? 'Unnamed place',
        category: PlaceCategory.values.asNameMap()[m['category']] ?? PlaceCategory.library,
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lon: (m['lon'] as num?)?.toDouble() ?? 0,
        address: m['address'] as String?,
        openingHours: m['openingHours'] as String?,
        website: m['website'] as String?,
        phone: m['phone'] as String?,
        hasWifi: m['hasWifi'] as bool?,
        wheelchair: m['wheelchair'] as bool?,
      );
}
