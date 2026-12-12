import 'package:cloud_firestore/cloud_firestore.dart';

class Review {
  const Review({
    required this.uid,
    required this.authorName,
    required this.rating,
    required this.comment,
    this.updatedAt,
  });

  final String uid;
  final String authorName;
  final int rating;
  final String comment;
  final DateTime? updatedAt;

  /// Defensive parsing: reviews written by older app versions or edited
  /// manually must never crash the screen. Invalid documents return null and
  /// are skipped by the caller.
  static Review? tryParse(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    if (d == null) return null;
    final rating = (d['rating'] as num?)?.toInt();
    if (rating == null || rating < 1 || rating > 5) return null;
    final comment = (d['comment'] as String?)?.trim() ?? '';
    return Review(
      uid: doc.id,
      authorName: (d['authorName'] as String?)?.trim().isNotEmpty == true
          ? d['authorName'] as String
          : 'Anonymous student',
      rating: rating,
      comment: comment,
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class RatingSummary {
  const RatingSummary(this.reviews);
  final List<Review> reviews;

  int get count => reviews.length;
  double get average =>
      count == 0 ? 0 : reviews.fold<int>(0, (s, r) => s + r.rating) / count;

  /// Number of reviews per star (index 0 = 1 star).
  List<int> get distribution {
    final d = List.filled(5, 0);
    for (final r in reviews) {
      d[r.rating - 1]++;
    }
    return d;
  }
}
