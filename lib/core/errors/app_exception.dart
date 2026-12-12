import 'package:firebase_auth/firebase_auth.dart';

/// Kinds of failure the UI knows how to present (icon, copy, recovery action).
enum FailureKind {
  network,
  locationServiceDisabled,
  locationDenied,
  locationDeniedForever,
  api,
  permission,
  conflict,
  validation,
  unknown,
}

/// A user-presentable error. Lower layers translate low-level exceptions
/// (SocketException, FirebaseException, ...) into this single type so screens
/// never show raw stack traces.
class AppException implements Exception {
  const AppException(this.message, {this.kind = FailureKind.unknown});

  final String message;
  final FailureKind kind;

  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is FirebaseAuthException) {
      return AppException(_authMessage(error.code), kind: FailureKind.validation);
    }
    if (error is FirebaseException) {
      switch (error.code) {
        case 'unavailable':
          return const AppException(
            'Can\'t reach the server. Check your internet connection.',
            kind: FailureKind.network,
          );
        case 'permission-denied':
          return const AppException(
            'This action was rejected by the server for security reasons.',
            kind: FailureKind.permission,
          );
      }
      return AppException(error.message ?? 'Something went wrong. Please try again.');
    }
    return const AppException('Something went wrong. Please try again.');
  }

  static String _authMessage(String code) => switch (code) {
        'invalid-email' => 'That email address looks invalid.',
        'user-disabled' => 'This account has been disabled.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' =>
          'Incorrect email or password.',
        'email-already-in-use' => 'An account already exists for that email.',
        'weak-password' => 'Choose a stronger password (6+ characters).',
        'too-many-requests' => 'Too many attempts. Please wait a moment and try again.',
        'network-request-failed' => 'No internet connection. Please reconnect and retry.',
        'operation-not-allowed' => 'Email sign-in is not enabled for this project.',
        _ => 'Authentication failed ($code).',
      };

  @override
  String toString() => message;
}
