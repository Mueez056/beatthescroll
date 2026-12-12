import 'package:cloud_firestore/cloud_firestore.dart';

enum SessionStatus { active, completed, abandoned }

class FocusSession {
  const FocusSession({
    required this.id,
    required this.plannedMinutes,
    required this.status,
    required this.day,
    this.startedAt,
    this.completedAt,
    this.focusedSeconds = 0,
    this.distractions = 0,
    this.pointsAwarded = 0,
    this.label,
  });

  final String id;
  final int plannedMinutes;
  final SessionStatus status;
  final String day;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int focusedSeconds;
  final int distractions;
  final int pointsAwarded;
  final String? label;

  bool get isPerfect => distractions == 0;

  factory FocusSession.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return FocusSession(
      id: doc.id,
      plannedMinutes: (d['plannedMinutes'] as num?)?.toInt() ?? 0,
      status: SessionStatus.values.asNameMap()[d['status']] ?? SessionStatus.abandoned,
      day: d['day'] as String? ?? '',
      startedAt: (d['startedAt'] as Timestamp?)?.toDate(),
      completedAt: (d['completedAt'] as Timestamp?)?.toDate(),
      focusedSeconds: (d['focusedSeconds'] as num?)?.toInt() ?? 0,
      distractions: (d['distractions'] as num?)?.toInt() ?? 0,
      pointsAwarded: (d['pointsAwarded'] as num?)?.toInt() ?? 0,
      label: d['label'] as String?,
    );
  }
}

/// Outcome shown on the celebration sheet after a session completes.
class SessionReward {
  const SessionReward({
    required this.basePoints,
    required this.completionBonus,
    required this.focusBonus,
    required this.challengeBonus,
    required this.newStreak,
    required this.newBadges,
  });

  final int basePoints;
  final int completionBonus;
  final int focusBonus;
  final int challengeBonus;
  final int newStreak;
  final List<String> newBadges;

  int get total => basePoints + completionBonus + focusBonus + challengeBonus;
}
