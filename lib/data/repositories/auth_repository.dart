import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';

class AuthRepository {
  AuthRepository(this._auth, this._db);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Stream<User?> authStateChanges() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(name.trim());
      await _createProfile(user.uid, name.trim(), email.trim());
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      // Self-heal: if profile creation failed during registration (e.g. lost
      // connection), create it now so the app never ends up half-initialised.
      final user = cred.user!;
      final doc = await _db.collection('users').doc(user.uid).get();
      if (!doc.exists) {
        await _createProfile(user.uid, user.displayName ?? 'Student', user.email ?? '');
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> signOut() => _auth.signOut();

  Future<void> _createProfile(String uid, String name, String email) async {
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'displayName': name,
      'email': email,
      'createdAt': FieldValue.serverTimestamp(),
      'points': 0,
      'totalFocusSeconds': 0,
      'completedSessions': 0,
      'perfectSessions': 0,
      'longestSessionMinutes': 0,
      'currentStreak': 0,
      'longestStreak': 0,
      'dailyGoalMinutes': AppConfig.defaultDailyGoalMinutes,
    });
    batch.set(_db.collection('leaderboard').doc(uid), {
      'displayName': name,
      'points': 0,
      'streak': 0,
    });
    await batch.commit();
  }
}
