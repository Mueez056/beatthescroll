import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/utils/formatters.dart';
import '../data/models/focus_session.dart';
import '../data/models/user_profile.dart';

/// Pure reward rules. No Flutter state, no Firebase — so they are easy to
/// reason about, explain and unit test.
abstract final class RewardRules {
  /// 1 point per planned minute.
  static int basePoints(int plannedMinutes) => plannedMinutes;

  /// Deep-focus bonus (+20%) only when the user never left the app.
  static int focusBonus(int plannedMinutes, int distractions) =>
      distractions == 0 ? (plannedMinutes / 5).ceil() : 0;

  /// 0-100 score shown after each session.
  static int focusScore(int distractions) => (100 - distractions * 15).clamp(10, 100);

  /// Streak logic based on local calendar days.
  static int nextStreak({required String? lastStudyDay, required int currentStreak, required DateTime now}) {
    final today = dayKey(now);
    if (lastStudyDay == today) return currentStreak == 0 ? 1 : currentStreak;
    final yesterday = dayKey(now.subtract(const Duration(days: 1)));
    if (lastStudyDay == yesterday) return currentStreak + 1;
    return 1;
  }
}

class BadgeDef {
  const BadgeDef(this.id, this.title, this.description, this.icon, this.color, this.unlocked);
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final bool Function(UserProfile p) unlocked;
}

/// Badges are *derived* from server-validated stats rather than stored as
/// writable flags, so they cannot be granted by tampering with the client.
final List<BadgeDef> allBadges = [
  BadgeDef('first', 'First Step', 'Complete your first focus session',
      Icons.flag_rounded, const Color(0xFF5B8CFF), (p) => p.completedSessions >= 1),
  BadgeDef('five', 'Getting Serious', 'Complete 5 focus sessions',
      Icons.bolt_rounded, const Color(0xFF2FD3A5), (p) => p.completedSessions >= 5),
  BadgeDef('perfect', 'Unscrollable', 'Finish a session without leaving the app',
      Icons.do_not_touch_rounded, const Color(0xFFB57BFF), (p) => p.perfectSessions >= 1),
  BadgeDef('deep', 'Deep Diver', 'Complete a 60-minute session',
      Icons.water_rounded, const Color(0xFF38BDF8), (p) => p.longestSessionMinutes >= 60),
  BadgeDef('streak3', 'On Fire', 'Reach a 3-day study streak',
      Icons.local_fire_department_rounded, const Color(0xFFFF7A59), (p) => p.longestStreak >= 3),
  BadgeDef('streak7', 'Unstoppable', 'Reach a 7-day study streak',
      Icons.whatshot_rounded, const Color(0xFFFF4D6D), (p) => p.longestStreak >= 7),
  BadgeDef('hours10', 'Ten Hours', 'Study for 10 hours in total',
      Icons.hourglass_bottom_rounded, const Color(0xFFFFB547), (p) => p.totalFocusSeconds >= 36000),
  BadgeDef('points1k', 'Point Collector', 'Earn 1,000 points',
      Icons.workspace_premium_rounded, const Color(0xFFFFD166), (p) => p.points >= 1000),
];

List<String> newlyUnlockedBadges(UserProfile before, UserProfile after) => [
      for (final b in allBadges)
        if (!b.unlocked(before) && b.unlocked(after)) b.title,
    ];

// ----------------------------------------------------------------- Challenges

enum ChallengeType { twoSessions, sixtyMinutes, perfectSession, longSession }

class DailyChallenge {
  const DailyChallenge(this.type, this.title, this.description, this.target, this.icon);
  final ChallengeType type;
  final String title;
  final String description;
  final int target;
  final IconData icon;

  /// Rotates deterministically by calendar day so every student gets the same
  /// challenge on the same day (fair for the leaderboard).
  factory DailyChallenge.forDay(DateTime day) {
    final index = DateTime(day.year, day.month, day.day)
            .difference(DateTime(2026))
            .inDays %
        ChallengeType.values.length;
    return switch (ChallengeType.values[index]) {
      ChallengeType.twoSessions => const DailyChallenge(ChallengeType.twoSessions,
          'Double Down', 'Complete 2 focus sessions today', 2, Icons.repeat_rounded),
      ChallengeType.sixtyMinutes => const DailyChallenge(ChallengeType.sixtyMinutes,
          'Power Hour', 'Focus for 60 minutes in total today', 60, Icons.timer_rounded),
      ChallengeType.perfectSession => const DailyChallenge(ChallengeType.perfectSession,
          'Phone Down', 'Finish one session without leaving the app', 1, Icons.phonelink_lock_rounded),
      ChallengeType.longSession => const DailyChallenge(ChallengeType.longSession,
          'Marathon', 'Complete a session of 45 minutes or more', 1, Icons.directions_run_rounded),
    };
  }

  int progress(List<FocusSession> todaysCompleted) => switch (type) {
        ChallengeType.twoSessions => todaysCompleted.length,
        ChallengeType.sixtyMinutes =>
          todaysCompleted.fold<int>(0, (s, e) => s + e.focusedSeconds) ~/ 60,
        ChallengeType.perfectSession => todaysCompleted.where((s) => s.isPerfect).length,
        ChallengeType.longSession =>
          todaysCompleted.where((s) => s.plannedMinutes >= 45).length,
      }
          .clamp(0, target);

  bool isMet(List<FocusSession> todaysCompleted) => progress(todaysCompleted) >= target;

  int get bonus => AppConfig.dailyChallengeBonus;
}
