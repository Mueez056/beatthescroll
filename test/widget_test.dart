import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_2/core/utils/geo.dart';
import 'package:flutter_application_2/core/utils/validators.dart';
import 'package:flutter_application_2/domain/gamification.dart';

void main() {
  group('Haversine', () {
    test('zero distance for same point', () {
      expect(haversineMeters(33.7, 73.0, 33.7, 73.0), closeTo(0, 0.001));
    });

    test('Islamabad -> Rawalpindi is roughly 12-16 km', () {
      final d = haversineMeters(33.6844, 73.0479, 33.5651, 73.0169);
      expect(d, inInclusiveRange(12000, 16000));
    });

    test('formatting', () {
      expect(formatDistance(350), '350 m');
      expect(formatDistance(1400), '1.4 km');
    });
  });

  group('Validators', () {
    test('email', () {
      expect(Validators.email('a@b.co'), isNull);
      expect(Validators.email('nope'), isNotNull);
    });
    test('review', () {
      expect(Validators.reviewComment('short'), isNotNull);
      expect(Validators.reviewComment('Quiet and spacious.'), isNull);
      expect(Validators.rating(0), isNotNull);
      expect(Validators.rating(5), isNull);
    });
  });

  group('Rewards', () {
    test('streak continues on consecutive days, resets after a gap', () {
      final now = DateTime(2026, 12, 12);
      expect(RewardRules.nextStreak(lastStudyDay: '2026-12-11', currentStreak: 3, now: now), 4);
      expect(RewardRules.nextStreak(lastStudyDay: '2026-12-12', currentStreak: 3, now: now), 3);
      expect(RewardRules.nextStreak(lastStudyDay: '2026-12-01', currentStreak: 3, now: now), 1);
    });
    test('deep focus bonus only without distractions', () {
      expect(RewardRules.focusBonus(25, 0), 5);
      expect(RewardRules.focusBonus(25, 1), 0);
    });
  });
}
