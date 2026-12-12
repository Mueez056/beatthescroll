/// Build-time configuration.
///
/// Secrets are NEVER hard-coded. Optional keys are injected at build time:
///   flutter run --dart-define-from-file=env.json
/// where `env.json` is git-ignored (see `env.example.json`).
abstract final class AppConfig {
  /// Optional Geoapify Places API key. When absent, the app uses the
  /// key-less OpenStreetMap Overpass API so it still works out of the box.
  static const geoapifyKey = String.fromEnvironment('GEOAPIFY_KEY');

  static bool get hasGeoapifyKey => geoapifyKey.isNotEmpty;

  /// Identifies the app to OpenStreetMap services (required by their policy).
  static const userAgent = 'BeatTheScroll/1.0 (student study app)';

  // ---- Focus & reward rules (single source of truth, mirrored in firestore.rules)
  static const minSessionMinutes = 1;
  static const maxSessionMinutes = 180;
  static const presetDurations = [25, 45, 60];
  static const completionBonus = 10;
  static const dailyChallengeBonus = 25;

  /// Leaving the app for less than this is tolerated (e.g. pulling down the
  /// notification shade); longer counts as a distraction.
  static const distractionGrace = Duration(seconds: 5);

  static const defaultDailyGoalMinutes = 90;
}
