import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/formatters.dart';
import '../../domain/gamification.dart';
import '../models/focus_session.dart';
import '../models/user_profile.dart';

/// All focus-session writes go through Firestore *transactions* and are
/// re-checked by security rules (see firestore.rules):
///
/// * startedAt / completedAt are SERVER timestamps -> changing the phone clock
///   cannot shorten a session.
/// * A session can move `active -> completed` only once -> no repeated XP.
/// * Only the session referenced by the user's `activeSession` lock can be
///   completed, and the lock stores a device id -> no parallel sessions on
///   several devices.
class SessionRepository {
  SessionRepository(this._db, this.uid, this.deviceId);
  final FirebaseFirestore _db;
  final String uid;
  final String deviceId;

  DocumentReference<Map<String, dynamic>> get _userDoc => _db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get _sessions => _userDoc.collection('sessions');

  Future<String> startSession({required int plannedMinutes, String? label}) async {
    final sessionRef = _sessions.doc();
    try {
      await _db.runTransaction((tx) async {
        final userSnap = await tx.get(_userDoc);
        final profile = UserProfile.fromDoc(userSnap);
        final lock = profile.activeSession;

        if (lock != null && !lock.isStale && lock.deviceId != deviceId) {
          throw const AppException(
            'A focus session is already running on another device. Finish it there first.',
            kind: FailureKind.conflict,
          );
        }
        // An orphaned session from this device (e.g. app was uninstalled) is
        // closed so it can never be completed later for extra points.
        if (lock != null) {
          final oldRef = _sessions.doc(lock.sessionId);
          final old = await tx.get(oldRef);
          if (old.exists && old.data()?['status'] == 'active') {
            tx.update(oldRef, {'status': 'abandoned', 'endedAt': FieldValue.serverTimestamp()});
          }
        }

        tx.set(sessionRef, {
          'plannedMinutes': plannedMinutes,
          'status': 'active',
          'startedAt': FieldValue.serverTimestamp(),
          'deviceId': deviceId,
          'day': todayKey(),
          'label': ?label,
        });
        tx.update(_userDoc, {
          'activeSession': {
            'sessionId': sessionRef.id,
            'deviceId': deviceId,
            'plannedMinutes': plannedMinutes,
            'startedAt': FieldValue.serverTimestamp(),
          },
        });
      });
      return sessionRef.id;
    } catch (e) {
      throw _friendly(e, 'start');
    }
  }

  Future<SessionReward> completeSession({
    required String sessionId,
    required int distractions,
    required List<FocusSession> todaysCompletedBefore,
  }) async {
    final sessionRef = _sessions.doc(sessionId);
    final leaderboardRef = _db.collection('leaderboard').doc(uid);
    try {
      return await _db.runTransaction((tx) async {
        final userSnap = await tx.get(_userDoc);
        final sessionSnap = await tx.get(sessionRef);
        final data = sessionSnap.data();

        if (data == null || data['status'] != 'active') {
          throw const AppException('This session has already been rewarded.',
              kind: FailureKind.conflict);
        }
        final before = UserProfile.fromDoc(userSnap);
        if (before.activeSession?.sessionId != sessionId) {
          throw const AppException('This session is no longer active on your account.',
              kind: FailureKind.conflict);
        }

        final minutes = (data['plannedMinutes'] as num).toInt();
        final now = DateTime.now();
        final today = todayKey();

        final base = RewardRules.basePoints(minutes);
        final focus = RewardRules.focusBonus(minutes, distractions);
        final thisSession = FocusSession(
          id: sessionId,
          plannedMinutes: minutes,
          status: SessionStatus.completed,
          day: today,
          focusedSeconds: minutes * 60,
          distractions: distractions,
        );
        final challenge = DailyChallenge.forDay(now);
        final challengeBonus = before.challengeClaimedDay != today &&
                challenge.isMet([...todaysCompletedBefore, thisSession])
            ? challenge.bonus
            : 0;
        final pointsAwarded = base + 10 + focus + challengeBonus;

        final streak = RewardRules.nextStreak(
          lastStudyDay: before.lastStudyDay,
          currentStreak: before.currentStreak,
          now: now,
        );

        final after = UserProfile(
          uid: uid,
          displayName: before.displayName,
          email: before.email,
          points: before.points + pointsAwarded,
          totalFocusSeconds: before.totalFocusSeconds + minutes * 60,
          completedSessions: before.completedSessions + 1,
          perfectSessions: before.perfectSessions + (distractions == 0 ? 1 : 0),
          longestSessionMinutes: math.max(before.longestSessionMinutes, minutes),
          currentStreak: streak,
          longestStreak: math.max(before.longestStreak, streak),
        );

        tx.update(sessionRef, {
          'status': 'completed',
          'completedAt': FieldValue.serverTimestamp(),
          'focusedSeconds': minutes * 60,
          'distractions': distractions,
          'pointsAwarded': pointsAwarded,
          'day': today,
        });
        tx.update(_userDoc, {
          'points': after.points,
          'totalFocusSeconds': after.totalFocusSeconds,
          'completedSessions': after.completedSessions,
          'perfectSessions': after.perfectSessions,
          'longestSessionMinutes': after.longestSessionMinutes,
          'currentStreak': after.currentStreak,
          'longestStreak': after.longestStreak,
          'lastStudyDay': today,
          'lastRewardedSession': sessionId,
          if (challengeBonus > 0) 'challengeClaimedDay': today,
          'activeSession': FieldValue.delete(),
        });
        tx.set(leaderboardRef, {
          'displayName': before.displayName,
          'points': after.points,
          'streak': after.currentStreak,
        });

        return SessionReward(
          basePoints: base,
          completionBonus: 10,
          focusBonus: focus,
          challengeBonus: challengeBonus,
          newStreak: streak,
          newBadges: newlyUnlockedBadges(before, after),
        );
      });
    } catch (e) {
      throw _friendly(e, 'complete');
    }
  }

  Future<void> abandonSession({required String sessionId, required int focusedSeconds}) async {
    final sessionRef = _sessions.doc(sessionId);
    try {
      await _db.runTransaction((tx) async {
        final userSnap = await tx.get(_userDoc);
        final sessionSnap = await tx.get(sessionRef);
        if (sessionSnap.data()?['status'] == 'active') {
          tx.update(sessionRef, {
            'status': 'abandoned',
            'endedAt': FieldValue.serverTimestamp(),
            'focusedSeconds': focusedSeconds,
          });
        }
        if (UserProfile.fromDoc(userSnap).activeSession?.sessionId == sessionId) {
          tx.update(_userDoc, {'activeSession': FieldValue.delete()});
        }
      });
    } catch (e) {
      throw _friendly(e, 'stop');
    }
  }

  AppException _friendly(Object e, String action) {
    final ex = AppException.from(e);
    if (ex.kind == FailureKind.network) {
      return AppException(
        'You\'re offline. An internet connection is needed to $action a verified session.',
        kind: FailureKind.network,
      );
    }
    if (ex.kind == FailureKind.permission && action == 'complete') {
      return const AppException(
        'The server could not verify this session (the timer finished earlier than the server clock allows).',
        kind: FailureKind.permission,
      );
    }
    return ex;
  }
}
