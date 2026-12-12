import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/formatters.dart';
import '../data/models/focus_session.dart';
import '../data/models/user_profile.dart';
import '../data/repositories/user_repository.dart';
import '../domain/gamification.dart';

/// Live view of the signed-in student's profile and recent sessions.
class UserStore extends ChangeNotifier {
  UserStore(this.repo) {
    _profileSub = repo.profile().listen((p) {
      _profile = p;
      _loading = false;
      notifyListeners();
    }, onError: _onError);
    _sessionsSub = repo.recentCompletedSessions().listen((s) {
      _sessions = s;
      notifyListeners();
    }, onError: _onError);
  }

  final UserRepository repo;
  late final StreamSubscription _profileSub;
  late final StreamSubscription _sessionsSub;

  UserProfile? _profile;
  UserProfile? get profile => _profile;

  List<FocusSession> _sessions = const [];
  List<FocusSession> get recentSessions => _sessions;

  bool _loading = true;
  bool get loading => _loading;

  String? _error;
  String? get error => _error;

  void _onError(Object e) {
    _error = 'Couldn\'t load your data. Showing what\'s available offline.';
    _loading = false;
    notifyListeners();
  }

  List<FocusSession> get todaysSessions {
    final today = todayKey();
    return _sessions.where((s) => s.day == today).toList();
  }

  int get todaySeconds => todaysSessions.fold(0, (s, e) => s + e.focusedSeconds);

  double get dailyGoalProgress {
    final goal = (_profile?.dailyGoalMinutes ?? 90) * 60;
    return goal == 0 ? 0 : (todaySeconds / goal).clamp(0, 1).toDouble();
  }

  DailyChallenge get challenge => DailyChallenge.forDay(DateTime.now());
  bool get challengeClaimedToday => _profile?.challengeClaimedDay == todayKey();

  /// Focused minutes for each of the last 7 days (oldest first).
  List<({String label, int minutes})> get lastSevenDays {
    final now = DateTime.now();
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return [
      for (var i = 6; i >= 0; i--)
        () {
          final d = now.subtract(Duration(days: i));
          final key = dayKey(d);
          final secs = _sessions.where((s) => s.day == key).fold(0, (a, s) => a + s.focusedSeconds);
          return (label: i == 0 ? 'Today' : names[d.weekday - 1], minutes: secs ~/ 60);
        }(),
    ];
  }

  @override
  void dispose() {
    _profileSub.cancel();
    _sessionsSub.cancel();
    super.dispose();
  }
}
