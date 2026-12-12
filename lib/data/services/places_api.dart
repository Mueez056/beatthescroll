import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../models/place.dart';

/// Contract every places provider implements. The rest of the app does not
/// know (or care) which API is behind it.
abstract interface class PlacesApi {
  String get providerName;

  Future<List<Place>> nearby({
    required double lat,
    required double lon,
    required int radiusMeters,
    required Set<PlaceCategory> categories,
  });
}

/// Picks Geoapify when a key is configured, otherwise key-less OpenStreetMap
/// services: Overpass first, with Nominatim as an automatic fallback because
/// the free public Overpass servers are sometimes down.
PlacesApi createPlacesApi(http.Client client) => AppConfig.hasGeoapifyKey
    ? FallbackPlacesApi([
        GeoapifyPlacesApi(client, AppConfig.geoapifyKey),
        NominatimPlacesApi(client),
      ])
    : FallbackPlacesApi([OverpassPlacesApi(client), NominatimPlacesApi(client)]);

/// Tries each provider in order and returns the first successful result.
class FallbackPlacesApi implements PlacesApi {
  FallbackPlacesApi(this._providers);
  final List<PlacesApi> _providers;

  @override
  String get providerName => 'OpenStreetMap contributors';

  @override
  Future<List<Place>> nearby({
    required double lat,
    required double lon,
    required int radiusMeters,
    required Set<PlaceCategory> categories,
  }) async {
    AppException? last;
    for (final p in _providers) {
      try {
        return await p.nearby(
          lat: lat,
          lon: lon,
          radiusMeters: radiusMeters,
          categories: categories,
        );
      } on AppException catch (e) {
        last = e;
      }
    }
    throw last!;
  }
}

const _timeout = Duration(seconds: 25);

Future<http.Response> _guard(
  Future<http.Response> Function() request, {
  Duration timeout = _timeout,
}) async {
  try {
    return await request().timeout(timeout);
  } on TimeoutException {
    throw const AppException('The places service took too long to respond. Please retry.',
        kind: FailureKind.api);
  } on http.ClientException {
    // The device may well be online; the server just couldn't be reached.
    throw const AppException(
        'Couldn\'t reach the places service. Check your connection and try again.',
        kind: FailureKind.api);
  }
}

Map<String, dynamic> _decode(http.Response res) {
  if (res.statusCode == 429) {
    throw const AppException('The places service is busy right now. Try again in a moment.',
        kind: FailureKind.api);
  }
  if (res.statusCode == 401 || res.statusCode == 403) {
    throw const AppException('The places API key was rejected.', kind: FailureKind.api);
  }
  if (res.statusCode != 200) {
    throw AppException('Places service error (${res.statusCode}). Please retry.',
        kind: FailureKind.api);
  }
  try {
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } on FormatException {
    throw const AppException('Received an unreadable response from the places service.',
        kind: FailureKind.api);
  }
}

// ======================================================================
// OpenStreetMap Overpass API — free, no key required.
// ======================================================================
class OverpassPlacesApi implements PlacesApi {
  OverpassPlacesApi(this._client);
  final http.Client _client;

