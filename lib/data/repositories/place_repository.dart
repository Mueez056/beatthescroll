import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/app_exception.dart';
import '../models/place.dart';
import '../models/review.dart';

/// Favourites and reviews. Firestore's offline cache means favourites stay
/// available without a connection, and queued writes sync when back online.
class PlaceRepository {
  PlaceRepository(this._db, this.uid);
  final FirebaseFirestore _db;
  final String uid;

  CollectionReference<Map<String, dynamic>> get _favs =>
      _db.collection('users').doc(uid).collection('favourites');

  Stream<List<Place>> favourites() => _favs
      .orderBy('savedAt', descending: true)
      .snapshots()
      .map((q) => q.docs.map((d) => Place.fromMap(d.id, d.data())).toList());

  Future<void> addFavourite(Place place) async {
    try {
      await _favs.doc(place.id).set({
        ...place.toMap(),
        'savedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> removeFavourite(String placeId) async {
    try {
      await _favs.doc(placeId).delete();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // ------------------------------------------------------------- Reviews
  CollectionReference<Map<String, dynamic>> _reviews(String placeId) =>
      _db.collection('places').doc(placeId).collection('reviews');

  /// Invalid / malformed review documents are filtered out, never crash UI.
  Stream<List<Review>> reviews(String placeId) => _reviews(placeId)
      .orderBy('updatedAt', descending: true)
      .snapshots()
      .map((q) => q.docs.map(Review.tryParse).whereType<Review>().toList());

  /// One review per student per place (document id = uid), so editing
  /// replaces the old review instead of spamming duplicates. A copy is kept
  /// under the user so "my reviews" stay associated with the account.
  Future<void> submitReview({
    required Place place,
    required String authorName,
    required int rating,
    required String comment,
  }) async {
    final data = {
      'authorName': authorName,
      'rating': rating,
      'comment': comment.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      final batch = _db.batch()
        ..set(_reviews(place.id).doc(uid), data)
        ..set(_db.collection('users').doc(uid).collection('reviews').doc(place.id), {
          ...data,
          'placeName': place.name,
        });
      await batch.commit();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteReview(String placeId) async {
    try {
      final batch = _db.batch()
        ..delete(_reviews(placeId).doc(uid))
        ..delete(_db.collection('users').doc(uid).collection('reviews').doc(placeId));
      await batch.commit();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
