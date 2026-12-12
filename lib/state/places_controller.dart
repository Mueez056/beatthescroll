import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../core/errors/app_exception.dart';
import '../data/models/place.dart';
import '../data/repositories/place_repository.dart';
import '../data/services/location_service.dart';
import '../data/services/places_api.dart';

enum PlacesStatus { initial, locating, loading, ready, error }

class PlacesController extends ChangeNotifier {
  PlacesController(this._location, this._api, this._placeRepo) {
    _favSub = _placeRepo.favourites().listen((f) {
      _favourites = f;
      notifyListeners();
    }, onError: (_) {});
  }

  final LocationService _location;
  final PlacesApi _api;
  final PlaceRepository _placeRepo;
  StreamSubscription? _favSub;

  PlacesStatus _status = PlacesStatus.initial;
  PlacesStatus get status => _status;

  AppException? _error;
  AppException? get error => _error;

  Position? _position;
  Position? get position => _position;

  List<Place> _all = const [];
  List<Place> _favourites = const [];
  List<Place> get favourites => _favourites;
  bool isFavourite(String id) => _favourites.any((p) => p.id == id);

  /// null = all categories
  PlaceCategory? _category;
  PlaceCategory? get category => _category;

  int _radius = 2000;
  int get radius => _radius;

  String _query = '';
  String get query => _query;

  String get providerName => _api.providerName;

  /// Results after the local text search, already sorted by proximity.
  List<Place> get results {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where((p) =>
            p.name.toLowerCase().contains(q) || (p.address?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  Future<void> load({bool refreshLocation = false}) async {
    _error = null;
    try {
      if (_position == null || refreshLocation) {
        _status = PlacesStatus.locating;
        notifyListeners();
        _position = await _location.currentPosition();
      }
      _status = PlacesStatus.loading;
      notifyListeners();

      final pos = _position!;
      final places = await _api.nearby(
        lat: pos.latitude,
        lon: pos.longitude,
        radiusMeters: _radius,
        categories: _category == null ? PlaceCategory.values.toSet() : {_category!},
      );

      // De-duplicate, compute Haversine distance and sort by proximity.
      final unique = <String, Place>{
        for (final p in places) p.id: p.withDistanceFrom(pos.latitude, pos.longitude),
      };
      _all = unique.values.toList()
        ..sort((a, b) => a.distanceMeters!.compareTo(b.distanceMeters!));
      _status = PlacesStatus.ready;
    } on AppException catch (e) {
      _error = e;
      _status = PlacesStatus.error;
    } catch (e) {
      _error = AppException.from(e);
      _status = PlacesStatus.error;
    }
    notifyListeners();
  }

  void setCategory(PlaceCategory? c) {
    if (c == _category) return;
    _category = c;
    load(); // the category is part of the API request
  }

  void setRadius(int meters) {
    if (meters == _radius) return;
    _radius = meters;
    load();
  }

  void setQuery(String q) {
    _query = q;
    notifyListeners();
  }

  Future<void> toggleFavourite(Place place) => isFavourite(place.id)
      ? _placeRepo.removeFavourite(place.id)
      : _placeRepo.addFavourite(place);

  Future<void> openLocationSettings() => _location.openLocationSettings();
  Future<void> openAppSettings() => _location.openAppSettings();

  @override
  void dispose() {
    _favSub?.cancel();
    super.dispose();
  }
}