  static const _endpoints = [
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  @override
  String get providerName => 'OpenStreetMap';

  /// The category is sent *inside the request* as OSM tag filters.
  static List<String> _filters(PlaceCategory c) => switch (c) {
        PlaceCategory.library => ['["amenity"="library"]'],
        PlaceCategory.studyCentre => [
            '["amenity"~"^(college|university|coworking_space|training|study_centre)\$"]',
            '["office"="coworking"]',
          ],
        PlaceCategory.cafe => ['["amenity"="cafe"]'],
      };

  @override
  Future<List<Place>> nearby({
    required double lat,
    required double lon,
    required int radiusMeters,
    required Set<PlaceCategory> categories,
  }) async {
    final around = '(around:$radiusMeters,$lat,$lon)';
    final parts = [
      for (final c in categories)
        for (final f in _filters(c)) 'nwr$f$around;',
    ].join();
    final query = '[out:json][timeout:25];($parts);out center tags 120;';

    // Public Overpass servers are often slow or briefly unreachable, so try
    // each mirror in turn with a short per-attempt timeout.
    AppException? lastError;
    for (final url in _endpoints) {
      try {
        final res = await _guard(
          () => _client.post(
            Uri.parse(url),
            headers: {'User-Agent': AppConfig.userAgent},
            body: {'data': query},
          ),
          timeout: const Duration(seconds: 8),
        );
        return _parse(_decode(res));
      } on AppException catch (e) {
        lastError = e;
      }
    }
    throw lastError!;
  }

  List<Place> _parse(Map<String, dynamic> json) {
    final elements = json['elements'];
    if (elements is! List) return const [];
    final places = <Place>[];
    for (final raw in elements) {
      if (raw is! Map<String, dynamic>) continue;
      final tags = (raw['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
      final name = (tags['name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue; // unnamed POIs are not useful

      final center = raw['center'] as Map<String, dynamic>?;
      final lat = (raw['lat'] ?? center?['lat']) as num?;
      final lon = (raw['lon'] ?? center?['lon']) as num?;
      if (lat == null || lon == null) continue;

      places.add(Place(
        id: 'osm-${raw['type']}-${raw['id']}',
        name: name,
        category: _categoryOf(tags),
        lat: lat.toDouble(),
        lon: lon.toDouble(),
        address: _address(tags),
        openingHours: tags['opening_hours'] as String?,
        website: (tags['website'] ?? tags['contact:website']) as String?,
        phone: (tags['phone'] ?? tags['contact:phone']) as String?,
        hasWifi: switch (tags['internet_access']) {
          'wlan' || 'yes' || 'wifi' || 'terminal' => true,
          'no' => false,
          _ => null,
        },
        wheelchair: switch (tags['wheelchair']) {
          'yes' || 'designated' => true,
          'no' => false,
          _ => null,
        },
      ));
    }
    return places;
  }

  static PlaceCategory _categoryOf(Map<String, dynamic> tags) => switch (tags['amenity']) {
        'library' => PlaceCategory.library,
        'cafe' => PlaceCategory.cafe,
        _ => PlaceCategory.studyCentre,
      };

  static String? _address(Map<String, dynamic> t) {
    if (t['addr:full'] is String) return t['addr:full'] as String;
    final street = [t['addr:housenumber'], t['addr:street']].whereType<String>().join(' ');
    final parts = [
      if (street.isNotEmpty) street,
      t['addr:suburb'],
      t['addr:city'],
    ].whereType<String>().where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(', ');
  }
}

// ======================================================================
// Geoapify Places API — used when GEOAPIFY_KEY is provided at build time.
// ======================================================================
class GeoapifyPlacesApi implements PlacesApi {
  GeoapifyPlacesApi(this._client, this._apiKey);
  final http.Client _client;
  final String _apiKey;

  @override
  String get providerName => 'Geoapify';

  static const _categoryCodes = {
    PlaceCategory.library: ['education.library'],
    PlaceCategory.studyCentre: ['education.college', 'education.university'],
    PlaceCategory.cafe: ['catering.cafe'],
  };

  @override
  Future<List<Place>> nearby({
    required double lat,
    required double lon,
    required int radiusMeters,
    required Set<PlaceCategory> categories,
  }) async {
    final uri = Uri.https('api.geoapify.com', '/v2/places', {
      'categories': [for (final c in categories) ..._categoryCodes[c]!].join(','),
      'filter': 'circle:$lon,$lat,$radiusMeters',
      'bias': 'proximity:$lon,$lat',
      'limit': '80',
      'apiKey': _apiKey,
    });
    final json = _decode(await _guard(() => _client.get(uri)));
    final features = json['features'];
    if (features is! List) return const [];

    final places = <Place>[];
    for (final f in features) {
      final p = (f is Map ? f['properties'] : null) as Map<String, dynamic>?;
      if (p == null) continue;
      final name = (p['name'] as String?)?.trim();
      final lat = p['lat'] as num?;
      final lon = p['lon'] as num?;
      if (name == null || name.isEmpty || lat == null || lon == null) continue;
      final cats = (p['categories'] as List?)?.cast<String>() ?? const [];
      final facilities = p['facilities'] as Map<String, dynamic>?;
      places.add(Place(
        id: 'gpf-${p['place_id']}'.replaceAll('/', '_'),
        name: name,
        category: cats.contains('education.library')
            ? PlaceCategory.library
            : cats.any((c) => c.startsWith('catering'))
                ? PlaceCategory.cafe
                : PlaceCategory.studyCentre,
        lat: lat.toDouble(),
        lon: lon.toDouble(),
        address: (p['address_line2'] ?? p['formatted']) as String?,
        openingHours: p['opening_hours'] as String?,
        website: p['website'] as String?,
        phone: (p['contact'] as Map?)?['phone'] as String?,
        hasWifi: facilities?['internet_access'] as bool?,
        wheelchair: facilities?['wheelchair'] as bool?,
      ));
    }
    return places;
  }
}

// ======================================================================
// OpenStreetMap Nominatim search — free, no key, used as a fallback.
// Searches a bounding box around the user and returns extra tags.
// ======================================================================
class NominatimPlacesApi implements PlacesApi {
  NominatimPlacesApi(this._client);
  final http.Client _client;

  @override
  String get providerName => 'OpenStreetMap';

  /// Search phrases per category (Nominatim has no OR operator).
  static const _queries = {
    PlaceCategory.library: ['library'],
    PlaceCategory.studyCentre: ['university', 'college'],
    PlaceCategory.cafe: ['cafe'],
  };

  @override
  Future<List<Place>> nearby({
    required double lat,
    required double lon,
    required int radiusMeters,
    required Set<PlaceCategory> categories,
  }) async {
    final dLat = radiusMeters / 111320;
    final dLon = radiusMeters / (111320 * math.cos(lat * math.pi / 180));
    final viewbox = '${lon - dLon},${lat + dLat},${lon + dLon},${lat - dLat}';

    final places = <String, Place>{};
    var first = true;
    for (final category in categories) {
      for (final q in _queries[category]!) {
        // Nominatim's usage policy: at most one request per second.
        if (!first) await Future<void>.delayed(const Duration(milliseconds: 1100));
        first = false;
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
          'q': q,
          'format': 'jsonv2',
          'limit': '40',
          'bounded': '1',
          'viewbox': viewbox,
          'addressdetails': '1',
          'extratags': '1',
          'accept-language': 'en',
        });
        final res = await _guard(
          () => _client.get(uri, headers: {'User-Agent': AppConfig.userAgent}),
          timeout: const Duration(seconds: 15),
        );
        for (final p in _parse(res, category)) {
          places[p.id] = p;
        }
      }
    }
    return places.values.toList();
  }

  List<Place> _parse(http.Response res, PlaceCategory category) {
    if (res.statusCode == 429) {
      throw const AppException('The places service is busy right now. Try again in a moment.',
          kind: FailureKind.api);
    }
    if (res.statusCode != 200) {
      throw AppException('Places service error (${res.statusCode}). Please retry.',
          kind: FailureKind.api);
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw const AppException('Received an unreadable response from the places service.',
          kind: FailureKind.api);
    }
    if (json is! List) return const [];

    final out = <Place>[];
    for (final raw in json) {
      if (raw is! Map<String, dynamic>) continue;
      final name = (raw['name'] as String?)?.trim();
      final lat = double.tryParse('${raw['lat']}');
      final lon = double.tryParse('${raw['lon']}');
      if (name == null || name.isEmpty || lat == null || lon == null) continue;
      final tags = (raw['extratags'] as Map?)?.cast<String, dynamic>() ?? const {};
      final addr = (raw['address'] as Map?)?.cast<String, dynamic>() ?? const {};
      final parts = [
        addr['house_number'] == null
            ? addr['road']
            : '${addr['house_number']} ${addr['road'] ?? ''}'.trim(),
        addr['suburb'],
        addr['city'] ?? addr['town'] ?? addr['village'],
      ].whereType<String>().where((s) => s.isNotEmpty).toList();

      out.add(Place(
        id: 'osm-${raw['osm_type']}-${raw['osm_id']}',
        name: name,
        category: category,
        lat: lat,
        lon: lon,
        address: parts.isEmpty ? null : parts.join(', '),
        openingHours: tags['opening_hours'] as String?,
        website: (tags['website'] ?? tags['contact:website']) as String?,
        phone: (tags['phone'] ?? tags['contact:phone']) as String?,
        hasWifi: switch (tags['internet_access']) {
          'wlan' || 'yes' || 'wifi' || 'terminal' => true,
          'no' => false,
          _ => null,
        },
        wheelchair: switch (tags['wheelchair']) {
          'yes' || 'designated' => true,
          'no' => false,
          _ => null,
        },
      ));
    }
    return out;
  }
}
