import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_total.dart';

void main() {
  group('validateMeetTotalInputs', () {
    test('returns null for valid SBD + goal', () {
      expect(
        validateMeetTotalInputs(
          squatKg: 200,
          benchKg: 130,
          deadliftKg: 230,
          goalTotalKg: 580,
        ),
        isNull,
      );
    });

    test('flags non-positive lifts', () {
      expect(
        validateMeetTotalInputs(
          squatKg: 0,
          benchKg: 130,
          deadliftKg: 230,
        ),
        'lift_out_of_range',
      );
    });

    test('flags goal out of range', () {
      expect(
        validateMeetTotalInputs(
          squatKg: 200,
          benchKg: 130,
          deadliftKg: 230,
          goalTotalKg: 0,
        ),
        'goal_out_of_range',
      );
    });
  });

  group('calculateMeetTotal', () {
    test('matches Stitch meet-total mock (560 kg, deadlift dominant)', () {
      final result = calculateMeetTotal(
        squatKg: 200,
        benchKg: 130,
        deadliftKg: 230,
        goalTotalKg: 580,
      );

      expect(result.totalKg, 560);
      expect(result.gapVsGoalKg, -20);
      expect(result.shareFor(MeetLift.squat).percentOfTotal, closeTo(35.714, 0.01));
      expect(result.shareFor(MeetLift.bench).percentOfTotal, closeTo(23.214, 0.01));
      expect(
        result.shareFor(MeetLift.deadlift).percentOfTotal,
        closeTo(41.071, 0.01),
      );
      expect(result.synergyHint, MeetTotalSynergyHint.deadliftDominant);
    });

    test('flags balanced synergy when no lift dominates', () {
      final result = calculateMeetTotal(
        squatKg: 150,
        benchKg: 140,
        deadliftKg: 160,
      );
      expect(result.totalKg, 450);
      expect(result.synergyHint, MeetTotalSynergyHint.balanced);
      expect(result.gapVsGoalKg, isNull);
    });

    test('rejects invalid inputs', () {
      expect(
        () => calculateMeetTotal(squatKg: 0, benchKg: 100, deadliftKg: 100),
        throwsArgumentError,
      );
    });
  });
}
