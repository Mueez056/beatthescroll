import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/config/app_config.dart';

/// Lock that ties a running focus session to exactly one device.
class ActiveSessionLock {
  const ActiveSessionLock({
    required this.sessionId,
    required this.deviceId,
    required this.plannedMinutes,
    this.startedAt,
  });

  final String sessionId;
  final String deviceId;
  final int plannedMinutes;
  final DateTime? startedAt;

  factory ActiveSessionLock.fromMap(Map<String, dynamic> map) => ActiveSessionLock(
        sessionId: map['sessionId'] as String? ?? '',
        deviceId: map['deviceId'] as String? ?? '',
        plannedMinutes: (map['plannedMinutes'] as num?)?.toInt() ?? 25,
        startedAt: (map['startedAt'] as Timestamp?)?.toDate(),
      );

  /// A lock is considered stale when the session should long be over —
  /// protects users from being locked out forever after a crash.
  bool get isStale {
    final start = startedAt;
    if (start == null) return false;
    final expiry = start.add(Duration(minutes: plannedMinutes * 2 + 30));
    return DateTime.now().isAfter(expiry);
  }
}

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.points = 0,
    this.totalFocusSeconds = 0,
    this.completedSessions = 0,
    this.perfectSessions = 0,
    this.longestSessionMinutes = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastStudyDay,
    this.dailyGoalMinutes = AppConfig.defaultDailyGoalMinutes,
    this.challengeClaimedDay,
    this.activeSession,
  });

  final String uid;
  final String displayName;
  final String email;
  final int points;
  final int totalFocusSeconds;
  final int completedSessions;
  final int perfectSessions;
  final int longestSessionMinutes;
  final int currentStreak;
  final int longestStreak;
  final String? lastStudyDay;
  final int dailyGoalMinutes;
  final String? challengeClaimedDay;
  final ActiveSessionLock? activeSession;

  int get level => 1 + points ~/ 250;
  int get pointsIntoLevel => points % 250;
  double get levelProgress => pointsIntoLevel / 250;

  String get firstName => displayName.trim().split(' ').first;

  factory UserProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    int i(String k) => (d[k] as num?)?.toInt() ?? 0;
    final lock = d['activeSession'];
    return UserProfile(
      uid: doc.id,
      displayName: (d['displayName'] as String?)?.trim().isNotEmpty == true
          ? d['displayName'] as String
          : 'Student',
      email: d['email'] as String? ?? '',
      points: i('points'),
      totalFocusSeconds: i('totalFocusSeconds'),
      completedSessions: i('completedSessions'),
      perfectSessions: i('perfectSessions'),
      longestSessionMinutes: i('longestSessionMinutes'),
      currentStreak: i('currentStreak'),
      longestStreak: i('longestStreak'),
      lastStudyDay: d['lastStudyDay'] as String?,
      dailyGoalMinutes:
          (d['dailyGoalMinutes'] as num?)?.toInt() ?? AppConfig.defaultDailyGoalMinutes,
      challengeClaimedDay: d['challengeClaimedDay'] as String?,
      activeSession:
          lock is Map<String, dynamic> ? ActiveSessionLock.fromMap(lock) : null,
    );
  }
}
