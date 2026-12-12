import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/app_exception.dart';
import '../models/focus_session.dart';
import '../models/user_profile.dart';

class LeaderboardEntry {
  const LeaderboardEntry(this.uid, this.displayName, this.points, this.streak);
  final String uid;
  final String displayName;
  final int points;
  final int streak;
}

class UserRepository {
  UserRepository(this._db, this.uid);
  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Map<String, dynamic>> get _userDoc => _db.collection('users').doc(uid);

  Stream<UserProfile> profile() => _userDoc
      .snapshots()
      .where((s) => s.exists)
      .map(UserProfile.fromDoc);

  /// Completed sessions of the last 30 days (powers today / week / history).
  Stream<List<FocusSession>> recentCompletedSessions() {
    final since = DateTime.now().subtract(const Duration(days: 30));
    return _userDoc
        .collection('sessions')
        .where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('completedAt', descending: true)
        .snapshots()
        .map((q) => q.docs.map(FocusSession.fromDoc).toList());
  }

  Future<void> updateDailyGoal(int minutes) async {
    try {
      await _userDoc.update({'dailyGoalMinutes': minutes});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateDisplayName(String name) async {
    try {
      final batch = _db.batch()
        ..update(_userDoc, {'displayName': name})
        ..update(_db.collection('leaderboard').doc(uid), {'displayName': name});
      await batch.commit();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Stream<List<LeaderboardEntry>> leaderboard({int limit = 20}) => _db
      .collection('leaderboard')
      .orderBy('points', descending: true)
      .limit(limit)
      .snapshots()
      .map((q) => q.docs
          .map((d) => LeaderboardEntry(
                d.id,
                d.data()['displayName'] as String? ?? 'Student',
                (d.data()['points'] as num?)?.toInt() ?? 0,
                (d.data()['streak'] as num?)?.toInt() ?? 0,
              ))
          .toList());
}
