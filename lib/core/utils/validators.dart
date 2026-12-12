/// Form validators shared by screens. Each returns `null` when valid.
abstract final class Validators {
  static final _email = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

  static String? name(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return 'Please enter your name';
    if (value.length < 2) return 'Name is too short';
    if (value.length > 40) return 'Name must be under 40 characters';
    return null;
  }

  static String? email(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return 'Please enter your email';
    if (!_email.hasMatch(value)) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'Please enter a password';
    if (value.length < 6) return 'Use at least 6 characters';
    return null;
  }

  static const reviewMin = 10;
  static const reviewMax = 500;

  static String? reviewComment(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return 'Tell other students about this place';
    if (value.length < reviewMin) return 'Write at least $reviewMin characters';
    if (value.length > reviewMax) return 'Keep it under $reviewMax characters';
    return null;
  }

  static String? rating(int? v) {
    if (v == null || v < 1 || v > 5) return 'Choose a rating from 1 to 5 stars';
    return null;
  }
}
