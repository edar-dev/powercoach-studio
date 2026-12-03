import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/weekly_volume.dart';

void main() {
  group('validateWeeklyVolumeInputs', () {
    test('accepts a valid session', () {
      expect(
        validateWeeklyVolumeInputs(
          sets: const [
            WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
            WeeklyVolumeSet(reps: 10, loadKg: 90, isHardSet: false),
          ],
          sessionsPerWeek: 4,
        ),
        isNull,
      );
    });

    test('flags empty / out-of-range / no counted hard sets', () {
      expect(
        validateWeeklyVolumeInputs(sets: const [], sessionsPerWeek: 3),
        'sets_empty',
      );
      expect(
        validateWeeklyVolumeInputs(
          sets: const [WeeklyVolumeSet(reps: 8, loadKg: 100)],
          sessionsPerWeek: 0,
        ),
        'sessions_out_of_range',
      );
      expect(
        validateWeeklyVolumeInputs(
          sets: const [
            WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: false),
          ],
          sessionsPerWeek: 3,
          hardSetsOnly: true,
        ),
        'no_counted_sets',
      );
      expect(
        validateWeeklyVolumeInputs(
          sets: const [WeeklyVolumeSet(reps: 0, loadKg: 100)],
          sessionsPerWeek: 3,
        ),
        'reps_out_of_range',
      );
    });
  });

  group('calculateWeeklyVolume', () {
    test('sums tonnage and scales by sessions', () {
      final result = calculateWeeklyVolume(
        sets: const [
          WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
          WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
          WeeklyVolumeSet(reps: 10, loadKg: 90, isHardSet: true),
          WeeklyVolumeSet(reps: 12, loadKg: 80, isHardSet: false),
        ],
        sessionsPerWeek: 4,
      );
      // 800 + 800 + 900 + 960 = 3460
      expect(result.sessionTonnageKg, 3460);
      expect(result.weeklyTonnageKg, 13840);
      expect(result.sessionHardSets, 3);
      expect(result.weeklyHardSets, 12);
      expect(result.sessionTotalReps, 38);
      expect(result.averageIntensityKg, closeTo(3460 / 38, 1e-9));
      expect(result.setsCounted, 4);
    });

    test('hardSetsOnly filters tonnage but keeps hard-set counts', () {
      final result = calculateWeeklyVolume(
        sets: const [
          WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
          WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
          WeeklyVolumeSet(reps: 10, loadKg: 90, isHardSet: true),
          WeeklyVolumeSet(reps: 12, loadKg: 80, isHardSet: false),
        ],
        sessionsPerWeek: 4,
        hardSetsOnly: true,
      );
      // 800 + 800 + 900 = 2500
      expect(result.sessionTonnageKg, 2500);
      expect(result.weeklyTonnageKg, 10000);
      expect(result.sessionHardSets, 3);
      expect(result.weeklyHardSets, 12);
      expect(result.setsCounted, 3);
      expect(result.sessionTotalReps, 26);
      expect(result.averageIntensityKg, closeTo(2500 / 26, 1e-9));
    });
  });
}
